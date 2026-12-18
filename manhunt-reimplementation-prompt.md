# Project: Clean-Room Stealth Game Engine (Manhunt-style, 2003)

## 0. Role and Goal
You are a senior game engineer. Build a playable, original-code implementation of a third-person stealth game from the behavioral spec in Section 4. Deliver a working vertical slice first, then expand.

## 1. Clean-Room Rules
- Implement ONLY from this spec. Do not use, recall, or reproduce original source code, file names, internal identifiers, or data formats.
- Use your own names for all systems, classes, and files.
- Ship NO copyrighted assets. All content loads at runtime through the Asset Manifest (Section 6) from the user's own files. For development, generate placeholder assets (primitive meshes, sine/noise audio, flat-color UI).
- If the spec is silent or ambiguous, pick a sensible default, expose it in `config/tuning.json`, and list it in `DECISIONS.md`. Do not stop to ask unless the choice is irreversible.

## 2. Tech Stack
- Engine / language: Godot 4.4.1 (GDScript; C# not used). Use the Compatibility (OpenGL ES 3) renderer so it runs on mid-range Android GPUs (e.g. Mali-G57).
- Targets: Linux (x86_64), Windows (x86_64), Android (arm64-v8a). Android package name: `com.manhunt.game`.
- Build: everything is built and exported by GitHub Actions using headless Godot (`godot --headless --export-release/--export-debug`). Do not require a local editor or manual export steps. Use the provided `.github/workflows/build.yml` and `export_presets.cfg` as the starting point and keep them working as the project grows.
- Game files location (user-supplied, never bundled in the repo or builds):
  - Android: `/storage/emulated/0/Manhunt`
  - Linux: `~/Manhunt`
  - Windows: `C:\Manhunt`
  - Resolve these through the provided `GamePaths` autoload (`game_paths.gd`); never hardcode them elsewhere.
- Android storage: Android 11+ needs "All files access" (MANAGE_EXTERNAL_STORAGE) to read that folder. Request it on first launch, and if it isn't granted show a clear screen telling the user how to enable it, with a button that opens the app's settings page.
- Input: gamepad, keyboard+mouse, and touch. Touch controls must be fully rearrangeable and resizable in an in-game editor, saved to disk.
- Camera: fixed auto-camera with an option to lock it. Mouse/touch look must be smooth and configurable (sensitivity, invert).
- Constraints: 60 FPS on mid-range mobile hardware, no per-frame allocations in AI/audio hot paths, deterministic fixed-timestep simulation (60 Hz) separate from rendering.

## 3. Deliverables
1. Source code and README. Builds come from the GitHub Actions workflow (Linux, Windows, Android APK); the README explains how to trigger it, download the artifacts, and set up the Manhunt folder on each platform.
2. `DECISIONS.md`: every assumption and default you chose.
3. `config/tuning.json`: all numeric gameplay values (ranges, timers, speeds, noise radii, damage).
4. Level data schema (JSON) plus one sample level.
5. Unit tests for visibility, hearing, alert state machine, execution timing, and scoring.
6. Debug overlay (toggle): vision cones, hearing radii, shadow zones, alert states, patrol paths.

## 4. Behavioral Spec

### 4.1 Core Loop
- Third-person stealth game. 20 main scenes + 4 bonus scenes.
- Each scene has 3–4 objectives (kill targets, reach exit, avoid detection).
- End of scene: 1–5 star rating from speed, execution brutality, and stealth bonus. Use a weighted score (default 40% speed, 30% brutality, 30% stealth) with thresholds in tuning.json.
- Lose state: player health reaches 0 → restart from scene start or last checkpoint (configurable).

### 4.2 Player ("Cash")
- Movement: crouch (slow, silent), walk (medium), sprint (fast, loud).
- Drag dead bodies (slower movement, leaves no trail unless defined later).
- Peek around 90° corners (back-to-wall or face-to-wall) with a camera shift.
- Starts each scene unarmed. Small health pool; enemy melee chips it down.
- Health feedback: no health bar. Use subtle screen desaturation/vignette, heartbeat/breathing audio.

### 4.3 Shadow / Safe Zone System
- Each scene has a lighting map: lit vs. shadow regions (polygons or tile mask).
- Fully in shadow ⇒ player is INVISIBLE to all enemies at any distance.
- Exception: an enemy that sees the player ENTER shadow stays alerted (tracks last-known position and searches there for a set time) until it loses the player.
- Partially in shadow ⇒ treated as lit.
- HUD shows a hidden/exposed icon.

### 4.4 Execution System
- Trigger: player is behind an unaware enemy, within range, holding a weapon.
- Hold-to-commit with a reticle that changes tier over time:
  - White 0–3 s: Hasty (low gore)
  - Yellow 3–5 s: Violent (moderate gore)
  - Red 5 s+: Gruesome (high gore, longest animation)
- Releasing/confirming picks the current tier. Moving away or the enemy becoming aware cancels it.
- During execution the player is locked in and vulnerable; other enemies can still see/hear and attack.
- Execution plays a short cutscene from a fixed low-fidelity "camcorder" angle. Each weapon has 3 animations (one per tier).
- Make gore intensity a settings option (full / reduced / off), where "off" uses a fade-to-black cut.

### 4.5 Weapons
| Color | Noise | Durability | Role |
|-------|-------|-----------|------|
| Green | Silent | One-use | Stealth kills |
| Blue | Moderate | Multi-use | Versatile |
| Red | Loud | Multi-use | Combat/damage |
| Yellow | Varies | One-use | Lures/distraction |

- One weapon carried at a time. Picking up a new one drops the old one.
- Weapons are world pickups defined in level data.
- Define `noise_radius`, `damage`, `uses` per weapon in tuning.json.

### 4.6 Enemy AI (Hunters)
- Vision: ~30 m range, ~90° cone. Effective range scales with local light level (dim = shorter). Requires a clear line of sight. Cannot see into shadow (hard rule).
- Hearing: footsteps (surface-scaled), sprinting, weapon swings, wall taps, thrown objects. Each sound has a position and radius; loudness falls off with distance and is blocked or attenuated by walls.
- Alert states, 5 internal / 3 displayed:
  - Internal: Unaware → Suspicious → Investigating → Hunting → Searching
  - Displayed: Yellow (Unaware/Suspicious), Orange (Investigating/Searching), Red (Hunting)
- Transitions (implement as a state machine with a transition table):
  - Unaware → Investigating on sound; → Hunting on sight of the player.
  - Hunting → Searching when line of sight is lost for N seconds or the player enters shadow unseen.
  - Searching → Unaware after a timeout.
- Patrol: follow set routes with waypoints, pauses, idle whistling/talking.
- Shout propagation: a hunter that spots the player shouts; hunters within the shout radius go Orange and investigate the shouter's position.
- Combat: melee approach and attack; chase persists until the player is out of sight for the set duration or hidden in shadow.
- Difficulty scales by scene index: faster reaction, tighter patrols, and from mid-game on, hunters check shadows and flip light switches (if applicable).
- Bodies: hunters that see a dead body go Orange and search the area.

### 4.7 Radar (lower-left HUD)
- Shows enemies as directional arrows relative to the player's facing.
- Arrow color = alert color (yellow / orange / red).
- Only shows enemies that are moving or making noise. Stationary silent enemies do not appear.

### 4.8 Sound Design (gameplay-critical)
- Surface-dependent footstep loudness: gravel > concrete > carpet.
- Sprint is significantly louder than walk; crouch is near-silent.
- Wall tap: directional noise source that attracts nearby hunters.
- Thrown objects (bottles, bricks): distraction lures that make noise on impact.
- All audio is 3D positional, with occlusion.

### 4.9 Camera and Look
- Fixed-angle third-person auto-camera with collision handling.
- First-person aim/look mode.
- TV-camera post-processing: grain, scanlines, occasional static (each toggleable and intensity-adjustable).
- Executions cut to a low-quality fixed camera angle.

### 4.9b Video Playback (intro, scene cutscenes)
- Godot has no native Bink (`.bik`) support. Play Ogg Theora (`.ogv`) through Godot's built-in `VideoStreamPlayer`; do not add native extensions or third-party decoders.
- Videos come from the user's Manhunt folder via `AssetProvider` (logical IDs such as `video/intro`). Never bundle video files.
- Provide a documented one-time conversion step in the README and a helper script (`tools/convert_videos.sh` and `.bat`) that turns every `.bik` in the Manhunt folder into `.ogv` next to it:
  `ffmpeg -i in.bik -c:v libtheora -q:v 7 -c:a libvorbis out.ogv`
- Behavior: fullscreen playback, tap/click/key to skip (configurable), audio routed through the game's audio bus, and the game continues automatically when the video ends.
- If the `.ogv` is missing (not yet converted), skip the video silently, log a warning, and continue. Never block progress or crash.
- Test with a placeholder generated video to confirm play, skip, finish, and missing-file paths.

### 4.10 Level Structure
Tile/zone-based layout. Define a JSON schema with:
- `player_spawn`
- `enemies[]`: spawn, type, patrol route (waypoints + wait times), starting alert
- `pickups[]`: weapon type, position
- `lighting`: shadow zone polygons or tile mask
- `surfaces`: surface type per tile
- `objectives[]`: id, text, completion condition (e.g. `kill_all(targets)`, `reach(zone)`)
- `exit_trigger`
- `checkpoints[]`

### 4.11 UI / HUD
- Radar (lower-left), hidden indicator (shadow icon), objective text (top).
- No minimap, no health bar.
- Menus: scene select, settings (controls, audio, gore, camera effects), touch-control editor.

## 5. Milestones (build and verify in order)
1. **Skeleton:** window, fixed-timestep loop, placeholder level loader, player movement states, camera.
2. **Stealth core:** shadow system, vision + hearing, alert state machine, patrol, HUD radar + hidden icon, debug overlay.
3. **Combat:** weapons, pickups, execution flow with tiers and cutscene hooks, health and lose state.
4. **Game flow:** objectives, exit, scoring/stars, scene progression, save data.
5. **Polish:** audio mixing, camera effects, input remapping/touch editor, settings, performance pass.

After each milestone: run tests, summarize what works, list known gaps, and continue.

## 6. Asset Manifest (interface only)
Define a loader interface, `AssetProvider`, that returns handles by logical ID. The game never hardcodes file paths. Provide a `PlaceholderProvider` (default) and a `FileSystemProvider` that reads a user-supplied manifest JSON mapping logical IDs to files.

`FileSystemProvider` looks for `manifest.json` in the platform's Manhunt folder (see Section 2: `/storage/emulated/0/Manhunt` on Android, `~/Manhunt` on Linux, `C:\Manhunt` on Windows), resolved via `GamePaths`. Paths inside the manifest are relative to that folder. If the folder or manifest is missing, fall back to `PlaceholderProvider` and show an on-screen notice naming the expected folder.

- **characters:** player model + animations (walk, crouch, sprint, melee, drag, peek, execution × 3 tiers × weapon); enemy models + animations
- **weapons:** model + 3 execution animations each
- **environments:** per-scene geometry, lighting/shadow masks, props (crates, doors, walls)
- **audio:** footsteps per surface, wall tap, weapon swing, execution SFX, ambient per scene, hunter dialogue/whistles
- **levels:** scene layout JSON (Section 4.10)
- **ui:** radar arrow sprites, shadow icon, reticle colors, scanline/grain overlays

Missing assets must fall back to placeholders and log a warning, never crash.

## 7. Acceptance Criteria
- Player in shadow is never detected, even adjacent to an enemy, except under the "saw you enter" exception. Covered by a test.
- Sprinting wakes a hunter at a greater distance than walking; crouching does not.
- Execution tier is determined by hold time at the exact 3 s and 5 s boundaries (test with a fake clock).
- Hunters in Orange investigate the sound's position, not the player's.
- Radar omits stationary silent enemies.
- Sample level is completable start to finish with a star rating shown.
- Touch controls can be moved, resized, and persisted across launches.

## 8. Non-Goals
Multiplayer, mod tools, online features, any copyrighted content.

## 9. Output Format
Work in the repo, commit per milestone with clear messages, and end each milestone with a short status report (done / next / risks).
