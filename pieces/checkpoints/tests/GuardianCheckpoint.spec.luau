--!strict
-- Run: lune run tests/GuardianCheckpoint.spec.luau
-- Guardian gap tests for CheckpointRules, fed with the exact values CheckpointService builds
-- (pad 12x1x12, the default CheckpointConfig.PAD_SIZE, distance = math.huge when no pad, state = tostring(attribute)).
-- Tests marked "characterization" pin accepted residual risk documented in pieces/checkpoints/VERIFIED.md;
-- if one flips, the residual changed and the signature must be re-checked.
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

local PAD_MAGNITUDE = math.sqrt(12 * 12 + 1 * 1 + 12 * 12) -- the default pad size (CheckpointConfig.PAD_SIZE)
local REACH = PAD_MAGNITUDE / 2 + InteractionCheck.REACH_SLACK_STUDS
local WALK_SPEED = 16
local MAX_RATE = WALK_SPEED + InteractionCheck.SPEED_SLACK_STUDS_PER_SECOND

local function base(): CheckpointRules.Input
	return {
		state = "running",
		currentStage = 0,
		requested = 1,
		stageCount = 4,
		distance = 3.5, -- HumanoidRootPart standing on the pad centre
		targetSize = PAD_MAGNITUDE,
		travelled = 40,
		dt = 5,
		maxSpeed = WALK_SPEED,
	}
end

local function run(mutate: (CheckpointRules.Input) -> ()): (boolean, boolean?, string?)
	return pcall(function()
		local input = base()
		mutate(input)
		return CheckpointRules.accept(input, InteractionCheck)
	end)
end

local function expect(
	name: string,
	mutate: (CheckpointRules.Input) -> (),
	accepted: boolean,
	reason: string?
)
	local ran, ok, why = run(mutate)
	check(name .. " does not raise", ran, true)
	check(name .. " accepted", ok, accepted)
	check(name .. " reason", why, reason)
end

-- Happy path with real pad geometry.
expect("standing on pad", function() end, true, nil)
expect("pad corner (sqrt(6^2+6^2+3.5^2))", function(i)
	i.distance = math.sqrt(72 + 3.5 * 3.5)
end, true, nil)

-- State as CheckpointService builds it: tostring(GetAttribute(...)).
expect("state attribute missing (tostring(nil))", function(i)
	i.state = tostring(nil)
end, false, "state")
expect("state ended", function(i)
	i.state = "ended"
end, false, "state")
expect("state wrong case", function(i)
	i.state = "Running"
end, false, "state")

-- Hostile values: service passes distance = math.huge and targetSize = 0 when no pad matched.
local function noPad(i: CheckpointRules.Input)
	i.distance = math.huge
	i.targetSize = 0
end
expect("-0", function(i)
	noPad(i)
	i.requested = -0
end, false, "value")
expect("-inf", function(i)
	noPad(i)
	i.requested = -math.huge
end, false, "value")
expect("1 + epsilon", function(i)
	noPad(i)
	i.requested = 1 + 1e-12
end, false, "value")
expect("vector-like table", function(i)
	noPad(i)
	i.requested = { X = 1 } :: any
end, false, "value")
expect("function", function(i)
	noPad(i)
	i.requested = (function() end) :: any
end, false, "value")
expect("valid stage but pad missing (rebuild in progress)", function(i)
	noPad(i)
end, false, "reach")

-- Order after end: Stage frozen at 4, any further claim fails on state first.
expect("claim 5 after finish while ended", function(i)
	i.state = "ended"
	i.currentStage = 4
	i.requested = 5
end, false, "state")

-- Reach boundary with the real pad.
expect("just inside reach", function(i)
	i.distance = REACH - 0.01
end, true, nil)
expect("just outside reach", function(i)
	i.distance = REACH + 0.01
end, false, "reach")
-- Characterization (finding L1): standing on the near 2 studs of the previous platform
-- (12 studs horizontal from the pad centre, 3.5 up) is inside reach, so the last jump can be skipped.
expect("claim from previous platform edge (characterization L1)", function(i)
	i.distance = math.sqrt(12 * 12 + 3.5 * 3.5)
end, true, nil)

-- Speed boundary inside the 2 s window.
expect("speed at limit", function(i)
	i.dt = 1
	i.travelled = MAX_RATE
end, true, nil)
expect("speed over limit", function(i)
	i.dt = 1
	i.travelled = MAX_RATE + 0.5
end, false, "speed")
expect("negative dt", function(i)
	i.dt = -1
end, false, "speed")
expect("same-frame claim with movement", function(i)
	i.dt = 0
	i.travelled = 1
end, false, "speed")

-- Characterization (finding M1): after IDLE_RESET_SECONDS any distance passes, so a teleport
-- that waits > 2 s next to the pad is accepted. Reach is the only guard.
expect("teleport 500 studs after 2.1 s idle (characterization M1)", function(i)
	i.dt = InteractionCheck.IDLE_RESET_SECONDS + 0.1
	i.travelled = 500
end, true, nil)
-- Characterization (finding M2): dt = nil (progress reset with no spawn placement afterwards)
-- skips the speed check entirely.
expect("dt nil skips speed (characterization M2)", function(i)
	i.dt = nil
	i.travelled = 1e6
end, true, nil)

