--!strict
-- CheckpointConfig.luau
-- Tunables for the checkpoints piece. Change values here, never in CheckpointService.
--
-- Coupling (guarded by tests/CheckpointConfig.spec.luau): the poll accepts a character inside a column above
-- the pad; the farthest accepted point must stay inside InteractionCheck reach for the pad size, or a player
-- who holds jump can cross a pad without the stage counting.

return table.freeze({
	-- Workspace folder (or Model) holding the pads. The world builder creates it and must set the integer
	-- attribute `StageCount` on it (number of numbered pads, excluding the spawn pad).
	CONTAINER = "Course",
	SPAWN_NAME = "Spawn", -- stage 0 pad
	PAD_PREFIX = "Checkpoint", -- numbered pads: Checkpoint1 .. CheckpointN
	-- Pad footprint the gate numbers below were derived for (studs). Pads must be at least this wide.
	PAD_SIZE = Vector3.new(12, 1, 12),
	POLL_SECONDS = 0.1,
	PAD_TRIGGER_HORIZONTAL = 7, -- studs from the pad centre
	PAD_TRIGGER_BELOW = 4,
	PAD_TRIGGER_ABOVE = 12, -- a full jump above the pad still counts
	RESPAWN_LIFT = 4, -- studs above the pad so a respawned character never starts inside it
})
