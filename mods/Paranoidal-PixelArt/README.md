# Paranoidal Pixel Art — Factorio 2.1

No `control.lua`, events, remote calls or saved cache. Each consumer still owns its render objects, their scale, offsets, tint, quality rules and lifetime. Pixel Art supplies an alternate **world** sprite, not a GUI sprite or a new signal ID.

## Add a consumer

In `data-updates.lua`, before any early return:

```lua
local request = data.raw["mod-data"] and data.raw["mod-data"]["ppa-pixel-requests"]
if request then request.data.signals = true end
```

Use `items` for just items and qualities, `signals` for all SignalID types. Requests are additive. No dependency on Pixel Art is necessary: the request table exists from `data.lua`, and the sprite catalogue runs in `data-final-fixes.lua` after the pack's icon overrides. If introducing a later icon writer, order Pixel Art after that writer, not the reverse.

At control stage, require the selector at file scope, not from an event:

```lua
local resolve = script.active_mods["Paranoidal-PixelArt"] and require("__Paranoidal-PixelArt__/sprite")
-- At creation or when the signal changes:
local sprite = resolve and resolve(signal.type, signal.name) or original_sprite_path
```

Pass a named signal, not an arbitrary provider path. `nil` type means item; `virtual` maps to `virtual-signal`. Unsupported, hidden or iconless definitions keep their native path. Existing validation for external inputs must stay in the consumer. Reconcile cached renderings on configuration changes, including removal of Pixel Art. Do not query or recreate renderings on tick.

Definitions with the same ordered layers share one sprite. Oversized faces are fitted once to a 32 px world slot, scaling all layers and offsets together. Do not fit to every shifted canvas: the lamp badge and warhead labels contain large transparent margins. Offsets are converted from icon pixels to tiles. Use explicit sampler flags: `icon`, `gui-icon` and `trilinear-filtering` would switch linear magnification back on. Mipmaps for the world path are generated from each top-left base square.

The catalogue keys include the ordered fitted geometry and tint channels, including which channels were supplied. Look up the key before allocating the sprite. Keep aliases in the path maps, never in the consumer's save. The registration index is build-only.

## Existing consumers

- **Factorissimo** keeps its slot layout, shadows and quality badges. Configuration changes rebuild the live display even if its signal signature did not change. A copy ghost can outlive the sprite prototype: reconcile the tagged, same-force copy using the ghost's own `unit_number`, not `ghost_unit_number` (the destroyed building, often absent). Do not clear the mod's other renderings. Dispatcher GUI icons stay native.
- **Deep Storage** requests items and qualities. With Pixel Art present its five item containers hide native Alt contents: the physical buffer is not the full stock and the native icon would overlap the script's counter. The scripted indicators still follow `pds-world-indicators`. Fluid tanks are not changed. Removing Pixel Art restores the original native overlay behaviour.
- **Holographic Signs** uses the selector for projected signal images. The hologram base, captions, chart tags, rich text and provider paths keep their original semantics.

## Native inventory icons

Warehousing uses the engine's own Alt rendering, not this catalogue. `zzzparanoidal` owns the shared BobIcons strips, including the 172 with a 128 px nearest-neighbour level followed by 64/32/16/8. Those icons remain available without Pixel Art. There is no separate Alt copy, generator or `dark_background_icon` override in this mod.

For pixel comparisons use an actual graphics frame, not a headless sprite-path check. At integer magnification an opaque texel should form a constant-colour block. At minification compare against the filtered reference, not a single point sample. Native Alt is intentionally a compromise: a 256 px top level can sharpen close-ups further but has four times the texels of the 128 px level. Changing the native item affects all of its native Alt views.
