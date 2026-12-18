# DECISIONS

This file records the assumptions and defaults chosen where the spec was silent
or ambiguous. All numeric values live in `config/tuning.json` unless noted.

## Asset / data access

1. **User data location** is resolved exclusively through the `GamePaths`
   autoload (`scripts/game_paths.gd`): `/storage/emulated/0/Manhunt` on
   Android, `~/Manhunt` on Linux, `C:\Manhunt` on Windows.
2. **Asset loading** goes through the `AssetProvider` interface. `FileSystemProvider`
   reads a `manifest.json` in the Manhunt folder (logical ID -> relative file,
   or an object with `file`/`type`). `PlaceholderProvider` is the default.
   Missing folder/manifest/asset => placeholder + warning (never a crash).
3. **Android 11+ storage**: the app requests permissions at startup; if access
   is missing, a storage gate screen explains how to enable "All files access"
   (MANAGE_EXTERNAL_STORAGE) and offers to continue with placeholders.
4. **Bik -> Ogg Theora**: no native Bink support; every `.bik` in the user
   folder is converted once (see README) to `.ogv`. Missing `.ogv` is skipped
   silently (warning logged) and the game continues.

## Level schema

5. **Schema version 1**; required keys: `schema_version`, `id`, `bounds`,
   `player_spawn`, `enemies`, `objectives`, `exit_trigger`. Validation is in
   `scripts/core/level_blueprint.gd` (`LevelBlueprint.validate`). Sample:
   `content/levels/sample_cannery.json`; campaign: `content/campaign.json`.
6. **Patrol waypoints** may be either `[x, y, z]` or objects `{position, wait}`.
7. **Objectives**: types `kill_all`, `kill_target`, `reach`, `avoid_detection`,
   `avoid_alerts`; `required` defaults to true; the sample uses 3–4 objectives.

## Alert state machine

8. Internal states: Unaware, Suspicious, Investigating, Hunting, Searching;
   displayed mapping: Unaware/Suspicious -> yellow, Investigating/Searching
   -> orange, Hunting -> red.
9. Transition table (in `scripts/core/alert_ledger.gd`):
   - Unaware -> Investigating on a sound; -> Hunting on sight of the player.
   - Unaware -> Suspicious on a faint noise (< faint threshold).
   - Investigating/Searching -> Investigating on further sounds/bodies/shouts.
   - Hunting -> Searching after the player is out of sight for
     `alert.hunt_lost_sight_time` (3.0 s).
   - Investigating -> Searching after `alert.investigate_time` (6.0 s);
     Suspicious -> Unaware after `alert.suspicious_time` (2.4 s);
     Searching -> Unaware after `alert.search_time` (12.0 s).
10. A hunter that sees the player enter shadow stays alerted (tracks the
    last-known position) until it loses the player.
11. Faint noise (below `hearing.faint_threshold`) is treated as suspicious, not
    investigating, unless already investigating.

## Execution tiers

12. Tier thresholds are `execution.tier_thresholds = [3.0, 5.0]`; the tier is
    chosen by hold time at the moment of confirm/release: `< 3.0` Hasty
    (white), `>= 3.0 and < 5.0` Violent (yellow), `>= 5.0` Gruesome (red).
    Boundaries are inclusive at 3 s and 5 s (test with a fake clock).
13. Execution is cancelled if the player moves away (beyond
    `execution.move_cancel_distance`) or the target becomes aware.

## Shadow / vision

14. Vision requires a clear line of sight, a ~90° cone, and an effective range
    that scales with local light (dim shortens range). A fully shadowed
    player is invisible to all enemies regardless of distance.
15. Hearing loudness falls off with distance, is blocked/attenuated by walls
    (max 2 wall crossings, factor `hearing.wall_attenuation`), and each sound
    has position + radius. Surface multipliers for footsteps are in
    `player.surface_multiplier` (gravel > concrete > carpet).

## Other defaults

16. Player starts each scene unarmed; weapons are world pickups defined in the
    level data (one carried at a time; picking up a new one drops the old).
17. Lose state: player health reaches 0 -> restart from scene start or the
    last checkpoint (checkpoint radius `player.checkpoint_radius`).
18. Health feedback: no health bar; low-health vignette/desaturation from
    `fx.low_health_threshold`.
19. The intro video is `video/intro`; it is skipped (not marked seen) when the
    `.ogv` is missing so it plays once converted.
20. Missing campaign entry or broken level data: the game falls back to a
    deterministic generated level (seeded) and logs a warning.
21. Tests: `godot --headless --path . --script res://tests/run_tests.gd`.
