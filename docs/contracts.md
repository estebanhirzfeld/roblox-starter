# Contracts (TEMPLATE)

Replace every `<...>` placeholder per game. Builders implement against this file; the critic derives
the playtest scenario from it. Keep it short and concrete.

## Core loop
<One sentence: what the player does repeatedly, what they get, what ends or resets it.>
- Action: <verb>
- Reward: <what changes, where it is stored (attribute / DataStore)>
- Pressure: <timer, risk, competition, or none>

## First 60 seconds
| Time | What the player sees/does | What must be true |
| --- | --- | --- |
| 0-5 s | <spawn view, HUD visible> | <no overlap with mobile thumb zones, no errors in console> |
| 5-20 s | <first action> | <feedback within 100 ms> |
| 20-60 s | <loop repeats, first reward> | <progress is visible> |

## Session scenario
Scripted by the critic at stage 10 (timed capture at t = 2, 10, 30 s). Use the names defined in
`src/shared/Config.luau` and `SessionService`.
1. Join: `Workspace` attribute `SessionState == "running"`, `SessionTimeLeft == Config.SESSION_SECONDS`.
2. <Play action N times; expected state after each>.
3. End: <condition> -> `SessionState == "ended"`, end UI shown, rewards frozen.
4. Restart: the end UI fires `RequestRestart`; state stays `"ended"` until the world rebuild returns,
   then `"running"`, time reset, players respawned.
5. Rejected input: <client fires out of reach / too fast / wrong state> -> no reward, no error.
6. Multiplayer (only if >1 player per server): <2-3 clients, expected shared state>.

## Modules and contracts
Starter modules (generic, already implemented):
- `shared/Config.luau`: `SESSION_SECONDS`, `COLLECTIBLE_TAG = "Collectible"`, `REALISTIC_LIGHTING`, `AMBIENCE`.
- `shared/InteractionCheck.luau`: `withinReach`, `speedOk`, `rateOk` (pure, NaN/inf safe, Lune-tested).
- `shared/Remotes.luau`: `register(name, validator, handler, options?)` server-side;
  `get` / `fireServer` client-side. Client input is never trusted.
- `shared/MeshLibrary.luau`: manifest to cached MeshPart templates, primitive fallback.
- `shared/LightingApplier.luau`: lighting from `art/style.json`, singleton post effects.
- `server/SessionService.server.luau`: `SessionState` ("running" | "ended"), `SessionTimeLeft`,
  atomic restart through `ServerStorage.RebuildWorld`.
- `client/JuiceKit.luau`: tag-driven bob/spin, pickup FX, ambience (respects `Config.AMBIENCE`).

Game modules (fill in):
### <server|client|shared>/<Module>.<server|client>.luau
- Owns: <instances / attributes>
- Reads: <config, attributes>
- Writes: <what, and only on the server>
- Validation: <reach / rate / state checks through InteractionCheck or Remotes.register>

## Guardian-owned
Only the guardian signs these; builders must not change them without a round-trip.
- `shared/InteractionCheck.luau` and `tests/`
- `shared/Remotes.luau` and every `Remotes.register` call site
- Touched / ProximityPrompt / ClickDetector reward handlers
- <currency / inventory modules>
- <data persistence (requires a published place)>
- <purchases / ProcessReceipt (requires a published place)>

## Look flags (`src/shared/Config.luau`)
- `REALISTIC_LIGHTING` (default true): applies `lighting.realistic` overrides. `Lighting.LightingStyle`
  is place-level: the applier tries to set it with pcall, and the human also sets it in Studio. To
  turn it off, set the flag to false AND set LightingStyle = Soft (cheaper on phones).
- `AMBIENCE` (default true): client-only glints and highlight pulse. Set false to disable.