-- Full legit run 1..4 with a frozen stage afterwards.
local stage = 0
for k = 1, 4 do
	local ran, ok = pcall(function()
		local input = base()
		input.currentStage = stage
		input.requested = k
		return CheckpointRules.accept(input, InteractionCheck)
	end)
	check(`run step {k} does not raise`, ran, true)
	check(`run step {k} accepted`, ok, true)
	if ok then
		stage = k
	end
end
check("run reaches stage 4", stage, 4)

-- Re-sign @0c532ab: server poll in CheckpointService.server.luau:123-145. The constants are copied
-- here (a server Script cannot be required from Lune); if they change, these tests must change too.
local POLL_SECONDS = 0.25
local PAD_TRIGGER_HORIZONTAL = 8
local PAD_TRIGGER_VERTICAL = 6
local PAD_HALF = 6 -- PAD_SIZE 12x1x12
local STAND_OFFSET = 3.5 -- HumanoidRootPart above the pad centre when standing

local function inPollGate(horizontal: number, vertical: number): boolean
	return horizontal <= PAD_TRIGGER_HORIZONTAL and math.abs(vertical) <= PAD_TRIGGER_VERTICAL
end

-- The poll gate sits inside reach, so a poll candidate can never be rejected on reach.
local gateCorner = math.sqrt(PAD_TRIGGER_HORIZONTAL ^ 2 + PAD_TRIGGER_VERTICAL ^ 2)
check("poll gate corner inside reach", gateCorner <= REACH, true)
expect("poll gate corner accepted by rules", function(i)
	i.distance = gateCorner
end, true, nil)

-- The previous platform's near edge is PAD_HALF + gap from the pad centre (example course gaps 6, 7, 8):
-- always outside the poll gate, so the poll cannot claim before the final jump (L1 moot for the poll).
for _, gap in { 6, 7, 8 } do
	check(
		`previous platform edge (gap {gap}) outside poll gate`,
		inPollGate(PAD_HALF + gap, STAND_OFFSET),
		false
	)
end
-- L1 still holds for the registered remote: a fired ReachCheckpoint from that edge passes reach.
expect("remote claim from previous platform edge (characterization L1, remote only)", function(i)
	i.distance = math.sqrt((PAD_HALF + 6) ^ 2 + STAND_OFFSET ^ 2)
end, true, nil)

-- Characterization (finding M1 under the poll): a speed rejection is retried every POLL_SECONDS,
-- so a teleport onto the next pad is accepted at the first poll after IDLE_RESET_SECONDS.
local acceptedAt: number? = nil
for tick = 1, 20 do
	local t = tick * POLL_SECONDS
	local _, ok = run(function(i)
		i.dt = t
		i.travelled = 500
	end)
	if ok then
		acceptedAt = t
		break
	end
end
check("teleport accepted by poll retry after idle window (characterization M1)", acceptedAt, 2.25)

-- Characterization (finding M3): held jump (JumpHeight 7.2, gravity 196.2). The root is inside
-- the vertical gate only while it is less than PAD_TRIGGER_VERTICAL - STAND_OFFSET above standing
-- height. One land-and-rejump on the pad keeps it in the gate for about 0.10 s, less than one
-- poll interval, so a bunny-hopping player can cross a pad without any poll seeing it.
local GRAVITY = 196.2
local JUMP_HEIGHT = 7.2
local v0 = math.sqrt(2 * GRAVITY * JUMP_HEIGHT)
local band = PAD_TRIGGER_VERTICAL - STAND_OFFSET
local tBand = (v0 - math.sqrt(v0 * v0 - 2 * GRAVITY * band)) / GRAVITY
local windowPerLanding = 2 * tBand
check(
	"held-jump landing window shorter than poll interval (characterization M3)",
	windowPerLanding < POLL_SECONDS,
	true
)
check("jump apex leaves the vertical gate", inPollGate(0, STAND_OFFSET + JUMP_HEIGHT), false)
-- Suggested fix shape: a column gate (horizontal <= 7, vertical -4..+12) still fits inside reach.
check("suggested column gate corner inside reach", math.sqrt(7 ^ 2 + 12 ^ 2) <= REACH, true)

-- Characterization (finding N1): after a restart resetProgress leaves dt = nil, so a character still
-- standing on Checkpoint1 before LoadCharacterAsync replaces it is accepted for stage 1.
expect("old character on Checkpoint1 right after reset (characterization N1)", function(i)
	i.currentStage = 0
	i.requested = 1
	i.dt = nil
	i.travelled = 0
	i.distance = STAND_OFFSET
end, true, nil)

print(`GuardianCheckpoint: {passed} passed, {failed} failed`)
if failed > 0 then
	error("GuardianCheckpoint spec failed")
end
