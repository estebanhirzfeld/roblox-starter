--!strict
-- Config.luau
-- Shared starter configuration flags and defaults.

return table.freeze({
	-- Session duration in seconds; set to 0 for open-ended sessions without a countdown.
	SESSION_SECONDS = 120,
	-- CollectionService tag for animated/collectible items.
	COLLECTIBLE_TAG = "Collectible",
	-- Look flags:
	-- true = Realistic look (LightingStyle.Realistic + lighting.realistic overrides from art/style.json);
	-- false = Soft look, cheaper on mobile. LightingStyle is place-level: LightingApplier tries
	-- to set it with pcall, and the operator also sets Lighting > LightingStyle in Studio.
	REALISTIC_LIGHTING = true,
	-- true = client-side ambient glints and collectible highlight pulse in JuiceKit.
	AMBIENCE = true,
})
