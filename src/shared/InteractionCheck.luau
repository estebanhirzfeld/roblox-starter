--!strict
-- InteractionCheck.luau
-- Pure, engine-free validation checks for server-side interactions (Touched, ProximityPrompt,
-- ClickDetector, and remote action rates). Numbers only so Lune can test it directly.

local InteractionCheck = {}

InteractionCheck.REACH_SLACK_STUDS = 6 -- allowed beyond the target's half-diagonal
InteractionCheck.SPEED_SLACK_STUDS_PER_SECOND = 5 -- allowed beyond maxSpeed
InteractionCheck.IDLE_RESET_SECONDS = 2 -- after this long idle, skip speed ratio check
InteractionCheck.MIN_DT_SECONDS = 0.01 -- dt clamp so same-frame checks do not divide by ~0
InteractionCheck.DEFAULT_COOLDOWN_SECONDS = 0.25

function InteractionCheck.isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

-- distance: |actor - target| in studs; targetSizeMagnitude: target.Size.Magnitude.
-- extraReachStuds: optional override for REACH_SLACK_STUDS.
function InteractionCheck.withinReach(
	distance: number,
	targetSizeMagnitude: number,
	extraReachStuds: number?
): boolean
	local slack = if extraReachStuds ~= nil
		then extraReachStuds
		else InteractionCheck.REACH_SLACK_STUDS
	if
		not InteractionCheck.isFinite(distance)
		or not InteractionCheck.isFinite(targetSizeMagnitude)
		or not InteractionCheck.isFinite(slack)
		or distance < 0
		or targetSizeMagnitude < 0
		or slack < 0
	then
		return false
	end
	return distance <= targetSizeMagnitude / 2 + slack
end

-- travelled: planar or 3D distance since last accepted interaction; dt: seconds since then.
-- dt == nil means no prior interaction. Interactions after IDLE_RESET_SECONDS are allowed.
function InteractionCheck.speedOk(travelled: number, dt: number?, maxSpeed: number): boolean
	if dt == nil then
		return true
	end
	if
		not InteractionCheck.isFinite(travelled)
		or not InteractionCheck.isFinite(dt)
		or not InteractionCheck.isFinite(maxSpeed)
		or travelled < 0
		or dt < 0
	then
		return false
	end
	if dt > InteractionCheck.IDLE_RESET_SECONDS then
		return true
	end
	local clampedDt = math.max(dt, InteractionCheck.MIN_DT_SECONDS)
	return travelled / clampedDt
		<= math.max(maxSpeed, 0) + InteractionCheck.SPEED_SLACK_STUDS_PER_SECOND
end

-- dt: seconds since last request (nil if first request); minIntervalSeconds: required cooldown.
function InteractionCheck.rateOk(dt: number?, minIntervalSeconds: number): boolean
	if not InteractionCheck.isFinite(minIntervalSeconds) or minIntervalSeconds < 0 then
		return false
	end
	if dt == nil then
		return true
	end
	if not InteractionCheck.isFinite(dt) or dt < 0 then
		return false
	end
	return dt >= minIntervalSeconds
end

return InteractionCheck
