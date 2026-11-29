# Gentle Shell "roblox" profile (paste-ready)

The profile files are human-controlled: agents cannot read or write them. Paste these blocks yourself.

- Profiles: `~/.gentle-shell/config/gentle-ai/profiles.json` -> `profiles.roblox`
- Fallbacks: `~/.gentle-shell/config/gentle-ai/profile-fallbacks.json` -> `profiles.roblox`

Since workflow v3 the `roblox-*` agent files no longer pin `model:` in their frontmatter. The profile is the single source of truth, so every `roblox-*` role must appear here.

## profiles.roblox

```json
{
  "orchestrator":        { "model": "claude-bridge/claude-sonnet-5-5", "thinking": "medium" },
  "roblox-art-director": { "model": "antigravity/gemini-4-hydrogen",   "thinking": "high" },
  "roblox-asset-artist": { "model": "claude-bridge/claude-sonnet-5-5", "thinking": "medium" },
  "roblox-builder":      { "model": "nan/glm5.3-flash",                "thinking": "medium" },
  "roblox-critic":       { "model": "claude-bridge/claude-sonnet-5-5", "thinking": "medium" },
  "roblox-guardian":     { "model": "claude-bridge/claude-opus-5-5",   "thinking": "medium" },
  "claude-sonnet-5-5":   { "model": "claude-bridge/claude-sonnet-5-5", "thinking": "medium" },
  "gentle-ai-explore":   { "model": "nan/mimo-v2.6-flash",             "thinking": "medium" },
  "gentle-ai-worker":    { "model": "nan/glm5.3-flash",                "thinking": "medium" },
  "gentle-ai-verify":    { "model": "claude-bridge/claude-sonnet-5-5", "thinking": "medium" },
  "jd-judge-a":          { "model": "claude-bridge/claude-opus-5-5",   "thinking": "medium" },
  "jd-judge-b":          { "model": "nan/deepseek-v4-flash",           "thinking": "high" },
  "jd-fix-agent":        { "model": "nan/glm5.3-flash",                "thinking": "high" }
}
```

Keep your existing `review-*`, `deepseek-v4-flash-medium` and `glm-5.3-flash-medium` entries as they are.

The pinned writer for large or shared-file edits is the existing agent `claude-sonnet-5-5`. The skill routes those edits to it by name.

## profile-fallbacks.roblox

```json
{
  "*":                   [ { "model": "nan/deepseek-v4-flash", "thinking": "high" }, { "model": "nan/glm5.3" } ],
  "orchestrator":        [ { "model": "antigravity/gemini-4-hydrogen", "thinking": "high" }, { "model": "claude-bridge/claude-opus-5-5", "thinking": "medium" } ],
  "roblox-asset-artist": [ { "model": "antigravity/gemini-4-hydrogen", "thinking": "high" }, { "model": "claude-bridge/claude-opus-5-5", "thinking": "medium" } ],
  "roblox-critic":       [ { "model": "claude-bridge/claude-opus-5-5", "thinking": "medium" } ],
  "roblox-guardian":     [ { "model": "claude-bridge/claude-sonnet-5-5", "thinking": "high" } ],
  "roblox-art-director": [ { "model": "antigravity/gemini-3.8-flash", "thinking": "high" } ],
  "roblox-builder":      [ { "model": "nan/deepseek-v4-flash", "thinking": "medium" }, { "model": "nan/glm5.3" } ],
  "claude-sonnet-5-5":   [ { "model": "claude-bridge/claude-opus-5-5", "thinking": "medium" }, { "model": "antigravity/gemini-4-hydrogen", "thinking": "high" } ]
}
```

## Provider quotas (known limits)

- **Gemini (antigravity) quota is per account.** On 2026-11-28 it ran out with `RESOURCE_EXHAUSTED (code 429): Individual quota reached ... Resets in 162h`. Every `antigravity/*` model shares that quota, so `gemini-3.8-flash` is not a real fallback for `gemini-4-hydrogen`.
- **While Gemini is out, nothing in the profile can generate images.** Claude and nan models can read and judge images but not create them. The art director's `bible`, `assets` and `target` modes are blocked. Its `critique` mode can run on Claude.
- **Studio-side generation still works.** Roblox's own `generate_mesh`, `generate_material` and `generate_texture`, used by the asset artist, do not depend on the Gemini quota.
- **Spend Gemini only on image generation.** Do not use it for text writers or code; Claude and nan cover those. Keep the art-director budget for the target-look image and 2D assets.
- **Claude bridge quota** resets on its own window (about 5 hours). When it is out, the orchestrator falls back as listed above, and guarded work pauses.

## Why each change

- **Operator and asset artist fall back to Gemini, not nan.** Both run Studio and judge captures, so they need vision and reliable tool use. In the test run a flash model returned "completed" with no edit.
- **The critic has no Gemini fallback.** The art director is Gemini, and a critic of the same family would judge its own art. If Claude is out, the skill pauses visual judging and uses owner captures instead.
- **The guardian never degrades to a flash model.** If both Claude models are out, the skill pauses guarded work (data, purchases, the validation layer) and the rest of the slice continues.
- **The `*` fallback no longer starts with the Claude bridge.** That is the provider whose quota ran out mid-session.
- **The pinned writer falls back to Opus, then Gemini,** so large edits never land on a flash model.
