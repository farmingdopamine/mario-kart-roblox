-- Deterministic, presentation-free race simulation. Coordinates are numeric X/Z
-- values so this module can run in Roblox and under Lune without services.
local Simulation = {}
local DEFAULTS = {
	maxSpeed = 34,
	acceleration = 24,
	brakeAcceleration = 38,
	coastDrag = 8,
	steeringRate = 2.5,
	driftSteeringMultiplier = 1.35,
	driftChargeTime = 1.25,
	boostTime = 1.1,
	boostSpeed = 12,
	itemCooldown = 0.45,
	deathTime = 1.5,
	lapsToWin = 3,
	checkpointRadius = 12,
	itemBoxRadius = 6,
	startingRivals = 5,
	trackRadiusX = 90,
	trackRadiusZ = 58,
	seed = 173,
}
local function clamp(v, lo, hi)
	return math.max(lo, math.min(hi, v))
end
local function dist2(ax, az, bx, bz)
	return (ax - bx) ^ 2 + (az - bz) ^ 2
end
local function clone(value)
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, item in pairs(value) do
		result[key] = clone(item)
	end
	setmetatable(result, getmetatable(value))
	return result
end
local function rngNext(s)
	local v = s.rng
	v = bit32.bxor(v, bit32.lshift(v, 13))
	v = bit32.bxor(v, bit32.rshift(v, 17))
	v = bit32.bxor(v, bit32.lshift(v, 5))
	s.rng = bit32.band(v, 0xFFFFFFFF)
	return s.rng / 0x100000000
end
local function checkpointsFor(c)
	local out = {}
	for i = 1, 16 do
		local a = (i - 1) / 16 * math.pi * 2
		out[i] = { x = math.cos(a) * c.trackRadiusX, z = math.sin(a) * c.trackRadiusZ }
	end
	return out
end
local function normalizePoints(points)
	local out = {}
	for i, point in ipairs(points or {}) do
		out[i] = {
			x = point.x or point.X or (point.A and (point.A.X + point.B.X) * 0.5),
			z = point.z or point.Z or (point.A and (point.A.Z + point.B.Z) * 0.5),
		}
	end
	return out
end
function Simulation.new(options, suppliedConfig)
	options = options or {}
	-- The client composition root supplies (LevelData, Config, player). Keep
	-- this module usable with a small options table in deterministic tests too.
	local levelData = nil
	if options.Tracks then
		levelData = options
		suppliedConfig = suppliedConfig or {}
		local track = levelData.Tracks[1]
		local start = track and track.Start or {}
		local mapped = table.clone(suppliedConfig.Simulation or {})
		local physics = suppliedConfig.Physics or {}
		mapped.startX, mapped.startZ, mapped.startHeading = start.X or 0, start.Z or 0, start.Heading or 0
		mapped.checkpoints, mapped.itemBoxes = track and track.Checkpoints, track and track.ItemBoxes
		mapped.lapsToWin = track and track.Laps or mapped.lapsToWin
		mapped.maxSpeed = physics.MaxSpeed or mapped.maxSpeed
		mapped.acceleration = physics.Acceleration or mapped.acceleration
		options = mapped
	end
	local config = {}
	for k, v in pairs(DEFAULTS) do
		config[k] = options[k] or v
	end
	local checkpoints = options.checkpoints and normalizePoints(options.checkpoints) or checkpointsFor(config)
	local state = {
		config = config,
		options = options,
		checkpoints = checkpoints,
		itemBoxes = normalizePoints(options.itemBoxes),
		rng = math.max(1, math.floor(config.seed)) % 0x100000000,
		phase = "racing",
		elapsed = 0,
		rivals = {},
		result = nil,
		itemBoxesCollected = {},
		player = {
			id = "player",
			x = options.startX or 0,
			z = options.startZ or 0,
			heading = options.startHeading or 0,
			speed = 0,
			lap = 0,
			nextCheckpoint = 1,
			checkpoint = 0,
			checkpointArmed = true,
			isAI = false,
			item = nil,
			boostRemaining = 0,
			driftCharge = 0,
			drifting = false,
			itemCooldown = 0,
			deathRemaining = 0,
			lastSafeX = options.startX or 0,
			lastSafeZ = options.startZ or 0,
		},
	}
	local count = math.max(0, math.floor(options.rivalCount == nil and config.startingRivals or options.rivalCount))
	for i = 1, count do
		local a = (i - 1) / math.max(1, count) * math.pi * 2 - i * 0.08
		state.rivals[i] = {
			id = "rival-" .. i,
			x = math.cos(a) * config.trackRadiusX,
			z = math.sin(a) * config.trackRadiusZ,
			heading = a + math.pi / 2,
			speed = 15 + (i % 3) * 0.7,
			lap = 0,
			nextCheckpoint = 1,
			checkpoint = 0,
			checkpointArmed = true,
			isAI = true,
			item = nil,
			boostRemaining = 0,
			driftCharge = 0,
			drifting = false,
			itemCooldown = 0,
			stunned = 0,
			steerPhase = i * 1.7,
		}
	end
	return setmetatable(state, Simulation.State)
