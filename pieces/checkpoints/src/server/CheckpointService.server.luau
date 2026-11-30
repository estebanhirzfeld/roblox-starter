--!strict
-- CheckpointService.server.luau
-- Server-authoritative stage progress along a numbered course. The client sends nothing: a server poll of the
-- character position decides progress, and distance, speed, order and session state are all
-- measured here.
-- Owns the player attribute `Stage` and respawns characters at their last accepted checkpoint.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local CheckpointRules = require(ReplicatedStorage.Shared.CheckpointRules)
local CheckpointConfig = require(ReplicatedStorage.Shared.CheckpointConfig)
local InteractionCheck = require(ReplicatedStorage.Shared.InteractionCheck)

local STATE_ATTRIBUTE = "SessionState"
local STAGE_ATTRIBUTE = "Stage"
local RESPAWN_LIFT = CheckpointConfig.RESPAWN_LIFT

type Progress = { lastPosition: Vector3?, lastTime: number?, character: Model? }

local progressByPlayer: { [Player]: Progress } = {}

local function getStage(player: Player): number
	local stage = player:GetAttribute(STAGE_ATTRIBUTE)
	return if typeof(stage) == "number" then stage else 0
end

local function getStageCount(): number
	local container = workspace:FindFirstChild(CheckpointConfig.CONTAINER)
	local count = container and container:GetAttribute("StageCount")
	return if typeof(count) == "number" then count else 0
end

local function getPad(stage: number): BasePart?
	local container = workspace:FindFirstChild(CheckpointConfig.CONTAINER)
	if not container then
		return nil
	end
	local name = if stage == 0
		then CheckpointConfig.SPAWN_NAME
		else `{CheckpointConfig.PAD_PREFIX}{stage}`
	local pad = container:FindFirstChild(name)
	return if pad and pad:IsA("BasePart") then pad else nil
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function resetProgress(player: Player)
	player:SetAttribute(STAGE_ATTRIBUTE, 0)
	progressByPlayer[player] = { lastPosition = nil, lastTime = nil, character = nil }
end

local function placeAtStage(player: Player, character: Model)
	local pad = getPad(getStage(player))
	if not pad then
		return
	end
	local root = character:WaitForChild("HumanoidRootPart", 5)
	if not root or not root:IsA("BasePart") then
		return
	end
	character:PivotTo(CFrame.new(pad.Position + Vector3.new(0, RESPAWN_LIFT, 0)))
	progressByPlayer[player] =
		{ lastPosition = pad.Position, lastTime = os.clock(), character = character }
end

local function initPlayer(player: Player)
	resetProgress(player)
	player.CharacterAdded:Connect(function(character: Model)
		placeAtStage(player, character)
	end)
	if player.Character then
		task.spawn(placeAtStage, player, player.Character)
	end
end

-- Ends the run through SessionService (never write SessionState directly: its timer would keep running).
local function endRun()
	local endSession = ServerStorage:FindFirstChild("EndSession")
	if endSession and endSession:IsA("BindableFunction") then
		endSession:Invoke()
	else
		warn("CheckpointService: ServerStorage.EndSession not found; the run was not ended")
	end
end

local function onClaim(player: Player, requested: any)
	local root = getRoot(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end

	-- Only the character placed for the current run may claim: right after a restart the previous
	-- character is still in the world until LoadCharacterAsync replaces it.
	local progress = progressByPlayer[player]
	if not progress or progress.character ~= character then
		return
	end
	local pad = if typeof(requested) == "number" then getPad(requested) else nil
	local now = os.clock()
	local distance = if pad then (root.Position - pad.Position).Magnitude else math.huge
	local travelled = if progress and progress.lastPosition
		then (root.Position - progress.lastPosition).Magnitude
		else 0
	local dt = if progress and progress.lastTime then now - progress.lastTime else nil

	local ok = CheckpointRules.accept({
		state = tostring(workspace:GetAttribute(STATE_ATTRIBUTE)),
		currentStage = getStage(player),
		requested = requested,
		stageCount = getStageCount(),
		distance = distance,
		targetSize = if pad then pad.Size.Magnitude else 0,
		travelled = travelled,
		dt = dt,
		maxSpeed = humanoid.WalkSpeed,
	}, InteractionCheck)
	if not ok then
		return
	end

	player:SetAttribute(STAGE_ATTRIBUTE, requested)
	progressByPlayer[player] =
		{ lastPosition = root.Position, lastTime = now, character = character }
	if requested == getStageCount() then
		endRun()
	end
end

-- Real progress comes from the server polling where each character actually is: the client never
-- sends anything, and there is no Touched event to race against position replication (a Touched fired
-- while the replicated position was still the old one, so the claim was rejected and never retried).
-- The poll only picks a candidate near the next pad; onClaim still measures reach, speed, order and state.
local POLL_SECONDS = CheckpointConfig.POLL_SECONDS
local PAD_TRIGGER_HORIZONTAL = CheckpointConfig.PAD_TRIGGER_HORIZONTAL
-- A column above the pad: a player holding jump spends little time near the pad surface, so the gate
-- reaches up to a full jump. The farthest accepted point is sqrt(7^2 + 12^2) = 13.9 studs, still
-- inside CheckpointRules.REACH (14.5), and the previous platform edge is >= 12 studs away horizontally.
local PAD_TRIGGER_BELOW = CheckpointConfig.PAD_TRIGGER_BELOW
local PAD_TRIGGER_ABOVE = CheckpointConfig.PAD_TRIGGER_ABOVE

local function pollPlayer(player: Player)
	local root = getRoot(player)
	if not root then
		return
	end
	local nextStage = getStage(player) + 1
	if nextStage > getStageCount() then
		return
	end
	local pad = getPad(nextStage)
	if not pad then
		return
	end
	local offset = root.Position - pad.Position
	local horizontal = Vector3.new(offset.X, 0, offset.Z).Magnitude
	if
		horizontal <= PAD_TRIGGER_HORIZONTAL
		and offset.Y >= -PAD_TRIGGER_BELOW
		and offset.Y <= PAD_TRIGGER_ABOVE
	then
		onClaim(player, nextStage)
	end
end

task.spawn(function()
	while true do
		task.wait(POLL_SECONDS)
		for _, player in Players:GetPlayers() do
			local ok, err = pcall(function(): any
				pollPlayer(player)
				return nil
			end)
			if not ok then
				warn(`CheckpointService: poll failed for {player.Name}: {err}`)
			end
		end
	end
end)

Players.PlayerAdded:Connect(initPlayer)
for _, player in Players:GetPlayers() do
	initPlayer(player)
end
Players.PlayerRemoving:Connect(function(player: Player)
	progressByPlayer[player] = nil
end)

-- A restart (ended -> running) sends everyone back to stage 0. SessionService respawns characters
-- afterwards, and CharacterAdded places them at the stage-0 pad.
local lastState = workspace:GetAttribute(STATE_ATTRIBUTE)
workspace:GetAttributeChangedSignal(STATE_ATTRIBUTE):Connect(function()
	local state = workspace:GetAttribute(STATE_ATTRIBUTE)
	if state == "running" and lastState == "ended" then
		for _, player in Players:GetPlayers() do
			resetProgress(player)
		end
	end
	lastState = state
end)
