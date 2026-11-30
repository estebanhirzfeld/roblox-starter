# Verification record: checkpoints

Origin: extracted from tycoon-mini commit `8912a84` (CheckpointRules, CheckpointService, tests). The origin code was exercised in Studio Play in that game (real movement, restart, second run) and signed by the guardian at `0c532ab` (`signed-with-findings`; H1 and M2 fixed, M3 fixed afterwards by the column gate, signature void again after that fix). Origin evidence lives in that repo: `docs/v3-evidence.md`, `docs/guardian-sign.md`.

## What this extraction changed (so the old evidence does not transfer unchanged)
- Game names removed: container `SectorA` -> `CheckpointConfig.CONTAINER`, pad names via config, constants moved to config with the same values.
- Stage count read from the container attribute `StageCount` instead of the game's `Config.STAGE_COUNT`.
- End of run now calls `ServerStorage.EndSession` (v3.1 SessionService) instead of writing `SessionState` directly.
- New `CheckpointConfig.spec` (coupling gate/reach).

## Observed (2026-11-30, `sh tools/check-piece.sh checkpoints`, inside a copy of the starter at this commit)
- `tools/check.sh`: CHECK_OK (luau-lsp, selene, stylua), 0 errors, 0 warnings.
- Lune: CheckpointConfig 4/4, CheckpointRules 37/37, GuardianCheckpoint 89/89, InteractionCheck 45/45.
- Negative checks: `PAD_TRIGGER_ABOVE = 20` fails `top corner inside reach`; `= 6` fails `column covers a full jump`.

## NOT verified (gaps)
- **Guardian sign**: none on this extraction. The piece is guarded, so it is UNSIGNED until `sign` runs on this exact commit.
- **Studio**: the extracted code has not been run in Studio Play. The first game that uses it must run a real-input scenario (walk the course, held-jump crossing, restart, second run) and record Verified or Assumed here.
- Multiplayer and rejoin: global session state (one player finishing ends the run for everyone) is a known residual from the origin sign; not changed here.
- Real-input bot spec: the Rehearse driver is not finished (see roblox-workflow `odd/tasks/playtest-bot.md`).
