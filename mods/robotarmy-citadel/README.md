# Robot Army: Replicator Citadel

A hostile city of replicator droids for Factorio 2.1, built on the droids of Robot Army Reforged.
At 50 % biter evolution it appears far from the player base, grows by one walled module chunk
every 10 minutes and sends every finished squad against the players.

## Life of the citadel

| Stage | What happens |
|---|---|
| Waiting | Evolution of the `enemy` force on Nauvis is read once a minute. At 45 % the players get a warning. A save already past the threshold gets the citadel 10 minutes after the mod is added. |
| Place | Spawn point + base radius (10 chunks) + distance (50 chunks), random direction; the chunk may have at most 25 % water (paved over) and no player building in the 3x3 chunks around. Up to 8 tries per distance, then 5 chunks farther. |
| Growth | Every growth interval: a ruined module or missing hub is repaired when due; a failed repair backs off so growth can continue. Otherwise a new module is added next to the city (compact shapes preferred, toward the base with relay masts). Chunks with water, player buildings or no generation are skipped for 30 minutes. |
| Shields | From 25 modules (with Defence Tower Reforged): a defence tower in every module. With `kts-research` off, towers retain base shields and range but no amplifier/regenerator is offered. Otherwise upgrades are limited by the corresponding research. |
| Acceleration | From 100 modules: foundries +10 % speed per hour, no limit. |
| Hive lost | No growth for 60 minutes (foundries keep working). Then the foundry module farthest from the base becomes the new hive; the old hive is rebuilt later as a foundry. |
| Defeat | With the hive down, a standing foundry or pending foundry build can still save the city. When no foundry stands and none can finish building, construction is cancelled and the remaining city is cleaned up once. |

## Modules

Every module is one chunk: floor plating, a road cross (tiles 15-16) that continues into the
neighbours, a plaza (12..19) with the hub pylon (supplies the chunk, wired to the neighbour hubs),
four lamps and the place of the shield tower, four quarters for buildings, corner towers. Walls only
on outer edges, gates where the roads leave, inner corners closed. Key buildings decide whether a
module stands: when all of them are destroyed the module is ruined (no bonus, rebuilt first).

