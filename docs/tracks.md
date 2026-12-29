# Tracks and race content

`src/shared/LevelData.luau` is the shared source of truth for the selectable
courses, item pool, and kart roster. Track positions use X/Z studs on a flat
driving plane. A renderer can join `Waypoints` in order, smooth the resulting
closed centerline, and place the road edges at half of `Width` on each side.

## Track data

Each entry in `Tracks` contains:

| Field | Meaning |
| --- | --- |
| `Id` | Stable lowercase key for saves and selection. |
| `Name`, `Cup`, `Theme` | Display name, cup grouping, and environment theme key. |
| `Width`, `Laps` | Road width in studs and laps required to finish. |
| `Start` | Start-grid anchor (`X`, `Z`) and starting `Heading` in radians. |
| `Waypoints` | Ordered `{ X, Z }` centerline samples. The final sample closes the loop near the first. |
| `Checkpoints` | Ordered gates, each with endpoints `A` and `B`. Cross every gate in order to validate a lap. |
| `ItemBoxes` | World positions where collectible item boxes can be placed. |

Current courses:

| Course | Cup | Course character |
| --- | --- | --- |
| Mario Circuit | Mushroom Cup | A compact garden circuit with linked bends and a broad final turn. |
| Moo Moo Meadows | Mushroom Cup | A flowing farm loop with a tighter infield bend. |
| Toad Harbor | Flower Cup | A coastal route with a harbor-side switchback and an inland return. |
| Rainbow Road | Special Cup | A narrow, exposed space circuit with several direction changes. |

The first checkpoint gate is the start/finish line. Subsequent gates follow the
course direction; the lap completes when the racer crosses all listed gates
and returns through gate zero. Item box positions are center points for box
placements and are intentionally distributed around the loop.

All four courses use a shared three-lap format. Their centerlines are authored
separately so the linked bends, infield sections, and item box placements give
each route a distinct rhythm.

## Items

`Items` entries provide a stable `Id`, display `Name`, broad `Kind`, relative
draw `Weight`, and inclusive `MinPlace`/`MaxPlace` eligibility. Place 1 is the
leader. The pool includes familiar track hazards, shells, boosts, defensive
items, and catch-up items. Overlapping ranges let a race simulation weight
stronger catch-up items toward racers further back. Effects and collision
behavior belong in the simulation layer; this file defines shared content and
draw metadata only.

## Karts

`Karts` entries provide stable IDs, display names, and relative arcade stats:
`Speed`, `Acceleration`, `Handling`, `Drift`, and `Weight`. Values use a
roughly 1–10 scale; they are tuning inputs rather than real-world measurements.
The standard kart is the balanced baseline. Lightweight frames favor
acceleration and cornering, while heavier racing frames favor top speed and
weight at the cost of tighter handling.
