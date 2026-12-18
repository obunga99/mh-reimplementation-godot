# Level data schema (JSON)

Levels are JSON objects validated by `scripts/core/level_blueprint.gd`
(`LevelBlueprint.validate`). `schema_version` is `1`. Required keys:
`schema_version`, `id`, `bounds`, `player_spawn`, `enemies`, `objectives`,
`exit_trigger`. Optional: `lighting`, `surfaces`, `pickups`, `checkpoints`,
`light_switches`, `videos`, `geometry`.

## Top level

| Key | Type | Notes |
| --- | --- | --- |
| `schema_version` | int | must be 1 |
| `id` | string | level id (used as fallback spawn id) |
| `bounds.size` | [x, y, z] | positive width/depth; y is the height extent |
| `player_spawn` | object | `position` [x,y,z], `yaw` (deg) |
| `enemies` | array | see below |
| `pickups` | array | `{id, weapon, position}` |
| `objectives` | array | non-empty; 3–4 per scene |
| `exit_trigger` | object | `position`, `radius`, `zone` |
| `checkpoints` | array | `{position}` |
| `lighting` | object | `shadow_polygons`, `light_zones` |
| `surfaces` | array | `{type, rect}` |

## Enemies

Each enemy needs `id` (unique), `spawn` [x,y,z], optional `yaw`, `alert`
(one of `unaware`, `suspicious`, `investigating`, `hunting`, `searching`),
`loop` (bool), `type` (defaults to `brute`), and `patrol`: a list of
waypoints, each either `[x, y, z]` or `{position: [x,y,z], wait: float}`.

## Objectives

Types: `kill_all` (`targets: [...]`), `kill_target` (`target: "..."`),
`reach` (`zone: "..."`), `avoid_detection`, `avoid_alerts`. Optional `id`,
`text`, `required` (default true).

## Lighting

`shadow_polygons`: `{id, points: [[x,y],...], enabled (default true), switch_id?}`.
`light_zones`: `{id, points, level}`.

## Sample

`content/levels/sample_cannery.json` is a complete example (player spawn,
lighting, surfaces, geometry, enemies with patrol routes, pickups, 3
objectives, exit trigger, checkpoints, light switches).
