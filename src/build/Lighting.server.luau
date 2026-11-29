--!strict
-- Lighting.server.luau
-- Applies art/style.json lighting and clears template post-processing effects on server start.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LightingApplier = require(ReplicatedStorage.Shared.LightingApplier)

LightingApplier.apply()
