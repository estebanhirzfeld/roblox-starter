--!strict
-- Run: lune run tests/CheckpointRules.spec.luau
local CheckpointRules = require("../src/shared/CheckpointRules")
local InteractionCheck = require("../src/shared/InteractionCheck")

local passed, failed = 0, 0
local function check(name: string, actual: any, expected: any)
	if actual == expected then
		passed += 1
	else
		failed += 1
		print(`FAIL {name}: expected {expected}, got {actual}`)
	end
end

local NAN = 0 / 0
local INF = math.huge

local function base(): CheckpointRules.Input
	return {
		state = "running",
		currentStage = 0,
		requested = 1,
		stageCount = 4,
		distance = 2,
		targetSize = 4,
		travelled = 10,
		dt = 2,
		maxSpeed = 16,
	}
end

local function run(mutate: (CheckpointRules.Input) -> ())
	local input = base()
	mutate(input)
	return CheckpointRules.accept(input, InteractionCheck)
end

local ok = CheckpointRules.accept(base(), InteractionCheck)
check("accepts next stage", ok, true)
check("accepts last stage", (run(function(i)
	i.currentStage = 3
	i.requested = 4
end)), true)
check("accepts first checkpoint with no prior dt", (run(function(i)
	i.dt = nil
end)), true)

-- rejected: order
local skip, skipWhy = run(function(i)
	i.requested = 3
end)
check("rejects skipping stages", skip, false)
check("skip reason", skipWhy, "order")
check("rejects repeat of current", (run(function(i)
	i.currentStage = 2
	i.requested = 2
end)), false)
check("rejects going back", (run(function(i)
	i.currentStage = 2
	i.requested = 1
end)), false)

-- rejected: state
local ended, endedWhy = run(function(i)
	i.state = "ended"
end)
check("rejects when ended", ended, false)
check("ended reason", endedWhy, "state")

-- rejected: stage value
check("rejects zero", (run(function(i)
	i.requested = 0
end)), false)
check("rejects past stageCount", (run(function(i)
	i.currentStage = 4
	i.requested = 5
end)), false)
check("rejects fractional", (run(function(i)
	i.requested = 0.5
end)), false)
check("rejects NaN", (run(function(i)
	i.requested = NAN
end)), false)
check("rejects inf", (run(function(i)
	i.requested = INF
end)), false)
check("rejects negative", (run(function(i)
	i.requested = -1
end)), false)
check("rejects huge", (run(function(i)
	i.requested = 1e18
end)), false)

-- rejected: non-number client values must be rejected as "value", never raise
local function rejectsAsValue(name: string, bad: any)
	local ran, accepted, why = pcall(function()
		local input = base()
		input.requested = bad
		return CheckpointRules.accept(input, InteractionCheck)
	end)
	check(name .. " does not raise", ran, true)
	check(name .. " is rejected", accepted, false)
	check(name .. " reason", why, "value")
end
rejectsAsValue("string", "1")
rejectsAsValue("nil", nil)
rejectsAsValue("table", {})
rejectsAsValue("boolean", true)
rejectsAsValue("empty string", "")

-- rejected: reach
local far, farWhy = run(function(i)
	i.distance = 200
end)
check("rejects far from checkpoint", far, false)
check("far reason", farWhy, "reach")
check("rejects NaN distance", (run(function(i)
	i.distance = NAN
end)), false)

-- rejected: speed (teleport)
local fast, fastWhy = run(function(i)
	i.travelled = 500
	i.dt = 0.5
end)
check("rejects teleport speed", fast, false)
check("speed reason", fastWhy, "speed")
check("rejects NaN travelled", (run(function(i)
	i.travelled = NAN
end)), false)

print(`CheckpointRules: {passed} passed, {failed} failed`)
if failed > 0 then
	error("CheckpointRules spec failed")
end
