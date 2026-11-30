--!strict
-- SessionService.server.luau
-- Server-authoritative session state machine: Workspace attributes SessionState ("running" | "ended")
-- and SessionTimeLeft, plus atomic restart via ServerStorage.RebuildWorld (BindableFunction)
-- triggered through Remotes.register("RequestRestart", ...).
-- Other server services end the run early with ServerStorage.EndSession:Invoke() (BindableFunction,
-- returns true if a running session was ended); never write SessionState directly.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local STATE_ATTRIBUTE = "SessionState"
local TIME_ATTRIBUTE = "SessionTimeLeft"
local STATE_RUNNING = "running"
local STATE_ENDED = "ended"
local RESTART_RATE_LIMIT_SECONDS = 1

local function getOrCreateBindable(parent: Instance, name: string): BindableFunction
	local found = parent:FindFirstChild(name)
	if found and found:IsA("BindableFunction") then
		return found
	end
	local created = Instance.new("BindableFunction")
	created.Name = name
	created.Parent = parent
	return created
end

local rebuildWorld = getOrCreateBindable(ServerStorage, "RebuildWorld")
-- World builders that bind RebuildWorld.OnInvoke should set HasHandler = true so load order
-- between SessionService and build scripts never overwrites a real handler or hangs in Slice 0.
if rebuildWorld:GetAttribute("HasHandler") ~= true then
	rebuildWorld.OnInvoke = function(): boolean
		return true
	end
end

local endSessionBindable = getOrCreateBindable(ServerStorage, "EndSession")

local restarting = false
local runId = 0

local function endSession()
	-- Bumping runId stops the running timer so it never overwrites SessionTimeLeft afterwards.
	runId += 1
	workspace:SetAttribute(TIME_ATTRIBUTE, 0)
	workspace:SetAttribute(STATE_ATTRIBUTE, STATE_ENDED)
end

local function startSession()
	runId += 1
	local myRun = runId
	local duration = math.max(0, math.floor(Config.SESSION_SECONDS))
	workspace:SetAttribute(TIME_ATTRIBUTE, duration)
	workspace:SetAttribute(STATE_ATTRIBUTE, STATE_RUNNING)

	if duration <= 0 then
		return
	end

	task.spawn(function()
		local timeLeft = duration
		while timeLeft > 0 do
			task.wait(1)
			-- Stop if a newer run replaced this one or the session was ended by any path.
			if myRun ~= runId or workspace:GetAttribute(STATE_ATTRIBUTE) ~= STATE_RUNNING then
				return
			end
			timeLeft -= 1
			workspace:SetAttribute(TIME_ATTRIBUTE, timeLeft)
		end
		endSession()
	end)
end

local function spawnCharacter(player: Player)
	task.spawn(function()
		if player.Parent ~= Players then
			return
		end
		local ok, err = pcall(player.LoadCharacterAsync, player)
		if not ok then
			warn(`SessionService: LoadCharacterAsync failed for {player.Name}: {err}`)
		end
	end)
end

local function initPlayer(player: Player)
	if not Players.CharacterAutoLoads and not player.Character then
		spawnCharacter(player)
	end
end

-- Keeps SessionState == "ended" for the entire yielding rebuild; on failure nothing resets.
local function restartSession(): boolean
	local ok, rebuilt = pcall(function()
		return rebuildWorld:Invoke()
	end)
	if not ok or rebuilt ~= true then
		warn(`SessionService: world rebuild failed, session stays ended: {tostring(rebuilt)}`)
		return false
	end
	-- Start the new run before respawning so its state (and any per-run reset) exists when characters load.
	startSession()
	for _, player in Players:GetPlayers() do
		spawnCharacter(player)
	end
	return true
end

endSessionBindable.OnInvoke = function(): boolean
	if workspace:GetAttribute(STATE_ATTRIBUTE) ~= STATE_RUNNING then
		return false
	end
	endSession()
	return true
end

Players.PlayerAdded:Connect(initPlayer)
for _, player in Players:GetPlayers() do
	initPlayer(player)
end

Remotes.register("RequestRestart", Remotes.noArgs, function(_player: Player)
	if workspace:GetAttribute(STATE_ATTRIBUTE) ~= STATE_ENDED then
		return
	end
	if restarting then
		return
	end
	restarting = true
	local ok, err = pcall(restartSession)
	restarting = false
	if not ok then
		warn(`SessionService: restart failed: {err}`)
	end
end, { rateLimitSeconds = RESTART_RATE_LIMIT_SECONDS })

startSession()
