# roblox-starter

Genre-neutral Rojo starter for Roblox games: validated server-side interactions, a session state
machine with atomic restart, a mesh manifest library, a lighting applier with singleton post effects,
and a small client juice kit. No game content is included.

## Start a new game from it
1. Create the game from this template (clean history, its own repo): `roblox-new-game my-game` (installed by [roblox-workflow](https://github.com/estebanhirzfeld/roblox-workflow)), or on GitHub use **Use this template**. The Gentle Shell `roblox` skill offers this automatically when you start a new game.
2. Change `"name"` in `default.project.json`; set `"game"` in `art/style.json`.
3. Fill in `docs/contracts.md` (core loop, first 60 s, session scenario, modules, guardian-owned list).
4. Fill in `art/style.json` (palette, lighting, scale, ui, cameras, `prompt_style`).
5. Tag collectible instances with `Config.COLLECTIBLE_TAG` (`"Collectible"`); give each a `Visual` Model child.
6. Register every RemoteEvent with `Remotes.register(name, validator, handler)`; validate
   Touched / ProximityPrompt / ClickDetector rewards server-side with `InteractionCheck`.
7. Bind `ServerStorage.RebuildWorld.OnInvoke` in your world builder (set attribute `HasHandler = true`
   on it) so a restart waits for the rebuild; the session stays `"ended"` until it returns `true`.

## Layout
```
default.project.json   Rojo project (Shared, Assets, ArtStyle, Server, Build, Client)
art/style.json         art bible template (LightingStyle, realistic overrides, scale, ui, cameras)
assets/manifest.json   mesh-id manifest: name, meshId, textureId, size, source, tris, status
docs/contracts.md      contracts template
src/shared/            Config, InteractionCheck, Remotes, MeshLibrary, LightingApplier
src/server/            SessionService
src/build/             Lighting build script
src/client/            JuiceKit (module) + JuiceKitStart (LocalScript)
tests/                 Lune specs
tools/check.sh         type check + lint + format
```

## Checks
```
./tools/check.sh                              # ends with CHECK_OK (fetches globalTypes.d.luau if missing)
lune run tests/InteractionCheck.spec.luau
```
Requires `rojo`, `luau-lsp`, `selene`, `stylua`, `lune`, `curl`.

## Slice 0 checklist
- [ ] Open the shell in the game repo root.
- [ ] Human runs `rojo serve` in its own terminal (agents never start or stop it).
- [ ] Clean template: delete Baseplate, the default SpawnLocation and ALL template post effects;
      exactly one of each effect (find-or-create singletons).
- [ ] `.gitignore` contains `/build/`.
- [ ] Human uses Save-to-File once (`save_place` only works after that).
- [ ] `Lighting.LightingStyle` matches `art/style.json` when read in Play (the applier sets it via pcall;
      set it by hand only if the Play read does not match).
- [ ] Rename `"name"` in `default.project.json` and `"game"` in `art/style.json`.
- [ ] Capture at t=0 and t=+10 s proving no burn-out.
- [ ] `./tools/check.sh` ends with CHECK_OK and the Lune tests pass.

## Human steps
1. `rojo serve` in a dedicated terminal; connect the Rojo plugin in Studio.
2. File > Save to File once.
3. Set Lighting > LightingStyle by hand only if a Play read shows the applier could not write it.
4. Data or purchase games: publish a private place, enable API access, create placeholder products.

## Notes
- `art/style.json` is the source of truth for lighting: `LightingApplier.apply()` runs at every server
  start, so lighting changed only in Edit is overwritten in Play. Change style.json, capture in Play.
- The template Sky is left alone unless `lighting.Sky` exists (Skybox*, Sun/MoonTextureId, StarCount,
  CelestialBodiesShown, Sun/MoonAngularSize).
- `Workspace.FallenPartsDestroyHeight` is not script-writable: set it in `default.project.json`.
- End a session from another server service with `ServerStorage.EndSession:Invoke()`; never write
  `SessionState` directly (the timer would keep running).

The Gentle Shell skill, agents and profile notes that drive this starter live in [roblox-workflow](https://github.com/estebanhirzfeld/roblox-workflow).
