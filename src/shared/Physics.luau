-- Deterministic, engine-independent kart movement and collision helpers.
-- State and input use plain tables so these functions can run in Roblox and Lune.

local DEFAULTS = {
	Gravity = 32,
	JumpVelocity = 14,
	MoveSpeed = 14,
	DriftSpeed = 18,
	KartRadius = 0.9,
	MaxDelta = 0.05,
	Acceleration = 28,
	BrakeAcceleration = 40,
	TurnRate = 2.8,
	DriftTurnRate = 3.8,
	DriftChargeTime = 1.1,
	DriftBoostTime = 0.7,
	DriftBoostSpeed = 4,
}

local Physics = {}

local function settings(overrides)
	local result = table.clone(DEFAULTS)
	if overrides then
		for key, value in pairs(overrides) do
			if type(value) == "number" then
				result[key] = value
			end
		end
	end
	return result
end

local function clamp(value, low, high)
	return math.max(low, math.min(high, value))
end

local function copyState(state)
	return table.clone(state)
end

function Physics.newState(x, z, heading)
	return {
		x = x or 0,
		z = z or 0,
		y = 0,
		heading = heading or 0,
		speed = 0,
		verticalVelocity = 0,
		grounded = true,
		drifting = false,
		driftCharge = 0,
		boostTimer = 0,
	}
end

-- Begin a jump if grounded. Returns a new state and never mutates the input.
function Physics.jump(state, physicsConfig)
	if not state.grounded then
		return copyState(state)
	end

	local config = settings(physicsConfig)
	local nextState = copyState(state)
	nextState.grounded = false
	nextState.verticalVelocity = config.JumpVelocity
	return nextState
end

-- Advance one kart by dt seconds. Input fields: accelerate, brake, steer (-1..1), drift, jump.
-- Returns a new state; dt is capped to the configured MaxDelta for stable simulation.
function Physics.step(state, input, dt, physicsConfig)
	local config = settings(physicsConfig)
	local controls = input or {}
	local nextState = copyState(state)
	local delta = clamp(dt or 0, 0, math.max(config.MaxDelta, 0))
	local maxSpeed = controls.drift and config.DriftSpeed or config.MoveSpeed
	local steer = clamp(controls.steer or 0, -1, 1)

	if controls.jump then
		nextState = Physics.jump(nextState, config)
	end

	if controls.accelerate then
		nextState.speed = math.min(maxSpeed, nextState.speed + config.Acceleration * delta)
	elseif controls.brake then
		nextState.speed = math.max(0, nextState.speed - config.BrakeAcceleration * delta)
	else
		nextState.speed = math.max(0, nextState.speed - config.Acceleration * 0.45 * delta)
	end
	if nextState.boostTimer > 0 then
		nextState.boostTimer = math.max(0, nextState.boostTimer - delta)
		nextState.speed =
			math.min(config.DriftSpeed + config.DriftBoostSpeed, nextState.speed + config.Acceleration * 0.55 * delta)
	end

	local wantsDrift = controls.drift == true
		and math.abs(steer) > 0.05
		and nextState.speed > 0.5
		and nextState.grounded
	if wantsDrift then
		nextState.drifting = true
		nextState.driftCharge = (nextState.driftCharge or 0) + delta
	else
		if nextState.drifting and (nextState.driftCharge or 0) >= config.DriftChargeTime then
			nextState.boostTimer = config.DriftBoostTime
		end
		nextState.drifting = false
		nextState.driftCharge = 0
	end

	local turnRate = nextState.drifting and config.DriftTurnRate or config.TurnRate
	local speedRatio = config.DriftSpeed > 0 and math.min(nextState.speed / config.DriftSpeed, 1) or 0
	nextState.heading = (nextState.heading or 0) + steer * turnRate * speedRatio * delta

	local travelSpeed = nextState.speed
	local directionX = math.sin(nextState.heading)
	local directionZ = math.cos(nextState.heading)
	nextState.x = (nextState.x or 0) + directionX * travelSpeed * delta
	nextState.z = (nextState.z or 0) + directionZ * travelSpeed * delta

	if not nextState.grounded then
		nextState.verticalVelocity = (nextState.verticalVelocity or 0) - config.Gravity * delta
		nextState.y = (nextState.y or 0) + nextState.verticalVelocity * delta
		if nextState.y <= 0 then
			nextState.y = 0
			nextState.verticalVelocity = 0
			nextState.grounded = true
		end
	end

	return nextState
end

-- Circle collision query/resolution. Returns resolved copies of both states, a collision
-- flag, and the contact normal. Overlapping karts are separated equally; coincident centers
-- use a deterministic +X normal.
function Physics.resolveCollision(first, second, radius, physicsConfig)
	local config = settings(physicsConfig)
	local combinedRadius = radius or config.KartRadius * 2
	local dx = (second.x or 0) - (first.x or 0)
	local dz = (second.z or 0) - (first.z or 0)
	local distanceSquared = dx * dx + dz * dz
	if distanceSquared >= combinedRadius * combinedRadius then
		return copyState(first), copyState(second), false, 0, 0
	end

	local distance = math.sqrt(distanceSquared)
	local normalX, normalZ
	if distance > 1e-8 then
		normalX, normalZ = dx / distance, dz / distance
	else
		normalX, normalZ = 1, 0
	end

	local separation = (combinedRadius - distance) * 0.5
	local resolvedFirst = copyState(first)
	local resolvedSecond = copyState(second)
	resolvedFirst.x = (first.x or 0) - normalX * separation
	resolvedFirst.z = (first.z or 0) - normalZ * separation
	resolvedSecond.x = (second.x or 0) + normalX * separation
	resolvedSecond.z = (second.z or 0) + normalZ * separation
	return resolvedFirst, resolvedSecond, true, normalX, normalZ
end

function Physics.distanceSquared(first, second)
	local dx = (second.x or 0) - (first.x or 0)
	local dz = (second.z or 0) - (first.z or 0)
	return dx * dx + dz * dz
end

return Physics
