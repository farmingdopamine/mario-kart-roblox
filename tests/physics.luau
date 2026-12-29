local Physics = require("../src/shared/Physics")

local function near(actual, expected, epsilon)
	assert(math.abs(actual - expected) <= (epsilon or 1e-6), string.format("expected %.6f, got %.6f", expected, actual))
end

local state = Physics.newState()
local moved = Physics.step(state, { accelerate = true }, 0.05)
assert(moved.speed > 0, "acceleration should increase speed")
assert(moved.z > state.z, "heading zero should move along positive Z")
assert(state.speed == 0 and state.z == 0, "step must not mutate the source state")

local capped = Physics.step(state, { accelerate = true }, 5)
local oneFrame = Physics.step(state, { accelerate = true }, 0.05)
near(capped.speed, oneFrame.speed)
near(capped.z, oneFrame.z)

local drift = Physics.newState(0, 0, 0)
drift.speed = 10
drift = Physics.step(drift, { accelerate = true, drift = true, steer = 1 }, 0.05)
assert(drift.drifting and drift.driftCharge > 0, "drifting should accumulate charge")
assert(drift.heading > 0, "steering should rotate heading")

local charged = Physics.newState()
charged.speed = 10
for _ = 1, 24 do
	charged = Physics.step(charged, { accelerate = true, drift = true, steer = 1 }, 0.05)
end
assert(charged.driftCharge >= 1.1, "sustained drift should charge")
charged = Physics.step(charged, { accelerate = true }, 0.05)
assert(not charged.drifting and charged.boostTimer > 0, "releasing a charged drift should start a boost")

local jumper = Physics.jump(Physics.newState())
assert(not jumper.grounded and jumper.verticalVelocity > 0, "jump should leave the ground")
local landing = jumper
for _ = 1, 100 do
	landing = Physics.step(landing, {}, 0.05)
end
assert(landing.grounded and landing.y == 0, "jump arc should land on the ground")
assert(Physics.jump(jumper).verticalVelocity == jumper.verticalVelocity, "airborne kart cannot double jump")

local a = Physics.newState(0, 0)
local b = Physics.newState(1, 0)
local resolvedA, resolvedB, collided, normalX, normalZ = Physics.resolveCollision(a, b)
assert(collided, "overlapping karts should collide")
near(normalX, 1)
near(normalZ, 0)
near(Physics.distanceSquared(resolvedA, resolvedB), (0.9 * 2) ^ 2)
assert(a.x == 0 and b.x == 1, "collision resolution must not mutate source states")

local farA, farB, farCollided = Physics.resolveCollision(a, Physics.newState(3, 0))
assert(not farCollided and farA.x == a.x and farB.x == 3, "separated karts should remain unchanged")

print("physics tests passed")
