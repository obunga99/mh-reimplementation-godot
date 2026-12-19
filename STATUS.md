# Project status

## Done

- Full clean-room Godot 4.4.1 project skeleton: autoloads (GamePaths, Tuning,
  SaveManager, AssetProvider, AudioDirector, GameSession), player/camera,
  shadow system, sight/hearing rules, alert state machine, patrol, execution
  tiers, weapons, radar, HUD, debug overlay, touch controls, menus, video
  playback, persistence, sample level + campaign JSON.
- Unit tests: 281 checks, 0 failed
  (`godot --headless --path . --script res://tests/run_tests.gd`).
- Headless smoke test implemented and passing
  (`godot --headless --path . -- --smoke-test`): main menu -> scene select ->
  scene 0 world creation -> hud visibility -> world teardown.
- Fixed compile errors found by a full project import:
  - `scripts/app.gd`: `_show_main_menu()` renamed calls to the real method
    `show_main_menu()`; smoke mode referenced a missing `SmokeTest` class
    (implemented in `scripts/smoke_test.gd`).
  - `scripts/world/game_world.gd`: explicit `float` type for `dist` in
    `propagate_shout()` (Variant RHS defeated type inference).
- Missing deliverables written: `README.md`, `DECISIONS.md`,
  `docs/level_schema.md`, `tools/convert_videos.sh`, `tools/convert_videos.bat`.
- Godot 4.4.1 headless binary installed at `~/godot/godot` (outside the repo).

## Verified (this session)

- Full test suite re-run: 281 checks, 0 failed.
- Headless smoke test re-run: pass (menu -> scene select -> world -> hud ->
  teardown).
- `tools/convert_videos.sh` now recurses into subfolders (find) and is
  ffmpeg-noninteractive (`-y`, `-nostdin`, stdin redirect); verified against
  an empty tree ("No .bik files found", exit 0) and a nested `.bik`.
- Touch-control editor persistence is wired end-to-end in code:
  `scripts/ui/touch_editor.gd` reads `SaveManager.touch_layout`, writes via
  `SaveManager.set_touch_control(...)` + `save()` on release, resets via
  `reset_touch_layout(true)`; opened/closed from `scripts/app.gd`. Covered by
  `tests/test_persistence.gd`. Only on-device verification remains.

## Next

- Export presets / CI: trigger `.github/workflows/build.yml` and confirm the
  Linux/Windows/Android artifacts. (Local export needs the ~1 GB Godot export
  templates; CI builds all three targets without local setup.)

## Risks

- `game_world.gd` and a few other scripts previously failed to compile; the
  import check now passes, but new type-inference pitfalls (`:=`
  with Variant RHS) can still break dependent scripts — verify with
  `godot --headless --path . --import`.
- User data still requires the Manhunt folder / manifest for real assets;
  without it the game runs on placeholders.

## Published

- Remote: https://github.com/obunga99/mh-reimplementation-godot (branch `main`).
