local Simulation = require("../src/shared/Simulation")

local function near(actual, expected, epsilon)
	assert(math.abs(actual - expected) <= (epsilon or 1e-6), string.format("expected %.6f, got %.6f", expected, actual))
end

local function newRace(overrides)
	local options = {
		seed = 9137,
		rivalCount = 0,
		checkpoints = { { x = 1000, z = 1000 } },
		itemBoxes = {},
	}
	for key, value in pairs(overrides or {}) do
		options[key] = value
	end
	return Simulation.new(options)
end

-- Steering and drift use only fixed deltas and should evolve predictably.
local straight = newRace()
local steered = newRace()
straight.player.speed = 12
steered.player.speed = 12
straight = Simulation.step(straight, { throttle = 0 }, 0.1)
steered = Simulation.step(steered, { steer = 1, throttle = 0 }, 0.1)
assert(steered.player.heading > straight.player.heading, "positive steering should turn the kart")
assert(steered.player.x > straight.player.x, "the steered kart should move toward positive X")

local drift = newRace({ driftChargeTime = 0.2 })
drift.player.speed = 12
drift = Simulation.step(drift, { steer = 1, throttle = 0, drift = true }, 0.1)
assert(drift.player.drifting and drift.player.driftCharge > 0, "drift should accumulate charge while turning")
drift = Simulation.step(drift, { steer = 1, throttle = 0, drift = true }, 0.1)
near(drift.player.driftCharge, 0.2)
drift = Simulation.step(drift, { steer = 0, throttle = 0 }, 0.1)
assert(not drift.player.drifting and drift.player.driftCharge == 0, "releasing drift should clear its charge")
assert(drift.player.boostRemaining > 0, "a charged drift should grant a boost when released")

-- Pickups are seeded, and item activation consumes an item and applies its effect.
local pickupOptions = {
	seed = 9137,
	rivalCount = 0,
	checkpoints = { { x = 1000, z = 1000 } },
	itemBoxes = { { x = 0, z = 0 } },
}
local pickupA = Simulation.new(pickupOptions)
local pickupB = Simulation.new(pickupOptions)
pickupA = Simulation.step(pickupA, {}, 0)
pickupB = Simulation.step(pickupB, {}, 0)
assert(pickupA.player.item ~= nil, "a racer inside an item box should receive an item")
assert(pickupA.player.item == pickupB.player.item, "the same seed should draw the same item")

local itemUse = newRace()
itemUse.player.item = "mushroom"
itemUse = Simulation.step(itemUse, { useItem = true }, 0.1)
assert(itemUse.player.item == nil, "using an item should consume it")
assert(itemUse.player.boostRemaining > 0, "a mushroom should start a boost")

-- AI rivals move deterministically and retain stable identities across identical runs.
local aiA = newRace({ rivalCount = 3, seed = 117 })
local aiB = newRace({ rivalCount = 3, seed = 117 })
local firstRivalX = aiA.rivals[1].x
local firstRivalZ = aiA.rivals[1].z
for _ = 1, 20 do
	aiA = Simulation.step(aiA, {}, 0.05)
	aiB = Simulation.step(aiB, {}, 0.05)
end
assert(aiA.rivals[1].x ~= firstRivalX or aiA.rivals[1].z ~= firstRivalZ, "AI rivals should advance along the course")
for index, rival in ipairs(aiA.rivals) do
	assert(rival.isAI and rival.id == "rival-" .. index, "rivals should have stable AI identities")
	near(rival.x, aiB.rivals[index].x)
	near(rival.z, aiB.rivals[index].z)
	near(rival.heading, aiB.rivals[index].heading)
end

-- A lap completes only through the ordered checkpoint sequence; returning to the
-- sole checkpoint after leaving it is enough to validate each deterministic lap.
local lapRace = newRace({ lapsToWin = 2, checkpoints = { { x = 0, z = 0 } } })
lapRace = Simulation.step(lapRace, {}, 0)
assert(lapRace.player.lap == 1, "crossing the final checkpoint should complete a lap")
lapRace.player.x = 20
lapRace = Simulation.step(lapRace, {}, 0)
lapRace.player.x = 0
lapRace = Simulation.step(lapRace, {}, 0)
assert(lapRace.player.lap == 2 and lapRace.phase == "results", "the configured final lap should end the race")
assert(lapRace.result and lapRace.result.playerWon, "the result should identify the player as the winner")

-- Death pauses movement for a fixed interval, then respawns; restart creates a
-- fresh race with the same deterministic setup.
local deathRace = newRace({ deathTime = 0.2, startX = 4, startZ = -3 })
deathRace.player.x = 25
deathRace.player.speed = 18
deathRace = Simulation.step(deathRace, { death = true }, 0.05)
assert(deathRace.phase == "dead" and deathRace.player.speed == 0, "death should stop the player")
local deadX = deathRace.player.x
deathRace = Simulation.step(deathRace, { throttle = 1 }, 0.1)
near(deathRace.player.x, deadX)
assert(deathRace.phase == "dead", "the player should remain dead until the timer expires")
deathRace = Simulation.step(deathRace, {}, 0.1)
assert(deathRace.phase == "racing", "the player should respawn after the death timer")
near(deathRace.player.x, 4)
near(deathRace.player.z, -3)

local elapsedBeforeRestart = deathRace.elapsed
deathRace = Simulation.step(deathRace, { restart = true }, 0.05)
assert(deathRace.phase == "racing" and deathRace.elapsed == 0, "restart should reset the race timer and phase")
assert(deathRace.player.x == 4 and deathRace.player.z == -3, "restart should restore the configured start position")
assert(deathRace.elapsed < elapsedBeforeRestart, "restart should return a fresh simulation")

print("simulation tests passed")
