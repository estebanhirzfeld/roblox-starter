--!strict
-- LightingApplier.luau
-- Applies lighting and post-processing from art/style.json (Rojo-synced at ReplicatedStorage.ArtStyle),
-- removes foreign template post effects, maintains singletons, and attempts LightingStyle via pcall.
-- art/style.json is the source of truth: apply() runs at every server start, so lighting changed only
-- in Edit mode is overwritten in Play. Change style.json, then capture in Play.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(script.Parent.Config)

local STYLE_MODULE_NAME = "ArtStyle"
local REALISTIC_DEFAULT_EXPOSURE = -0.3

local SINGLETON_NAMES: { [string]: boolean } = {
	Atmosphere = true,
	BloomEffect = true,
	ColorCorrectionEffect = true,
	DepthOfFieldEffect = true,
	SunRaysEffect = true,
}

local LightingApplier = {}

local function parseColor(value: any, fallback: Color3): Color3
	if typeof(value) == "Color3" then
		return value
	end
	if typeof(value) == "string" and value ~= "" then
		local ok, color = pcall(Color3.fromHex, value)
		if ok then
			return color
		end
	end
	return fallback
end

local function getOrMake(parent: Instance, className: string, name: string): Instance
	local found = parent:FindFirstChild(name)
	if found and found.ClassName == className then
		return found
	end
	if found then
		found:Destroy()
	end
	local created = Instance.new(className)
	created.Name = name
	created.Parent = parent
	return created
end

local function loadStyleData(styleOverride: { [string]: any }?): { [string]: any }?
	if styleOverride then
		return styleOverride
	end
	local styleModule = ReplicatedStorage:FindFirstChild(STYLE_MODULE_NAME)
	if not styleModule or not styleModule:IsA("ModuleScript") then
		return nil
	end
	local ok, decoded = pcall(require, styleModule)
	if not ok or typeof(decoded) ~= "table" then
		warn(`LightingApplier: failed to load {STYLE_MODULE_NAME}: {tostring(decoded)}`)
		return nil
	end
	return decoded :: { [string]: any }
end

-- Removes template or foreign post-processing instances and duplicates so effects never stack:
-- only the first instance named after its class (the singleton) survives.
function LightingApplier.removeForeignPostEffects()
	local kept: { [string]: boolean } = {}
	for _, child in Lighting:GetChildren() do
		if
			child:IsA("BloomEffect")
			or child:IsA("SunRaysEffect")
			or child:IsA("DepthOfFieldEffect")
			or child:IsA("ColorCorrectionEffect")
			or child:IsA("Atmosphere")
		then
			if
				SINGLETON_NAMES[child.Name]
				and child.Name == child.ClassName
				and not kept[child.Name]
			then
				kept[child.Name] = true
			else
				child:Destroy()
			end
		end
	end
end

local function applyLightingStyle(styleName: string)
	-- LightingStyle is place-level and may not be writable from scripts in every context.
	-- If pcall fails, the operator sets Lighting > LightingStyle manually in Studio.
	pcall(function()
		local enumTable = (Enum :: any).LightingStyle
		if enumTable and enumTable[styleName] then
			(Lighting :: any).LightingStyle = enumTable[styleName]
		end
	end)
end

