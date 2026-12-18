# Manhunt Reimplementation (clean-room)

An original-code, Godot 4.4.1 (GDScript) third-person stealth game inspired by the
behavioral spec in `manhunt-reimplementation-prompt.md`. The original game data
(`/Manhunt` folder) is user-supplied; nothing copyrighted is bundled in this
repository or in exported builds.

## Tech stack

- Godot 4.4.1, GDScript only, Compatibility (OpenGL ES 3) renderer.
- Targets: Linux (x86_64), Windows (x86_64), Android (arm64-v8a, package
  `com.manhunt.game`).
- Deterministic fixed-timestep simulation (60 Hz) separate from rendering.
- All content (models, textures, audio, videos, levels) is loaded at runtime
  through the `AssetProvider` interface; a `PlaceholderProvider` is the
  default and missing assets fall back to placeholders with a warning.

## Repository layout

| Path | Contents |
| --- | --- |
| `project.godot` | Project settings, autoloads, input map |
| `config/tuning.json` | All numeric gameplay values (single source of truth) |
| `content/campaign.json` | Campaign manifest: 20 main scenes + 4 bonus scenes |
| `content/levels/sample_cannery.json` | Sample level (also the schema example) |
| `scripts/` | GDScript systems (player, hunters, world, senses, alert, execution, UI, persistence) |
| `scenes/` | Scene files (main `scenes/app.tscn`) |
| `tests/` | Headless unit tests (`tests/run_tests.gd`) |
| `tools/` | `convert_videos.sh` / `convert_videos.bat` video conversion helpers |
| `.github/workflows/build.yml` | CI: Linux, Windows, Android exports |
| `manhunt-reimplementation-prompt.md` | The behavioral spec |

## Setup: the user `Manhunt` folder

The game reads user-supplied files from a platform-specific folder. Resolve it
through the `GamePaths` autoload — never hardcode paths.

| Platform | Folder |
| --- | --- |
| Android | `/storage/emulated/0/Manhunt` |
| Linux | `~/Manhunt` |
| Windows | `C:\Manhunt` |

On Android 11+ "All files access" (MANAGE_EXTERNAL_STORAGE) is required to read
that folder; the game shows a storage gate on first launch with a button that
opens the app's settings page. You can continue with built-in placeholders if
you prefer.

Create `manifest.json` in that folder to map logical asset IDs to files:

```json
{
  "version": 1,
  "assets": {
    "characters/cash": "chars/cash.glb",
    "levels/campaign": "levels/campaign.json",
    "video/intro": "video/intro.ogv"
  }
}
```

Paths are relative to the Manhunt folder. See `scripts/assets/filesystem_provider.gd`
for the loader and the supported kinds (texture, model, audio, level, video).
If the folder or manifest is missing, the game falls back to
`PlaceholderProvider`, logs a warning, and shows an on-screen notice naming the
expected folder.

### Video (.bik -> .ogv)

Godot has no native Bink support. Convert every `.bik` next to it into an Ogg
Theora `.ogv` (video) / Vorbis (`.ogv`) audio file:

```
ffmpeg -i in.bik -c:v libtheora -q:v 7 -c:a libvorbis out.ogv
```

Helper scripts (usage: `tools/convert_videos.sh [root]`, default `~/Manhunt`):

```bash
tools/convert_videos.sh            # bash on Linux/macOS
tools/convert_videos.bat          # cmd on Windows
```

Videos are played through `VideoStreamPlayer` (`video/intro`, and any
`*.bik` logical IDs in the manifest). If the `.ogv` is missing, the video is
skipped silently (a warning is logged) and the game continues.

## Running

- Editor: open the project folder in Godot 4.4.1, or run:
  `godot --headless --path .`
- Headless unit tests (no display needed):
  `godot --headless --path . --script res://tests/run_tests.gd`
- Smoke run (exercises boot, menus and scene flow headlessly):
  `godot --headless --path . -- --smoke-test`
- Test output ends with a summary: total checks, failures, elapsed ms. Exit code 1
  if any check fails.

## Controls (summary)

- Move: W/S forward/back, A/D strafe; Shift sprint, C crouch.
- Interact: F (interact), mouse right button / gamepad B (attack), execute is a
  hold (reticle tiers: white <3 s, yellow 3–5 s, red ≥5 s).
- Peek: Q; Wall tap: T; Throw: G; First-person look: V; Camera lock: L (see the
  `execute`, `crouch`, `peek`, `wall_tap`, `throw`, `first_person` entries in
  `project.godot` for the exact bindings).
- Look: mouse look (auto camera) or right stick / look area (touch).
- Skip (videos): Space or gamepad A. Pause: Escape. Debug overlay toggle is also
  bound in the input map.

See `project.godot` for the exact input map.

## Level data schema

Levels are JSON. Required keys: `schema_version`, `id`, `bounds`, `player_spawn`,
`enemies`, `objectives`, `exit_trigger`. Optional: `lighting`, `surfaces`,
`pickups`, `checkpoints`, `light_switches`, `videos`, `geometry`.

- `bounds.size`: [width, height, depth]
- `player_spawn`: `position` ([x,y,z]), `yaw`
- enemies: `id`, `name`, `type`, `spawn`, `yaw`, `alert`, `loop`, `patrol`
  (waypoints as `[x,y,z]` or objects with `position`/`wait`)
- pickups: `id`, `weapon`, `position`
- objectives: `id`, `type` (`kill_all`, `kill_target`, `reach`, `avoid_detection`,
  `avoid_alerts`), plus `targets`/`zone`; at most 3–4 per scene, `required`
  (default true)
- exit_trigger: `position`, `radius`, `zone`
- lighting: `shadow_polygons` (id, points, optional `switch_id`, `enabled`),
  `light_zones` (id, points, level)
- surfaces: array of `{type, rect}`

Full validator: `scripts/core/level_blueprint.gd` (`LevelBlueprint.validate`).
A sample level: `content/levels/sample_cannery.json`. Campaign manifest:
`content/campaign.json`. See `docs/level_schema.md` for details.

## Build & CI

Builds are produced by GitHub Actions (`.github/workflows/build.yml`) using
headless Godot 4.4.1: Linux, Windows, and Android exports. Export presets are in
`export_presets.cfg`. Trigger via push to `main` or manual
(`workflow_dispatch`). Artifacts are uploaded under `build/`.

### Local builds (Linux and Windows)

The export presets in `export_presets.cfg` cover Linux, Windows Desktop, and
Android. To build locally (Linux and Windows only):

1. Install Godot 4.4.1 (stable) for your platform.
2. Open the project folder in the Godot editor.
3. Choose **Project → Export…**, select the **Linux** or **Windows Desktop**
   preset, and click **Export**.
4. The binaries are written to the paths in the preset:
   - Linux: `build/linux/manhunt.x86_64`
   - Windows: `build/windows/manhunt.exe`
   - Android: `build/android/manhunt.apk`

The Android build needs the Android SDK/NDK; the GitHub Actions workflow builds
all three targets without local SDK setup.

## Status report

See `DECISIONS.md` for assumptions and defaults; `manhunt-reimplementation-prompt.md`
for the milestone plan.
