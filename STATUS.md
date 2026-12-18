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

## Next

- Re-run the full test suite and smoke test after any further engine change.
- Wire the touch-control editor persistence end-to-end (already covered by
  tests) and verify on-device.
- Export presets / CI: trigger `.github/workflows/build.yml` and confirm the
  Linux/Windows/Android artifacts.

## Risks

- `game_world.gd` and a few other scripts previously failed to compile; the
  import check now passes, but new type-inference pitfalls (`:=`
  with Variant RHS) can still break dependent scripts — verify with
  `godot --headless --path . --import`.
- User data still requires the Manhunt folder / manifest for real assets;
  without it the game runs on placeholders.

## Published

- Remote: https://github.com/obunga99/mh-reimplementation-godot (branch `main`).
