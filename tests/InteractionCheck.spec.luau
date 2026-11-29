--!strict
-- Run: lune run tests/InteractionCheck.spec.luau
local InteractionCheck = require("../src/shared/InteractionCheck")

local passed, failed = 0, 0
local function check(name: string, actual: boolean, expected: boolean)
	if actual == expected then
		passed += 1
	else
		failed += 1
		print(`FAIL {name}: expected {expected}, got {actual}`)
	end
end

local NAN = 0 / 0
local INF = math.huge
local TARGET = 4 -- target.Size.Magnitude => reach 2 + 6 = 8 studs

-- isFinite
check("finite zero", InteractionCheck.isFinite(0), true)
check("finite negative", InteractionCheck.isFinite(-5), true)
check("finite NaN", InteractionCheck.isFinite(NAN), false)
check("finite inf", InteractionCheck.isFinite(INF), false)
check("finite -inf", InteractionCheck.isFinite(-INF), false)

-- withinReach
check("reach inside", InteractionCheck.withinReach(3, TARGET), true)
check("reach at edge", InteractionCheck.withinReach(8, TARGET), true)
check("reach just past", InteractionCheck.withinReach(8.01, TARGET), false)
check("reach far teleport", InteractionCheck.withinReach(200, TARGET), false)
check("reach NaN distance", InteractionCheck.withinReach(NAN, TARGET), false)
check("reach inf distance", InteractionCheck.withinReach(INF, TARGET), false)
check("reach NaN size", InteractionCheck.withinReach(1, NAN), false)
check("reach negative distance", InteractionCheck.withinReach(-1, TARGET), false)
check("reach custom slack inside", InteractionCheck.withinReach(12, TARGET, 10), true)
check("reach custom slack outside", InteractionCheck.withinReach(12.01, TARGET, 10), false)
check("reach zero slack", InteractionCheck.withinReach(2.01, TARGET, 0), false)
check("reach NaN slack", InteractionCheck.withinReach(1, TARGET, NAN), false)
check("reach negative slack", InteractionCheck.withinReach(1, TARGET, -1), false)

-- speedOk (maxSpeed 16 => 21 studs/s allowed)
check("speed first interaction", InteractionCheck.speedOk(500, nil, 16), true)
check("speed honest walk", InteractionCheck.speedOk(16, 1, 16), true)
check("speed at limit", InteractionCheck.speedOk(21, 1, 16), true)
check("speed too fast", InteractionCheck.speedOk(30, 1, 16), false)
check("speed teleport chain", InteractionCheck.speedOk(60, 0.5, 16), false)
check("speed same frame no travel", InteractionCheck.speedOk(0, 0, 16), true)
check("speed same frame travel", InteractionCheck.speedOk(5, 0, 16), false)
check("speed idle burst allowed", InteractionCheck.speedOk(500, 2.5, 16), true)
check("speed exactly idle limit still checked", InteractionCheck.speedOk(500, 2, 16), false)
check("speed NaN dt", InteractionCheck.speedOk(1, NAN, 16), false)
check("speed NaN travel", InteractionCheck.speedOk(NAN, 1, 16), false)
check("speed inf travel", InteractionCheck.speedOk(INF, 1, 16), false)
check("speed inf max", InteractionCheck.speedOk(1, 1, INF), false)
check("speed negative dt", InteractionCheck.speedOk(1, -1, 16), false)
check("speed boosted walk", InteractionCheck.speedOk(40, 1, 35), true)

-- rateOk
check("rate first request", InteractionCheck.rateOk(nil, 0.25), true)
check("rate after cooldown", InteractionCheck.rateOk(0.3, 0.25), true)
check("rate exactly cooldown", InteractionCheck.rateOk(0.25, 0.25), true)
check("rate too soon", InteractionCheck.rateOk(0.1, 0.25), false)
check("rate same instant", InteractionCheck.rateOk(0, 0.25), false)
check("rate zero cooldown", InteractionCheck.rateOk(0, 0), true)
check("rate NaN dt", InteractionCheck.rateOk(NAN, 0.25), false)
check("rate inf dt", InteractionCheck.rateOk(INF, 0.25), false)
check("rate negative dt", InteractionCheck.rateOk(-1, 0.25), false)
check("rate NaN interval", InteractionCheck.rateOk(1, NAN), false)
check("rate negative interval", InteractionCheck.rateOk(1, -1), false)
check("rate inf interval", InteractionCheck.rateOk(1, INF), false)

print(`InteractionCheck: {passed} passed, {failed} failed`)
if failed > 0 then
	error("InteractionCheck spec failed")
end
