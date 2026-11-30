# Piece: checkpoints

**Purpose**: server-authoritative stage progress along a numbered course (spawn pad plus Checkpoint1..N). The player reaches each pad by moving; the client sends nothing. Serves the "progress through a challenge" return reason; ends the session at the last pad.
**Guarded**: yes (progress decision, server validation). Needs guardian `sign`; any edit to these files voids it.

## Files (copy into the game, keeping the paths)
- `src/shared/CheckpointRules.luau` pure acceptance rules (state, value, order, reach, speed). Needs starter `InteractionCheck`.
- `src/shared/CheckpointConfig.luau` every tunable (container name, pad naming, poll rate, trigger gate, respawn lift).
- `src/server/CheckpointService.server.luau` the poll, per-player `Stage`, respawn at the last pad, restart reset.
- `tests/` `CheckpointRules.spec`, `GuardianCheckpoint.spec` (hostile and real-movement cases), `CheckpointConfig.spec` (gate/reach coupling).

## Contract
- **World builder must**: create `workspace.<CONTAINER>` (default `Course`) holding parts named `Spawn` (stage 0) and `Checkpoint1..CheckpointN`, each pad at least 12x1x12; set the integer attribute `StageCount = N` on the container; rebuild atomically (SessionService waits for `ServerStorage.RebuildWorld`).
- **Starter dependencies**: `SessionService` (attributes `SessionState`, `ServerStorage.EndSession` BindableFunction, restart order from v3.1), `InteractionCheck`.
- **Exposes**: player attribute `Stage` (number, 0..N). No remotes, no client code. Reaching `CheckpointN` ends the run through `EndSession`.
- **Real input path**: the player walks or jumps onto the pad; the server polls the character position every `POLL_SECONDS` and claims only the next stage. Nothing else can advance `Stage`.
- **Gate rule** (tested): the farthest accepted point of the trigger column, `sqrt(HORIZONTAL^2 + ABOVE^2)`, must stay inside reach `padMagnitude/2 + InteractionCheck.REACH_SLACK_STUDS`, and `ABOVE` must cover a full jump. Change pad size or gate numbers only together, with `CheckpointConfig.spec` green.
- **Hostile cases covered**: non-number / NaN / infinite / out-of-range / skipped stage claims, too-fast travel, claim while ended, dead or stale character after restart, held-jump and airborne crossings (gate numbers), lag retry.

## Config keys
`CONTAINER`, `SPAWN_NAME`, `PAD_PREFIX`, `PAD_SIZE`, `POLL_SECONDS`, `PAD_TRIGGER_HORIZONTAL`, `PAD_TRIGGER_BELOW`, `PAD_TRIGGER_ABOVE`, `RESPAWN_LIFT` (see file for meaning). The config is a Luau module, not JSON.

## Use
`sh tools/check-piece.sh checkpoints` verifies it inside a throwaway copy of this starter. To use it in a game: copy `src/*` to `src/`, `tests/*` to `tests/`, build the course, add the specs to the game's test run.