end
local function progress(s, r)
	local target = s.checkpoints[r.nextCheckpoint]
	if not target then
		return
	end
	local inside = dist2(r.x, r.z, target.x, target.z) <= s.config.checkpointRadius ^ 2
	if not inside then
		r.checkpointArmed = true
	elseif r.checkpointArmed then
		r.checkpointArmed = false
		r.nextCheckpoint += 1
		r.checkpoint = r.nextCheckpoint - 1
		if r.nextCheckpoint > #s.checkpoints then
			r.nextCheckpoint = 1
			r.lap += 1
		end
		r.lastSafeX, r.lastSafeZ = r.x, r.z
	end
end
local function pickup(s, r)
	if r.item or (r.itemCooldown or 0) > 0 then
		return
	end
	for i, box in ipairs(s.itemBoxes) do
		if
			(s.itemBoxesCollected[i] or 0) <= s.elapsed
			and dist2(r.x, r.z, box.x, box.z) <= s.config.itemBoxRadius ^ 2
		then
			local roll = rngNext(s)
			r.item = roll < 0.5 and "mushroom" or (roll < 0.78 and "shell" or "banana")
			r.itemCooldown = s.config.itemCooldown
			s.itemBoxesCollected[i] = s.elapsed + 6
			return
		end
	end
end
local function useItem(s, r)
	local item = r.item
	if not item then
		return
	end
	r.item = nil
	if item == "mushroom" or item == "banana" then
		r.boostRemaining = math.max(r.boostRemaining, s.config.boostTime * (item == "mushroom" and 1 or 0.55))
	elseif item == "shell" then
		local target, closest
		for _, rival in ipairs(s.rivals) do
			local d = dist2(r.x, r.z, rival.x, rival.z)
			if not closest or d < closest then
				target, closest = rival, d
			end
		end
		if target and closest < 900 then
			target.speed = math.max(0, target.speed - 10)
			target.stunned = 0.65
		end
	end
