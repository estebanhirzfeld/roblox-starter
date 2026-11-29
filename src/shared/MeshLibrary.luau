--!strict
-- MeshLibrary.luau
-- Reads assets/manifest.json (Rojo-synced as ReplicatedStorage.Assets.manifest), rebuilds/restores
-- MeshParts via InsertService:CreateMeshPartAsync once into a template cache, and clones them.

local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

export type ManifestEntry = {
	name: string,
	meshId: string,
	textureId: string?,
	size: { number }?,
	source: string?,
	tris: number?,
	status: string?,
}

local ASSETS_FOLDER_NAME = "Assets"
local MANIFEST_MODULE_NAME = "manifest"
local ASSETS_WAIT_SECONDS = 5

local MeshLibrary = {}

local templateCache: { [string]: Instance } = {}

function MeshLibrary.normalizeAssetId(id: string): string
	if id == "" then
		return ""
	end
	if string.find(id, "://", 1, true) then
		return id
	end
	return "rbxassetid://" .. id
end

local function getAssetsFolder(): Instance?
	local existing = ReplicatedStorage:FindFirstChild(ASSETS_FOLDER_NAME)
	if existing then
		return existing
	end
	return ReplicatedStorage:WaitForChild(ASSETS_FOLDER_NAME, ASSETS_WAIT_SECONDS)
end

-- Loads assets/manifest.json (synced as a ModuleScript by Rojo) keyed by entry.name.
function MeshLibrary.loadManifest(): { [string]: ManifestEntry }
	local byName: { [string]: ManifestEntry } = {}
	local assets = getAssetsFolder()
	if not assets then
		return byName
	end
	local manifestModule = assets:FindFirstChild(MANIFEST_MODULE_NAME)
	if not manifestModule or not manifestModule:IsA("ModuleScript") then
		return byName
	end
	local ok, decoded = pcall(require, manifestModule)
	if not ok or typeof(decoded) ~= "table" then
		warn(`MeshLibrary: failed to load manifest: {tostring(decoded)}`)
		return byName
	end
	for _, entry in decoded :: { ManifestEntry } do
		if typeof(entry) == "table" and typeof(entry.name) == "string" and entry.name ~= "" then
			byName[entry.name] = entry
		end
	end
	return byName
end

-- Rebuilds an empty MeshPart (e.g. from an .rbxm backup where MeshId was stripped) from a
-- published meshId, preserving Name, Size, CFrame, Color, Material, and TextureID.
function MeshLibrary.restoreMesh(part: MeshPart, meshId: string, textureId: string?): boolean
	local assetUrl = MeshLibrary.normalizeAssetId(meshId)
	if assetUrl == "" then
		return false
	end
	local ok, fresh = pcall(function()
		return InsertService:CreateMeshPartAsync(
			assetUrl,
			Enum.CollisionFidelity.Box,
			Enum.RenderFidelity.Automatic
		)
	end)
	if not ok then
		warn(`MeshLibrary: mesh {assetUrl} failed to load: {fresh}`)
		return false
	end
	fresh.Name = part.Name
	fresh.Size = part.Size
	fresh.CFrame = part.CFrame
	fresh.TextureID = if textureId and textureId ~= ""
		then MeshLibrary.normalizeAssetId(textureId)
		else part.TextureID
	fresh.Color = part.Color
	fresh.Material = part.Material
	fresh.Anchored = true
	fresh.Parent = part.Parent
	part:Destroy()
	return true
end

local function makeInert(root: Instance)
	local descendants = root:GetDescendants()
	table.insert(descendants, root)
	for _, item in descendants do
		if item:IsA("Script") or item:IsA("LocalScript") or item:IsA("ModuleScript") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanTouch = false
			item.CanQuery = false
		end
	end
end

local function createFromManifest(entry: ManifestEntry): MeshPart?
	local assetUrl = MeshLibrary.normalizeAssetId(entry.meshId)
	if assetUrl == "" then
		return nil
	end
	local ok, meshPart = pcall(function()
		return InsertService:CreateMeshPartAsync(
			assetUrl,
			Enum.CollisionFidelity.Box,
			Enum.RenderFidelity.Automatic
		)
	end)
	if not ok then
		warn(`MeshLibrary: CreateMeshPartAsync failed for {entry.name} ({assetUrl}): {meshPart}`)
		return nil
	end
	meshPart.Name = entry.name
	meshPart.Anchored = true
	if entry.textureId and entry.textureId ~= "" then
		meshPart.TextureID = MeshLibrary.normalizeAssetId(entry.textureId)
	end
	if entry.size and #entry.size >= 3 then
		meshPart.Size = Vector3.new(entry.size[1], entry.size[2], entry.size[3])
	end
	return meshPart
end

-- Returns a cached template (Model from Assets or MeshPart from manifest). Failed loads are not
-- cached so a later call can retry.
function MeshLibrary.getTemplate(name: string): Instance?
	local cached = templateCache[name]
	if cached then
		return cached
	end

	local manifest = MeshLibrary.loadManifest()
	local entry = manifest[name]
	local assets = getAssetsFolder()
	local backupModel = if assets then assets:FindFirstChild(name) else nil

	if backupModel and backupModel:IsA("Model") then
		local restored = backupModel:Clone()
		local allRestored = true
		if entry and entry.meshId ~= "" then
			for _, descendant in restored:GetDescendants() do
				if descendant:IsA("MeshPart") and descendant.MeshId == "" then
					allRestored = MeshLibrary.restoreMesh(descendant, entry.meshId, entry.textureId)
						and allRestored
				end
			end
		end
		makeInert(restored)
		if allRestored then
			templateCache[name] = restored
		end
		return restored
	end

	if entry then
		local meshPart = createFromManifest(entry)
		if meshPart then
			makeInert(meshPart)
			templateCache[name] = meshPart
			return meshPart
		end
	end

	return nil
end

local DEFAULT_FALLBACK_SIZE = Vector3.new(2, 2, 2)

-- Primitive stand-in used when a template is missing or its mesh failed to load, so gameplay and
-- hitboxes keep working. Uses the manifest size when present.
function MeshLibrary.makePrimitive(name: string, size: Vector3?): Part
	local entry = MeshLibrary.loadManifest()[name]
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanTouch = false
	part.CanQuery = false
	part.Material = Enum.Material.SmoothPlastic
	part.Size = if size
		then size
		elseif entry and entry.size and #entry.size >= 3 then Vector3.new(
			entry.size[1],
			entry.size[2],
			entry.size[3]
		)
		else DEFAULT_FALLBACK_SIZE
	return part
end

-- Clones a cached template ready for world placement (anchored, scriptless, non-queryable).
-- Never returns nil: falls back to a primitive Part when the template is unavailable.
function MeshLibrary.clone(name: string, fallbackSize: Vector3?): Instance
	local template = MeshLibrary.getTemplate(name)
	if not template then
		return MeshLibrary.makePrimitive(name, fallbackSize)
	end
	local copy = template:Clone()
	makeInert(copy)
	return copy
end

-- Pre-warms templates for every entry in assets/manifest.json. Returns cached count.
function MeshLibrary.preloadAll(): number
	local count = 0
	for name, entry in MeshLibrary.loadManifest() do
		if entry.meshId ~= "" and MeshLibrary.getTemplate(name) ~= nil then
			count += 1
		end
	end
	return count
end

function MeshLibrary.clearCache()
	for _, template in templateCache do
		template:Destroy()
	end
	table.clear(templateCache)
end

return MeshLibrary
