--!strict
-- JuiceKit.luau
-- Client-only visual/audio feedback kit:
--   1) Tag-driven bob/spin/tilt on child visuals of Config.COLLECTIBLE_TAG instances (hitbox never moves).
--   2) Optional client-local ambience (glint particles + nearest collectible highlight pulse) when
--      Config.AMBIENCE ~= false.
--   3) Reusable pickup burst, floating label, optional sound, and UIScale GUI pop helpers.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

export type PickupBurstOptions = {
	color: Color3?,
	labelText: string?,
	soundId: string?,
	soundVolume: number?,
}

local COLLECTIBLE_TAG = Config.COLLECTIBLE_TAG
local VISUAL_CHILD_NAME = "Visual"
local VISUAL_WAIT_SECONDS = 2
local ANIMATE_RADIUS_STUDS = 250

local BOB_AMPLITUDE_STUDS = 0.65
local BOB_PERIOD_SECONDS = 2.2
local SPIN_DEGREES_PER_SECOND = 100
local TILT_DEGREES = 6
local TILT_PERIOD_X_SECONDS = 3.1
local TILT_PERIOD_Z_SECONDS = 2.7

local AMBIENCE_FOLDER_NAME = "AmbienceLocal"
local SOFT_PARTICLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local GLINT_AREA_STUDS = Vector3.new(90, 1, 90)
local GLINT_HEIGHT_ABOVE_FOCUS_STUDS = 2
local HIGHLIGHT_MAX_COUNT = 8
local HIGHLIGHT_FILL_TRANSPARENCY = 0.93
local HIGHLIGHT_OUTLINE_BASE = 0.8
local HIGHLIGHT_OUTLINE_PULSE = 0.12
local HIGHLIGHT_PULSE_PERIOD_SECONDS = 1.6
local HIGHLIGHT_REASSIGN_SECONDS = 0.25

local TAU = math.pi * 2
local BOB_SPEED = TAU / BOB_PERIOD_SECONDS
local SPIN_SPEED = math.rad(SPIN_DEGREES_PER_SECOND)
local TILT_RADIANS = math.rad(TILT_DEGREES)
local PULSE_SPEED = TAU / HIGHLIGHT_PULSE_PERIOD_SECONDS

type Entry = {
	hitbox: Instance,
	anchor: BasePart,
	model: Model,
	center: Vector3,
	offset: CFrame,
	phase: number,
}

local JuiceKit = {}

local started = false
local entries: { Entry } = {}
local byHitbox: { [Instance]: Entry } = {}
local pending: { [Instance]: boolean } = {}
local connections: { RBXScriptConnection } = {}

local ambienceRoot: Folder? = nil
local glintPart: Part? = nil
local highlights: { Highlight } = {}
local assigned: { Entry? } = {}
local sinceReassign = HIGHLIGHT_REASSIGN_SECONDS

local function readPaletteColor(key: string, fallback: Color3): Color3
	local artModule = ReplicatedStorage:FindFirstChild("ArtStyle")
	if not artModule or not artModule:IsA("ModuleScript") then
		return fallback
	end
	local ok, data = pcall(require, artModule)
	if not ok or typeof(data) ~= "table" or typeof(data.palette) ~= "table" then
		return fallback
	end
	local hex = data.palette[key]
	if typeof(hex) == "string" and hex ~= "" then
		local hexOk, color = pcall(Color3.fromHex, hex)
		if hexOk then
			return color
		end
	end
	return fallback
end

local function phaseFor(position: Vector3): number
	local hash = math.sin(position.X * 12.9898 + position.Z * 78.233 + position.Y * 37.719)
	return (hash * 43758.5453) % 1 * TAU
end

local function findVisualModel(instance: Instance): Model?
	local named = instance:FindFirstChild(VISUAL_CHILD_NAME)
	if named and named:IsA("Model") then
		return named
	end
	return instance:FindFirstChildOfClass("Model")
