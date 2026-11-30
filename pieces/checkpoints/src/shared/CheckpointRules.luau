--!strict
-- CheckpointRules.luau
-- Pure server-side acceptance rules for a checkpoint claim. The server measures distance and
-- travelled itself from the character position; the client only names the stage it claims.
-- InteractionCheck is injected so Lune tests can run this without Roblox `script` requires.

local CheckpointRules = {}

export type Input = {
	state: string,
	currentStage: number,
	requested: number,
	stageCount: number,
	distance: number, -- server-measured |character - checkpoint|
	targetSize: number, -- checkpoint part Size.Magnitude
	travelled: number, -- server-measured distance since last accepted checkpoint or spawn
	dt: number?, -- seconds since then; nil = none yet
	maxSpeed: number, -- WalkSpeed
}

export type Checks = {
	withinReach: (number, number, number?) -> boolean,
	speedOk: (number, number?, number) -> boolean,
}

local function isInteger(value: number): boolean
	return value == value and value > -math.huge and value < math.huge and value % 1 == 0
end

-- Returns (accepted, rejectReason). Reasons: "state", "value", "order", "reach", "speed".
function CheckpointRules.accept(input: Input, checks: Checks): (boolean, string?)
	if input.state ~= "running" then
		return false, "state"
	end
	-- `requested` comes from the client: any type can arrive, so check the type before comparing.
	if
		type(input.requested) ~= "number"
		or not isInteger(input.requested)
		or input.requested < 1
		or input.requested > input.stageCount
	then
		return false, "value"
	end
	if input.requested ~= input.currentStage + 1 then
		return false, "order"
	end
	if not checks.withinReach(input.distance, input.targetSize, nil) then
		return false, "reach"
	end
	if not checks.speedOk(input.travelled, input.dt, input.maxSpeed) then
		return false, "speed"
	end
	return true, nil
end

return CheckpointRules
