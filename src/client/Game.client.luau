-- Client composition root: connect input, deterministic race state, and views.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local LevelData = require(Shared:WaitForChild("LevelData"))
local Simulation = require(Shared:WaitForChild("Simulation"))

local Client = script.Parent
local WorldView = require(Client:WaitForChild("WorldView"))
local EntityView = require(Client:WaitForChild("EntityView"))
local HudView = require(Client:WaitForChild("HudView"))
local Input = require(Client:WaitForChild("Input"))
local Audio = require(Client:WaitForChild("Audio"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local track = LevelData.Tracks[1]

local checkpoints = {}
for _, checkpoint in ipairs(track.Checkpoints or {}) do
	local a, b = checkpoint.A, checkpoint.B
	if a and b then
		table.insert(checkpoints, {
			x = (a.X + b.X) * 0.5,
			z = (a.Z + b.Z) * 0.5,
		})
	end
end

local simulationConfig = {
	checkpoints = checkpoints,
	itemBoxes = track.ItemBoxes,
	startX = track.Start.X,
	startZ = track.Start.Z,
	startHeading = track.Start.Heading,
	lapsToWin = track.Laps,
}
local simulation = Simulation.new(simulationConfig)
local worldView = WorldView.new(track, Config)
local entityView = EntityView.new()
local input = Input.new(playerGui)
local paused = false
local resultsShown = false
local hudView

local function pauseRace(value)
	paused = value == true
	input:SetEnabled(not paused)
end

hudView = HudView.new(playerGui, {
	onUseItem = function()
		-- Item use is queued through the normal input sample on the next frame.
		input.PendingItem = true
	end,
	onPauseChanged = pauseRace,
	onRestart = function()
		simulation = Simulation.restart(simulation)
		resultsShown = false
		paused = false
		input:SetEnabled(true)
		hudView:SetPaused(false)
	end,
	onContinue = function()
		-- Results stay visible until the player starts another race.
	end,
})
local audio = Audio.new(Config.Audio)

local function toSimulationControls(controls)
	return {
		steer = controls.Steer or 0,
		throttle = (controls.Throttle or 0) - (controls.Brake or 0),
		drift = controls.Drift == true,
		useItem = controls.UseItem == true,
	}
end

local function toHudState(state)
	local racerCount = #state.rivals + 1
	return {
		player = state.player,
		rivals = state.rivals,
		racers = state.rivals,
		position = Simulation.getPosition(state),
		totalRacers = racerCount,
		speed = state.player.speed,
		maxSpeed = state.config.maxSpeed + state.config.boostSpeed,
		lap = state.player.lap + 1,
		totalLaps = state.config.lapsToWin,
		item = state.player.item,
	}
end

local heartbeatConnection
heartbeatConnection = RunService.Heartbeat:Connect(function(deltaTime)
	if paused then
		return
	end

	local safeDelta = math.min(deltaTime, Config.Physics.MaxDelta)
	local controls = input:GetState()
	if controls.Pause then
		hudView:SetPaused(true)
		return
	end

	simulation = Simulation.step(simulation, toSimulationControls(controls), safeDelta)
	audio:update(simulation, safeDelta)
	local racer = simulation.player
	local position = Vector3.new(racer.x, 0, racer.z)
	local lookAhead = position + Vector3.new(math.cos(racer.heading), 0, math.sin(racer.heading)) * 8

	worldView:Update(safeDelta, position, lookAhead)
	entityView:render(simulation)
	hudView:Update(toHudState(simulation))
	if simulation.phase == "results" and not resultsShown then
		resultsShown = true
		hudView:ShowResults({
			place = simulation.result.place,
			totalRacers = #simulation.rivals + 1,
			time = string.format("%.2f", simulation.result.time),
		})
	end
end)

script.Destroying:Connect(function()
	if heartbeatConnection then
		heartbeatConnection:Disconnect()
	end
	input:Destroy()
	hudView:Destroy()
	entityView:destroy()
	worldView:Destroy()
	audio:Destroy()
end)
