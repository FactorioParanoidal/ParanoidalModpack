## Pollution: Impactful Smog / Spore Cloud — Paranoidal fork

Maintained in Paranoidal, based on somethingtohide's version 1.4.4 (MIT).
The mod ID and settings are retained for existing saves. Version 1.4.5 rebuilds
its derived caches through the existing configuration-change handler.

The fork caches see-through regions per surface, avoids unrelated player scans,
reuses chunk layouts and solar queues, and incrementally cleans expired render
references. Solar totals are rebased over the existing update batches rather
than through a full scan every cycle. At a cycle boundary only changed surfaces
need new lists of panel chunks. Each batch reconciles the actual surface multiplier;
NightBrightness refreshes the seasonal factor when it changes. Full synchronization
when enabling solar occlusion or changing configuration still repairs panel registrations.

Cloud discovery and updates use bounded cursors over the camera and keep the
original world texture and size. The ordinary character viewport accounts for physical
DPI; remote views keep the larger conservative bounds. Small pans prioritize exposed
strips without starving periodic sweeps. Empty regions skip update lookups without
stopping discovery. Each live cloud reuses a visual pollution sample for 30 ticks; interaction-area
opacity limits still apply at each service. Clean clouds fade out and are then
retired after a fresh sample. Runtime settings reuse the existing render objects
rather than restarting visual discovery from scratch. Stable opacity skips redundant
render reads; rotation and solar pollution sampling remain separate.
No FPS/UPS improvement is claimed without a representative benchmark.

**Dense smog at screen edges** is a per-player setting enabled by default.
It adds static, click-through gradients where the peripheral samples are dense,
leaving the centre clear. This is concealment, not a scene blur. It accounts for
world DPI separately from GUI scale. The mask is limited to the character view;
it does not activate on the map, in the remote controller or while holding an item
or using a window. It samples only a few points per edge at the regular round-robin camera
poll; sharp pollution boundaries and HUD clearance are not pixel-exact.

Do you feel like your factory is _too clean_? A gross, smoggy atmosphere might be what you need. This mod adds a visible pollution cloud, based on the actual pollution in the area. It can also reduce the effectiveness of solar panels based on how occluded they are by pollution. It's quite configurable, and very efficient, compared to similar but older mods.

### Features

* Visiblity of pollution cloud is based on the actual pollution in the area.
* Solar panels can be less effective if placed underneath heavy pollution.
* Thickness, minimum, and maximum opacity of the cloud is configurable.
* See-through the cloud to see what's underneath your cursor, no matter how polluted you are.
* Special support for spores (and potentially other modded pollutants).
* Configurable to add pollution to any planets, purely for visual effect.
* Performance-related configurations to handle any scale.

# Known Issues

### Pinned Remote Views may not show pollution

Because of the way this mod is designed, and given of the lack of events for the small Remote View tooltips, it's possible that "stale" pollution is removed and not added back when looking at the tooltip view. If you don't like this, you can extend the pollution lifetime so that it's hopefully not removed before you look at the tooltip again.

### Dragging the Remote View to move may not update pollution until dropped

Because of the way this mod is designed, and given of the lack of events for dragging the Remote View around, it's not possible to update the pollution until the dragging is finished. By default, a wide-enough area is constantly scanned, in the hopes that it fully covers the widest dragging distance.