| Category | Types (key building) | Effect |
|---|---|---|
| Core | hive | growth; makes riflebots and scouts; muster point |
| Production | light, assault, fire support, sniper, energy weapons, aircraft, terminator foundries | droids of their kinds |
| Power | power plant (2 reactors, 20 MW each) | towers, radars, shields run on the city network |
| Defence | bastion, turret nest, mortar battery (range 40), minefield | towers, mines |
| Support | repair dock, supply depot, wreck recycler | healing, +8 % production each, free droids from losses (parts are spent only on successful placement) |
| Recon | radar, jammer, relay mast | knowledge of the base, unchart the city, growth toward the base |
| Upgrade | armour works, weapons laboratory, targeting array, computing centre | armour mark I-III with adaptive focus (never lowers innate resistances; includes Bob's pierce/plasma when present), +10 % damage, +8 % rate of fire, intelligence |
| Shield | shield amplifier, shield regenerator | shield research levels (from 25 modules) |

## Squads and intelligence

Droids join the squad gathering on the hive plaza; a full squad (8 + 1 per foundry module, at most
40 by default) marches on the base in route segments; at most 6 squads attack at once, at most
400 droids live by default. The muster target cannot exceed the configured droid limit. Intelligence levels (one per computing centre, up to 6): 0 nearest target, launch at 60 % of the target size rounded up,
no retreat for casualties alone; 1 full squads and retreat after heavy losses; 2 undefended buildings first; 3 avoids
the chunks where droids died; 4 marches without distraction; 5 pincers (two squads, two targets);
6 strikes poles and generators, damaged squads go to the repair docks. Marches skip blocked
terrain waypoints. If a march ends short or the group breaks up, survivors try one unsegmented
route before retreating. Nearby stragglers can rejoin once; otherwise they get an order to return.
A retreat keeps the return order's surviving roster even if its group splits; it never takes a droid back from another squad. Only working, powered
radars scan; squads remember the chunks of actual buildings and do not select empty known chunks.
A squad's limited sighting can add to a radar survey, not erase unseen defences or renew the survey's age. A later whole-chunk scan can lower the counts or forget an empty chunk.

At launch, squads check for player buildings within 128 tiles of the muster group before using
radar targets. When both a live squad's normal march and its bypass end short, its target chunk
is less preferred for one minute (at most 16 such chunks). A sole verified target is still used;
casualties or group loss alone do not penalise a route. At the cap, the whole local garrison is
checked before retiring idle, ungrouped droids outside 400 tiles to free just the missing slots.
Above a lowered cap those droids are recalled on foot instead. If the hive is lost before a
replacement muster plaza exists, the garrison defends first and receives its return order later.
Droids transferred to another force or surface leave the registry on its next visit and are not destroyed with the city.

## Performance

- No unit spawner prototypes and no on_tick: the citadel creates its droids by script.
- The expansion frontier stores only the neighbouring unoccupied chunks and their neighbour counts. Candidate scoring keeps eight sites for terrain queries. Ruins keep their footprint. The ordered frontier is populated lazily from the existing construction order.
- Production and salvage require a live foundry key in its own module. A captured or displaced hub is not wired into the city. Failed copper links can be retried on a later module visit. The power estimate is installed capacity, not a reading of the connected grid.
- One heartbeat every 60 ticks: up to 30 foundries and up to 30 bonus salvage attempts (a failed attempt stops the bonus batch). Each attacking squad is checked every 2 seconds. Registered radar modules are checked for power each heartbeat, with up to 4 chunk looks.
- Every 5 seconds the registry sweep checks up to 25 droid entries, one repair dock and up to 4 modules are checked. At the population cap the additional local recruitment search can inspect the whole 400-tile circle before retiring a droid.
- The build queue (`on_nth_tick(4)`) is registered only while something is built: 3 buildings per
  step, tiles and clearing in strips of 8 rows.
- Normal marches use one command per squad. Detached droids and over-cap recalls can receive individual orders; a bypass does not reuse the failed path cache.
- Jammers still unchart the whole city in one pulse per minute, not a strip per tick. `status().last_jam` records the last pulse's tick, player forces, chunks checked (summed across forces) and chunks cleared.
- Towers, power, lamps, shields and loot are engine work (electric network, turret prototypes,
  loot tables); buildings are simple entities with animations.
- Events: `on_entity_died` filtered by the names of the citadel's droids and buildings; force and
  player changes; setting changes.

## Settings (map)

Enabled, warning and appearance evolution, base radius, distance, growth interval, pause after the
hive falls, acceleration threshold and percent per hour, shield threshold, droid limit, attacking
squads, squad size and maximum, cleared radius, messages. Turning the citadel off pauses
construction and repair at the current queue position. An existing defeat cleanup still runs.

## Interfaces

Remote interface `robotarmy-citadel`: `status()`, `modules()`, `squads()`, `spawn(x, y)`,
`grow(n, module_type)`, `defeat()`, `configure(overrides)`. Explicit `spawn(x, y)` and `grow`
can queue construction while disabled, but it does not advance until enabled. `spawn()` without
coordinates uses the normal site search, which also waits for enablement. `grow` can force chunk
generation and is meant for tests and admins. It returns 0 for `core` or a shield upgrade without its research.
The citadel removes only chart tags it actually created and retained; an unidentifiable old skull is left alone. Its tracked marker follows a successfully relocated hive.

`status().queued_jobs` counts retained construction or cleanup jobs, including the current one. If the campaign surface disappears, `surface_missing` is true and `/signal` reports the stop. The queue stays suspended; a different world that reuses the same surface index does not inherit it. `modules().wire_retry` on a module record is the earliest tick for retrying a failed hub link.

`squads()` keeps `size0` (launched), `size` (currently grouped) and `position` (group estimate).
It also returns `detached` (known living ungrouped launch members, including those ordered home),
`roster_complete` (false for legacy raids), `group_state`, `order_reason` and `progress_tick`.
The latter is the last poll observing one tracked member move at least two tiles; it is absent
until movement is observed. A change of witness does not count as progress. Missing historical
order reasons are not reconstructed. Reading diagnostics does not issue an order.

`configure` atomically updates the supplied keys of the cached settings (e.g. `base_radius`,
`unit_limit`, `squad_base`). `growth_ticks` and `stun_ticks` use integer ticks (at least 60, up to
the corresponding map setting's maximum in ticks); `cull_min` and `cull_jitter` use respectively
60–216,000 and 1–216,000 ticks. `accel_per_hour` is a fraction (0–10) rather than a percentage.
`configure(nil)` clears the saved overrides. Invalid legacy overrides remain in storage but fall
back to map defaults until explicitly replaced or reset.

Command `/signal` (a neutral name: it is listed in `/help` from the start) prints the phase before the citadel appears and the full state after. Robot Army Reforged gets the kills of its droids
through its remote function `credit_kill`.

## Tests (pure Lua, target dialect 5.2; run from a development copy, not engine evidence)

Tests are maintained outside the distributed mod at `D:/PARANOIDAL/test-runs/mod-tests/robotarmy-citadel/tests/`. The paths below apply to a private development copy assembled with `D:/PARANOIDAL/tools/mod-development/prepare.py`.

`tests/fake_api.lua` is a small fake of the control API used by the control tests (entities in a
spatial index, forces, unit groups that never move; a script placement is blocked by items on the
ground and units in the footprint, as in the engine; event name filters must be single names).

- `tests/layout_test.lua`: plans inside the walls without overlaps, roads and plaza free, key
  buildings in every plan, walls of a lone module and an inner corner, chunk keys, the module choice
  over 120 modules (caps, every category).
- `tests/data_mock_test.lua <raw.lua>`: data.lua, data-updates.lua and data-final-fixes.lua against
  base prototypes taken from a data-raw dump: every new prototype has its fields, sprite files and
  matching animation frames, 195 replicator droids with loot.
- `tests/control_mock_test.lua`: a fake game API runs the whole life: truce and war, warning,
  appearance 60 chunks out, one hour of growth and production, nest clearing, forced growth to the
  shield stage, the hive lost (pause, no growth, new hive), defeat and the blowing up of the city.
