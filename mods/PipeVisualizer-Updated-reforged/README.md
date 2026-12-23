# Pipe Visualizer Reforged

Paranoidal fork of [Pipe Visualizer 2.0](https://mods.factorio.com/mod/PipeVisualizer-Updated) by ashier (AtelierAmber), itself based on [Pipe Visualizer](https://mods.factorio.com/mod/PipeVisualizer) by raiguard. The runtime is rewritten for speed; see `changelog.txt`.

Press `Y` to draw the selected entity's fluid systems. Press `Shift + Y` to draw all visible fluid systems. Press `Alt + Y` to automatically visualize systems on mouse-over. Press `Control + Shift + Y` to toggle between color-by-fluid and color-by-system.

In mouse-over mode, **Y** pins a preview so that moving to empty ground no longer removes it. Use **Y** on a pinned system to unpin it, or on empty ground to clear all selections. The area overlay replaces the selected view and follows the player's chunk. **Shift+Y** can close it even when the pointer is over a belt or you are holding a blueprint.

Colours by fluid sample a segment when it is first drawn. Reopen the overlay to take new samples. The per-tick limit is shared across active viewers; one drawing step scans a chunk or processes one queued entity. Refresh and retirement work are separate. A disconnected viewer releases the drawings while retaining references to pinned fluid storages for reconnect.

## Mod developers

Remote interface `PipeVisualizer`:

- `blacklist(entity_names)` — never draw or cross these entities.
- `pipelist_add(entity_type, entity_name)` — draw the entity like a pipe (connection lines).
- `complexlist_add(entity_type, entity_name)` — draw the entity like a building (box and arrows).

The lists are kept in the save. New entries invalidate existing views together on the next tick; duplicate entries do not request another refresh. The complex list overrides pipe classification and the blacklist overrides both. Flow Control fittings and Fluid Level Indicator variants are treated as pipes by default.

## Credits

Shortcut icons were sourced from [Font Awesome Free](https://fontawesome.com/search?m=free) under the [CC-BY-4.0 license](https://creativecommons.org/licenses/by/4.0/). Licence: MIT (see `LICENSE`).