end

local function findAnchorPart(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	end
	if instance:IsA("Model") then
		return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart")
	end
	return nil
end

local function removeEntry(hitbox: Instance)
	pending[hitbox] = nil
	local entry = byHitbox[hitbox]
	if not entry then
		return
	end
	byHitbox[hitbox] = nil
	local index = table.find(entries, entry)
	if index then
		entries[index] = entries[#entries]
		entries[#entries] = nil
	end
	for slot = 1, HIGHLIGHT_MAX_COUNT do
		if assigned[slot] == entry then
			assigned[slot] = nil
			if highlights[slot] then
				highlights[slot].Enabled = false
				highlights[slot].Adornee = nil
			end
		end
	end
end

local function addCollectible(instance: Instance)
	if byHitbox[instance] or pending[instance] then
		return
	end
	local anchor = findAnchorPart(instance)
	if not anchor then
		return
	end
	pending[instance] = true
	task.spawn(function()
		local model = findVisualModel(instance)
		if not model then
			local waited = instance:WaitForChild(VISUAL_CHILD_NAME, VISUAL_WAIT_SECONDS)
			if waited and waited:IsA("Model") then
				model = waited
			end
		end
		if not pending[instance] then
			return
		end
		pending[instance] = nil
		if not model or not instance.Parent then
			return
		end
		local base = model:GetPivot()
		local boxCFrame = model:GetBoundingBox()
		local center = boxCFrame.Position
		local entry: Entry = {
			hitbox = instance,
			anchor = anchor,
			model = model,
			center = center,
			offset = base - center,
			phase = phaseFor(center),
		}
		byHitbox[instance] = entry
		table.insert(entries, entry)
	end)
end

local function setupAmbience(primaryColor: Color3)
	local root = Instance.new("Folder")
	root.Name = AMBIENCE_FOLDER_NAME
	root.Parent = Workspace
	ambienceRoot = root

	local part = Instance.new("Part")
	part.Name = "Glints"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = GLINT_AREA_STUDS
	part.Parent = root
	glintPart = part

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "AmbientGlints"
	emitter.Texture = SOFT_PARTICLE_TEXTURE
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Color = ColorSequence.new(primaryColor, Color3.new(1, 1, 1))
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.5, 0.45),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Rate = 10
	emitter.Lifetime = NumberRange.new(3, 5)
	emitter.Speed = NumberRange.new(0.3, 0.8)
	emitter.Acceleration = Vector3.new(0, 0.5, 0)
	emitter.SpreadAngle = Vector2.new(20, 20)
	emitter.RotSpeed = NumberRange.new(-30, 30)
	emitter.Parent = part

	for i = 1, HIGHLIGHT_MAX_COUNT do
		local highlight = Instance.new("Highlight")
		highlight.Name = "CollectibleGlow"
		highlight.FillColor = primaryColor
		highlight.FillTransparency = HIGHLIGHT_FILL_TRANSPARENCY
		highlight.OutlineColor = Color3.new(1, 1, 1)
		highlight.OutlineTransparency = HIGHLIGHT_OUTLINE_BASE
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Enabled = false
		highlight.Parent = root
		highlights[i] = highlight
	end
end

local function reassignHighlights(cameraPosition: Vector3)
	if #highlights == 0 then
		return
	end
	local maxDistanceSquared = ANIMATE_RADIUS_STUDS * ANIMATE_RADIUS_STUDS
	local ranked: { { entry: Entry, distance: number } } = {}
	for _, entry in entries do
		if entry.hitbox.Parent and entry.model.Parent then
			local delta = entry.anchor.Position - cameraPosition
			local distSq = delta:Dot(delta)
			if distSq <= maxDistanceSquared then
				table.insert(ranked, { entry = entry, distance = distSq })
			end
		end
	end
	table.sort(ranked, function(a, b)
		return a.distance < b.distance
	end)
	for slot = 1, HIGHLIGHT_MAX_COUNT do
		local highlight = highlights[slot]
		local match = ranked[slot]
		if match then
			assigned[slot] = match.entry
			highlight.Adornee = match.entry.model
			highlight.Enabled = true
		else
			assigned[slot] = nil
			highlight.Adornee = nil
			highlight.Enabled = false
		end
	end
end

function JuiceKit.start()
	if started then
		return
	end
	started = true

	local primaryColor = readPaletteColor("primary", Color3.fromRGB(245, 183, 0))
	if Config.AMBIENCE ~= false then
		setupAmbience(primaryColor)
	end

	for _, tagged in CollectionService:GetTagged(COLLECTIBLE_TAG) do
		addCollectible(tagged)
	end
	table.insert(
		connections,
		CollectionService:GetInstanceAddedSignal(COLLECTIBLE_TAG):Connect(addCollectible)
	)
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal(COLLECTIBLE_TAG):Connect(removeEntry)
	)

	table.insert(
		connections,
		RunService.Heartbeat:Connect(function(dt: number)
			local camera = Workspace.CurrentCamera
			if not camera then
				return
			end
			local cameraPosition = camera.CFrame.Position
			local t = os.clock()
			local radiusSquared = ANIMATE_RADIUS_STUDS * ANIMATE_RADIUS_STUDS

			local i = 1
			while i <= #entries do
				local entry = entries[i]
				if not entry.hitbox.Parent or not entry.model.Parent then
					removeEntry(entry.hitbox)
					continue
				end
				local delta = entry.center - cameraPosition
				if delta:Dot(delta) <= radiusSquared then
					local phase = entry.phase
					local bob = BOB_AMPLITUDE_STUDS * math.sin(t * BOB_SPEED + phase)
					local spin = t * SPIN_SPEED + phase
					local tiltX = TILT_RADIANS * math.sin(t * TAU / TILT_PERIOD_X_SECONDS + phase)
					local tiltZ = TILT_RADIANS
						* math.sin(t * TAU / TILT_PERIOD_Z_SECONDS + phase * 2)
					entry.model:PivotTo(
						CFrame.new(entry.center + Vector3.new(0, bob, 0))
							* CFrame.Angles(0, spin, 0)
							* CFrame.Angles(tiltX, 0, tiltZ)
							* entry.offset
					)
				end
				i += 1
			end

			if glintPart then
				glintPart.Position = camera.Focus.Position
					+ Vector3.new(0, GLINT_HEIGHT_ABOVE_FOCUS_STUDS, 0)
			end
			if #highlights > 0 then
				sinceReassign += dt
				if sinceReassign >= HIGHLIGHT_REASSIGN_SECONDS then
					sinceReassign = 0
					reassignHighlights(cameraPosition)
				end
				for slot = 1, HIGHLIGHT_MAX_COUNT do
					local entry = assigned[slot]
					if entry then
						highlights[slot].OutlineTransparency = HIGHLIGHT_OUTLINE_BASE
							+ HIGHLIGHT_OUTLINE_PULSE * math.sin(t * PULSE_SPEED + entry.phase)
					end
				end
			end
		end)
	)
end

function JuiceKit.stop()
	if not started then
		return
	end
	started = false
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	table.clear(entries)
	table.clear(byHitbox)
	table.clear(pending)
	table.clear(assigned)
	table.clear(highlights)
	glintPart = nil
	if ambienceRoot then
		ambienceRoot:Destroy()
		ambienceRoot = nil
	end
end

-- Spawns a short particle burst, optional floating text, and optional one-shot sound at root.
function JuiceKit.playPickupBurst(root: BasePart, options: PickupBurstOptions?)
	local primary = if options and options.color
		then options.color
		else readPaletteColor("primary", Color3.fromRGB(245, 183, 0))
	local strokeColor = readPaletteColor("ui_stroke", Color3.fromRGB(3, 7, 18))

	local attachment = Instance.new("Attachment")
	attachment.Name = "PickupBurstAttachment"
	attachment.Parent = root

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "PickupBurst"
	emitter.Color = ColorSequence.new(primary, Color3.new(1, 1, 1))
	emitter.Size = NumberSequence.new(0.55, 0)
	emitter.Lifetime = NumberRange.new(0.45, 0.75)
	emitter.Speed = NumberRange.new(12, 20)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 0
	emitter.LightEmission = 0.6
	emitter.Parent = attachment
	emitter:Emit(14)
	Debris:AddItem(attachment, 1)

	local localPlayer = Players.LocalPlayer
	local playerGui = if localPlayer then localPlayer:FindFirstChildOfClass("PlayerGui") else nil

	if options and options.labelText and options.labelText ~= "" and playerGui then
		local billboard = Instance.new("BillboardGui")
		billboard.Name = "PickupLabel"
		billboard.Adornee = root
		billboard.AlwaysOnTop = true
		billboard.Size = UDim2.fromOffset(90, 44)
		billboard.StudsOffset = Vector3.new(0, 3, 0)
		billboard.ResetOnSpawn = false
		billboard.Parent = playerGui

		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.FredokaOne
		label.Text = options.labelText
		label.TextColor3 = primary
		label.TextScaled = true
		label.Parent = billboard

		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Color = strokeColor
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		stroke.Parent = label

		local info = TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(billboard, info, { StudsOffset = Vector3.new(0, 7, 0) }):Play()
		TweenService:Create(label, info, { TextTransparency = 1 }):Play()
		TweenService:Create(stroke, info, { Transparency = 1 }):Play()
		Debris:AddItem(billboard, 0.8)
	end

	if options and options.soundId and options.soundId ~= "" then
		local sound = Instance.new("Sound")
		sound.Name = "PickupSfx"
		sound.SoundId = options.soundId
		sound.Volume = if options.soundVolume ~= nil then options.soundVolume else 0.7
		sound.Parent = playerGui or root
		sound:Play()
		Debris:AddItem(sound, 4)
	end
end

-- Center-anchored UIScale pop tween for HUD pills/badges without shifting layout at rest.
function JuiceKit.popGui(guiObject: GuiObject, scaleMultiplier: number?, durationSeconds: number?)
	local peak = if scaleMultiplier ~= nil then scaleMultiplier else 1.12
	local duration = if durationSeconds ~= nil then durationSeconds else 0.25

	local uiScale = guiObject:FindFirstChild("JuicePopScale")
	if not uiScale or not uiScale:IsA("UIScale") then
		local created = Instance.new("UIScale")
		created.Name = "JuicePopScale"
		created.Scale = 1
		created.Parent = guiObject
		uiScale = created
	end
	local scaleInstance = uiScale :: UIScale

	local restAnchor = guiObject.AnchorPoint
	local restPosition = guiObject.Position
	local halfSize = guiObject.AbsoluteSize / 2
	guiObject.AnchorPoint = Vector2.new(0.5, 0.5)
	guiObject.Position = restPosition
		+ UDim2.fromOffset(halfSize.X * (1 - restAnchor.X * 2), halfSize.Y * (1 - restAnchor.Y * 2))

	scaleInstance.Scale = 1
	local up = TweenService:Create(
		scaleInstance,
		TweenInfo.new(duration / 2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Scale = peak }
	)
	up.Completed:Connect(function(state: Enum.PlaybackState)
		if state ~= Enum.PlaybackState.Completed then
			return
		end
		local down = TweenService:Create(
			scaleInstance,
			TweenInfo.new(duration / 2, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Scale = 1 }
		)
		down.Completed:Connect(function(downState: Enum.PlaybackState)
			if downState == Enum.PlaybackState.Completed then
				guiObject.AnchorPoint = restAnchor
				guiObject.Position = restPosition
			end
		end)
		down:Play()
	end)
	up:Play()
end

return JuiceKit
