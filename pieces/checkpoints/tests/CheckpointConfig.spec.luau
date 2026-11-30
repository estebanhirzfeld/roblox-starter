--!strict
-- Run: lune run tests/CheckpointConfig.spec.luau
-- Pins the coupling between the poll gate and the acceptance reach. If a gate number grows past the reach,
-- a player holding jump can cross a pad between two polls without the stage counting (the M3 defect).
-- It reads the numbers straight from src/shared/CheckpointConfig.luau (run from the game root).
local InteractionCheck = require("../src/shared/InteractionCheck")

local passed, failed = 0, 0
local function check(name: string, ok: boolean)
	if ok then
		passed += 1
	else
		failed += 1
		print(`FAIL {name}`)
	end
end

local fs = require("@lune/fs")
local source = fs.readFile("src/shared/CheckpointConfig.luau")
local function read(key: string): number
	local value = string.match(source, key .. "%s*=%s*(%-?[%d%.]+)")
	return tonumber(value) or -1
end
-- Numbers come from the config file itself, so changing the gate changes what is checked.
local HORIZONTAL = read("PAD_TRIGGER_HORIZONTAL")
local BELOW = read("PAD_TRIGGER_BELOW")
local ABOVE = read("PAD_TRIGGER_ABOVE")
local px, py, pz =
	string.match(source, "PAD_SIZE%s*=%s*Vector3%.new%(([%d%.]+),%s*([%d%.]+),%s*([%d%.]+)%)")
local PAD_X, PAD_Y, PAD_Z = tonumber(px) or -1, tonumber(py) or -1, tonumber(pz) or -1
check(
	"config values were read",
	HORIZONTAL > 0 and BELOW > 0 and ABOVE > 0 and PAD_X > 0 and PAD_Y > 0 and PAD_Z > 0
)

local padMagnitude = math.sqrt(PAD_X * PAD_X + PAD_Y * PAD_Y + PAD_Z * PAD_Z)
local reach = padMagnitude / 2 + InteractionCheck.REACH_SLACK_STUDS
-- Farthest accepted point of the column: top-outer corner.
local farthestUp = math.sqrt(HORIZONTAL * HORIZONTAL + ABOVE * ABOVE)
local farthestDown = math.sqrt(HORIZONTAL * HORIZONTAL + BELOW * BELOW)
check("top corner inside reach", InteractionCheck.withinReach(farthestUp, padMagnitude, nil))
check("bottom corner inside reach", InteractionCheck.withinReach(farthestDown, padMagnitude, nil))
-- A full jump (JumpHeight ~7.2 plus pad half height) must fit under ABOVE, or held-jump crossings are missed.
check("column covers a full jump", ABOVE >= 7.2 + PAD_Y / 2 + 2)

print(`CheckpointConfig: {passed} passed, {failed} failed`)
if failed > 0 then
	require("@lune/process").exit(1)
end
