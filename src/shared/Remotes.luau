--!strict
-- Remotes.luau
-- Shared RemoteEvent registry with mandatory server-side argument validation and per-player
-- rate limiting. Builders register every RemoteEvent through this API.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local InteractionCheck = require(script.Parent.InteractionCheck)

export type Validator = (...any) -> boolean
export type Handler = (player: Player, ...any) -> ()
export type RegisterOptions = {
	rateLimitSeconds: number?,
}

local REMOTES_FOLDER_NAME = "Remotes"
local DEFAULT_RATE_LIMIT_SECONDS = 0.2

local Remotes = {}
Remotes.DEFAULT_RATE_LIMIT_SECONDS = DEFAULT_RATE_LIMIT_SECONDS

local registeredConnections: { [string]: RBXScriptConnection } = {}
local rateMaps: { { [Player]: number } } = {}
local cleanupConnected = false

local function ensurePlayerCleanup()
	if cleanupConnected then
		return
	end
	cleanupConnected = true
	Players.PlayerRemoving:Connect(function(player: Player)
		for _, map in rateMaps do
			map[player] = nil
		end
	end)
end

local function getOrCreateFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function getOrCreateRemoteEvent(parent: Instance, name: string): RemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

-- Default validator for zero-argument remotes: rejects any client payload.
function Remotes.noArgs(...: any): boolean
	return select("#", ...) == 0
end

function Remotes.isFiniteNumber(value: any): boolean
	return typeof(value) == "number" and InteractionCheck.isFinite(value)
end

function Remotes.isNonEmptyString(value: any, maxLength: number?): boolean
	if typeof(value) ~= "string" or #value == 0 then
		return false
	end
	local cap = if maxLength ~= nil then maxLength else 256
	return #value <= cap
end

-- Server-only: creates or reuses ReplicatedStorage.Remotes.<name> and binds rate-checked,
-- validator-guarded OnServerEvent handling.
function Remotes.register(
	name: string,
	validator: Validator?,
	handler: Handler,
	options: RegisterOptions?
): RemoteEvent
	assert(RunService:IsServer(), "Remotes.register may only be called on the server")
	assert(Remotes.isNonEmptyString(name, 128), "Remotes.register requires a non-empty name")

	ensurePlayerCleanup()

	local folder = getOrCreateFolder(ReplicatedStorage, REMOTES_FOLDER_NAME)
	local remote = getOrCreateRemoteEvent(folder, name)

	if registeredConnections[name] then
		registeredConnections[name]:Disconnect()
		registeredConnections[name] = nil
	end

	local validate = validator or Remotes.noArgs
	local minInterval = if options and options.rateLimitSeconds ~= nil
		then options.rateLimitSeconds
		else DEFAULT_RATE_LIMIT_SECONDS
	local lastCallByPlayer: { [Player]: number } = {}
	table.insert(rateMaps, lastCallByPlayer)

	registeredConnections[name] = remote.OnServerEvent:Connect(function(player: Player, ...: any)
		local now = os.clock()
		local last = lastCallByPlayer[player]
		local dt = if last ~= nil then now - last else nil
		if not InteractionCheck.rateOk(dt, minInterval) then
			return
		end
		lastCallByPlayer[player] = now

		local validOk, valid = pcall(validate, ...)
		if not validOk or valid ~= true then
			return
		end

		handler(player, ...)
	end)

	return remote
end

-- Client or server lookup for a registered RemoteEvent.
function Remotes.get(name: string, timeoutSeconds: number?): RemoteEvent?
	local timeout = if timeoutSeconds ~= nil then timeoutSeconds else 10
	local folder = ReplicatedStorage:WaitForChild(REMOTES_FOLDER_NAME, timeout)
	if not folder then
		return nil
	end
	local remote = folder:WaitForChild(name, timeout)
	if remote and remote:IsA("RemoteEvent") then
		return remote
	end
	return nil
end

-- Client helper: fires the named RemoteEvent if available.
function Remotes.fireServer(name: string, ...: any): boolean
	local remote = Remotes.get(name, 5)
	if not remote then
		return false
	end
	remote:FireServer(...)
	return true
end

return Remotes