function LightingApplier.apply(styleOverride: { [string]: any }?): boolean
	LightingApplier.removeForeignPostEffects()

	local style = loadStyleData(styleOverride)
	if not style then
		return false
	end

	local lightingBlock = style.lighting
	if typeof(lightingBlock) ~= "table" then
		return false
	end

	local base: { [string]: any } = if typeof(lightingBlock.Lighting) == "table"
		then table.clone(lightingBlock.Lighting)
		else {}
	local realistic: { [string]: any }? = if typeof(lightingBlock.realistic) == "table"
		then lightingBlock.realistic
		else nil

	if Config.REALISTIC_LIGHTING and realistic then
		for key, value in realistic do
			base[key] = value
		end
		if base.ExposureCompensation == nil then
			base.ExposureCompensation = REALISTIC_DEFAULT_EXPOSURE
		end
	end

	if typeof(base.ClockTime) == "number" then
		Lighting.ClockTime = base.ClockTime
	end
	if typeof(base.GeographicLatitude) == "number" then
		Lighting.GeographicLatitude = base.GeographicLatitude
	end
	if typeof(base.Brightness) == "number" then
		Lighting.Brightness = base.Brightness
	end
	if base.Ambient ~= nil then
		Lighting.Ambient = parseColor(base.Ambient, Lighting.Ambient)
	end
	if base.OutdoorAmbient ~= nil then
		Lighting.OutdoorAmbient = parseColor(base.OutdoorAmbient, Lighting.OutdoorAmbient)
	end
	if base.ColorShift_Top ~= nil then
		Lighting.ColorShift_Top = parseColor(base.ColorShift_Top, Lighting.ColorShift_Top)
	end
	if base.ColorShift_Bottom ~= nil then
		Lighting.ColorShift_Bottom = parseColor(base.ColorShift_Bottom, Lighting.ColorShift_Bottom)
	end
	if typeof(base.EnvironmentDiffuseScale) == "number" then
		Lighting.EnvironmentDiffuseScale = base.EnvironmentDiffuseScale
	end
	if typeof(base.EnvironmentSpecularScale) == "number" then
		Lighting.EnvironmentSpecularScale = base.EnvironmentSpecularScale
	end
	if typeof(base.GlobalShadows) == "boolean" then
		Lighting.GlobalShadows = base.GlobalShadows
	end
	if typeof(base.ShadowSoftness) == "number" then
		Lighting.ShadowSoftness = base.ShadowSoftness
	end
	if typeof(base.ExposureCompensation) == "number" then
		Lighting.ExposureCompensation = base.ExposureCompensation
	elseif not Config.REALISTIC_LIGHTING then
		Lighting.ExposureCompensation = 0
	end

	local desiredStyle = if Config.REALISTIC_LIGHTING
		then (if typeof(base.LightingStyle) == "string" then base.LightingStyle else "Realistic")
		else "Soft"
	applyLightingStyle(desiredStyle)

	if typeof(lightingBlock.Atmosphere) == "table" then
		local atmCfg = lightingBlock.Atmosphere
		local atmosphere = getOrMake(Lighting, "Atmosphere", "Atmosphere")
		if atmosphere:IsA("Atmosphere") then
			if typeof(atmCfg.Density) == "number" then
				atmosphere.Density = atmCfg.Density
			end
			if typeof(atmCfg.Offset) == "number" then
				atmosphere.Offset = atmCfg.Offset
			end
			if atmCfg.Color ~= nil then
				atmosphere.Color = parseColor(atmCfg.Color, atmosphere.Color)
			end
			if atmCfg.Decay ~= nil then
				atmosphere.Decay = parseColor(atmCfg.Decay, atmosphere.Decay)
			end
			if typeof(atmCfg.Glare) == "number" then
				atmosphere.Glare = atmCfg.Glare
			end
			if typeof(atmCfg.Haze) == "number" then
				atmosphere.Haze = atmCfg.Haze
			end
		end
	end

	if typeof(lightingBlock.ColorCorrectionEffect) == "table" then
		local ccCfg = lightingBlock.ColorCorrectionEffect
		local cc = getOrMake(Lighting, "ColorCorrectionEffect", "ColorCorrectionEffect")
		if cc:IsA("ColorCorrectionEffect") then
			if typeof(ccCfg.Enabled) == "boolean" then
				cc.Enabled = ccCfg.Enabled
			end
			if typeof(ccCfg.Brightness) == "number" then
				cc.Brightness = ccCfg.Brightness
			end
			if typeof(ccCfg.Contrast) == "number" then
				cc.Contrast = ccCfg.Contrast
			end
			if typeof(ccCfg.Saturation) == "number" then
				cc.Saturation = ccCfg.Saturation
			end
			if ccCfg.TintColor ~= nil then
				cc.TintColor = parseColor(ccCfg.TintColor, cc.TintColor)
			end
		end
	end

	if typeof(lightingBlock.BloomEffect) == "table" then
		local bloomCfg = lightingBlock.BloomEffect
		local bloom = getOrMake(Lighting, "BloomEffect", "BloomEffect")
		if bloom:IsA("BloomEffect") then
			if typeof(bloomCfg.Enabled) == "boolean" then
				bloom.Enabled = bloomCfg.Enabled
			end
			if typeof(bloomCfg.Intensity) == "number" then
				bloom.Intensity = bloomCfg.Intensity
			end
			if typeof(bloomCfg.Size) == "number" then
				bloom.Size = bloomCfg.Size
			end
			if typeof(bloomCfg.Threshold) == "number" then
				bloom.Threshold = bloomCfg.Threshold
			end
		end
	end

	if typeof(lightingBlock.DepthOfFieldEffect) == "table" then
		local dofCfg = lightingBlock.DepthOfFieldEffect
		local dof = getOrMake(Lighting, "DepthOfFieldEffect", "DepthOfFieldEffect")
		if dof:IsA("DepthOfFieldEffect") then
			if typeof(dofCfg.Enabled) == "boolean" then
				dof.Enabled = dofCfg.Enabled
			end
			if typeof(dofCfg.FarIntensity) == "number" then
				dof.FarIntensity = dofCfg.FarIntensity
			end
			if typeof(dofCfg.NearIntensity) == "number" then
				dof.NearIntensity = dofCfg.NearIntensity
			end
			if typeof(dofCfg.InFocusRadius) == "number" then
				dof.InFocusRadius = dofCfg.InFocusRadius
			end
			if typeof(dofCfg.FocusDistance) == "number" then
				dof.FocusDistance = dofCfg.FocusDistance
			end
		end
	end

	if typeof(lightingBlock.SunRaysEffect) == "table" then
		local sunCfg = lightingBlock.SunRaysEffect
		local sunRays = getOrMake(Lighting, "SunRaysEffect", "SunRaysEffect")
		if sunRays:IsA("SunRaysEffect") then
			if typeof(sunCfg.Enabled) == "boolean" then
				sunRays.Enabled = sunCfg.Enabled
			end
			if typeof(sunCfg.Intensity) == "number" then
				sunRays.Intensity = sunCfg.Intensity
			end
			if typeof(sunCfg.Spread) == "number" then
				sunRays.Spread = sunCfg.Spread
			end
		end
	end

	-- Optional: the template Sky is not managed unless style.json has a lighting.Sky block.
	if typeof(lightingBlock.Sky) == "table" then
		local skyCfg = lightingBlock.Sky
		local sky = getOrMake(Lighting, "Sky", "Sky")
		if sky:IsA("Sky") then
			local function textureId(value: any, current: string): string
				return if typeof(value) == "string" then value else current
			end
			sky.SkyboxBk = textureId(skyCfg.SkyboxBk, sky.SkyboxBk)
			sky.SkyboxDn = textureId(skyCfg.SkyboxDn, sky.SkyboxDn)
			sky.SkyboxFt = textureId(skyCfg.SkyboxFt, sky.SkyboxFt)
			sky.SkyboxLf = textureId(skyCfg.SkyboxLf, sky.SkyboxLf)
			sky.SkyboxRt = textureId(skyCfg.SkyboxRt, sky.SkyboxRt)
			sky.SkyboxUp = textureId(skyCfg.SkyboxUp, sky.SkyboxUp)
			sky.SunTextureId = textureId(skyCfg.SunTextureId, sky.SunTextureId)
			sky.MoonTextureId = textureId(skyCfg.MoonTextureId, sky.MoonTextureId)
			if typeof(skyCfg.StarCount) == "number" then
				sky.StarCount = math.max(0, math.floor(skyCfg.StarCount))
			end
			if typeof(skyCfg.CelestialBodiesShown) == "boolean" then
				sky.CelestialBodiesShown = skyCfg.CelestialBodiesShown
			end
			if typeof(skyCfg.SunAngularSize) == "number" then
				sky.SunAngularSize = skyCfg.SunAngularSize
			end
			if typeof(skyCfg.MoonAngularSize) == "number" then
				sky.MoonAngularSize = skyCfg.MoonAngularSize
			end
		end
	end

	return true
end

return LightingApplier