end
local function updateRacer(s, r, control, dt)
	local c = s.config
	if r.isAI then
		local target = s.checkpoints[r.nextCheckpoint] or s.checkpoints[1]
		local desired = math.atan2(target.x - r.x, target.z - r.z)
		local delta = (desired - r.heading + math.pi) % (2 * math.pi) - math.pi
		control = {
			steer = clamp(delta * 1.1, -1, 1) + math.sin(s.elapsed * 0.7 + r.steerPhase) * 0.05,
			throttle = 0.78 + (math.sin(s.elapsed * 0.4 + r.steerPhase) + 1) * 0.08,
			drift = math.abs(delta) > 0.72,
			useItem = r.item ~= nil and math.floor(s.elapsed * 0.5 + r.steerPhase) % 2 == 0,
		}
	end
	control = control or {}
	local steer = clamp(tonumber(control.steer or control.Steer) or 0, -1, 1)
	local throttle = clamp(tonumber(control.throttle or control.Throttle) or 0, -1, 1)
	local brake = tonumber(control.brake or control.Brake) or 0
	if brake > 0 then
		throttle = -math.max(brake, math.max(0, -throttle))
	end
	local drifting = (control.drift == true or control.Drift == true) and math.abs(steer) > 0.08 and r.speed > 2
	r.drifting = drifting
	if r.stunned and r.stunned > 0 then
		r.stunned = math.max(0, r.stunned - dt)
		throttle = math.min(throttle, 0)
	end
	local speedFactor = 0.28 + math.min(math.abs(r.speed) / c.maxSpeed, 1) * 0.72
	r.heading = (r.heading + steer * c.steeringRate * (drifting and c.driftSteeringMultiplier or 1) * speedFactor * dt)
		% (2 * math.pi)
	if throttle > 0 then
		r.speed += c.acceleration * throttle * dt
	elseif throttle < 0 then
		r.speed += c.brakeAcceleration * throttle * dt
	else
		r.speed = math.max(0, r.speed - c.coastDrag * dt)
	end
	if r.boostRemaining > 0 then
		r.boostRemaining = math.max(0, r.boostRemaining - dt)
		r.speed += c.boostSpeed * dt
	end
	r.speed = clamp(r.speed, 0, c.maxSpeed + c.boostSpeed)
	if drifting then
		r.driftCharge = math.min(c.driftChargeTime, r.driftCharge + dt)
	elseif r.driftCharge > 0 then
		if r.driftCharge >= c.driftChargeTime then
			r.boostRemaining = math.max(r.boostRemaining, c.boostTime * 0.6)
		end
		r.driftCharge = 0
	end
	r.itemCooldown = math.max(0, (r.itemCooldown or 0) - dt)
	if control.useItem or control.UseItem then
		useItem(s, r)
	end
	r.x += math.sin(r.heading) * r.speed * dt
	r.z += math.cos(r.heading) * r.speed * dt
	progress(s, r)
	pickup(s, r)
	if not r.isAI and (r.y or 0) < -20 then
		r.deathCount = (r.deathCount or 0) + 1
		r.invulnerableTimer = s.config.deathTime
		r.x, r.z, r.y, r.speed = r.lastSafeX or s.options.startX or 0, r.lastSafeZ or s.options.startZ or 0, 0, 0
	end
end
local function playerPlace(s)
	local ahead = s.player.lap * #s.checkpoints + s.player.nextCheckpoint
	local place = 1
	for _, r in ipairs(s.rivals) do
		if r.lap * #s.checkpoints + r.nextCheckpoint > ahead then
			place += 1
		end
	end
	return place
end
local function finish(s)
	if s.player.lap < s.config.lapsToWin then
		for _, r in ipairs(s.rivals) do
			if r.lap >= s.config.lapsToWin then
				s.phase = "results"
				s.result = { winner = r.id, place = playerPlace(s), time = s.elapsed, playerWon = false }
				return
			end
		end
		return
	end
	s.phase = "results"
	s.result = { winner = "player", place = playerPlace(s), time = s.elapsed, playerWon = true }
end
function Simulation.step(s, input, dt)
	assert(type(s) == "table" and s.player, "step expects a simulation state")
	s = clone(s)
	input = input or {}
	dt = clamp(tonumber(dt) or 0, 0, 0.1)
	if input.restart then
		return Simulation.new(s.options)
	end
	if s.phase == "results" then
		return s
	end
	s.elapsed += dt
	if s.phase == "dead" then
		s.player.deathRemaining = math.max(0, s.player.deathRemaining - dt)
		if s.player.deathRemaining == 0 then
			s.phase = "racing"
			s.player.x = s.options.startX or 0
			s.player.z = s.options.startZ or 0
			s.player.speed = 0
		end
		return s
	end
	if input.dead or input.death then
		s.phase = "dead"
		s.player.deathRemaining = s.config.deathTime
		s.player.speed = 0
		s.player.drifting = false
		return s
	end
	updateRacer(s, s.player, input, dt)
	for _, r in ipairs(s.rivals) do
		updateRacer(s, r, nil, dt)
	end
	finish(s)
	return s
end

-- Instance methods keep the client composition root's state reference current;
-- the module-level step function still returns a separate deterministic state.
Simulation.State = {}
Simulation.State.__index = Simulation.State
function Simulation.State:step(dt, input)
	local nextState = Simulation.step(self, input, dt)
	for key in pairs(self) do
		self[key] = nil
	end
	for key, value in pairs(nextState) do
		self[key] = value
	end
	return self
end
Simulation.State.update = Simulation.State.step

function Simulation.restart(s)
	assert(type(s) == "table" and s.config, "restart expects a simulation state")
	return Simulation.new(s.options)
end
function Simulation.getPosition(s)
	return playerPlace(s)
end
return Simulation
