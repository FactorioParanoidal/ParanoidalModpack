-- Expedition finds only. No prototypes in storage, no random scans of other mods' items.
-- Each row: item ID, relative weight, inclusive amounts, access. A companion costs
-- another position, never another roll. Keep the order stable within each shelf.
--   nil      ordinary field supplies; intentionally usable before mass production
--   scarce   limited early equipment; shared cap across base and merit draws
--   known    require the actual unlocked product (recycling may yield gated parts)
--   rare     both scarce and known
--   economy  early tools phased out by the first electric equivalent
local shelves = {
  { "power", {
    -- The regular offshore pump needs electricity to start on this build. The
    -- complete coal-fired set shares a grade and requires shore access and fuel.
    { "boiler", 9, 1, 1, nil, { { "steam-engine", 2 }, { "offshore-mk0-pump", 1 } } },
    { "solar-panel", 10, 3, 5, "scarce", citadel={5,8} },
    { "accumulator", 6, 1, 2, "scarce", citadel={2,4} },
    { "small-electric-pole", 5, 10, 16 },
    { "medium-electric-pole", 6, 4, 8 },
    { "big-electric-pole", 4, 3, 5 },
    { "substation", 3, 1, 2, "known" },
    { "bob-solar-panel-large", 3, 1, 2, "rare" },
  } },
  { "mining", {
    { "burner-mining-drill", 4, 2, 4, "economy", until_item="electric-mining-drill" },
    { "electric-mining-drill", 10, 2, 3, "scarce" },
    { "angels-burner-ore-crusher", 6, 2, 3, "economy", until_item="angels-ore-crusher" },
    { "angels-ore-crusher", 8, 1, 2 },
    { "angels-ore-sorting-facility", 6, 1, 2 },
    { "bob-area-mining-drill-1", 6, 1, 2, "rare" },
    { "angels-ore-floatation-cell", 4, 1, 2, "known" },
    { "angels-ore-processing-machine", 3, 1, 2, "known" },
  } },
  { "metal", {
    { "stone-furnace", 5, 4, 8, "economy", until_item="steel-furnace" },
    { "steel-furnace", 8, 2, 4 },
    { "bi-cokery", 6, 2, 3 },
    { "angels-blast-furnace", 9, 1, 2, "scarce" },
    { "angels-induction-furnace", 6, 1, 1, "known", { { "angels-casting-machine", 1 } } },
    { "electric-furnace", 4, 1, 2, "known" },
  } },
  { "factory", {
    { "burner-assembling-machine", 5, 2, 3, "economy", until_item="assembling-machine-1" },
    { "assembling-machine-1", 8, 2, 3 },
    { "assembling-machine-2", 6, 1, 2, "scarce" },
    { "inserter", 8, 8, 12 },
    { "long-handed-inserter", 5, 4, 6, "known" },
    -- Fast inserters in Paranoidal recycle to titanium parts.
    { "fast-inserter", 5, 4, 6, "known" },
    { "bulk-inserter", 3, 2, 3, "known" },
  } },
  { "fluid", {
    { "pipe", 7, 18, 30, nil, { { "pipe-to-ground", 4 } } },
    { "storage-tank", 7, 1, 2 },
    { "offshore-pump", 4, 1, 2 },
    { "pump", 6, 2, 3, "known" },
    { "pumpjack", 8, 1, 2, "scarce" },
    { "oil-refinery", 5, 1, 1, "known" },
    { "bob-storage-tank-2", 3, 1, 2, "known" },
  } },
  { "chemistry", {
    { "chemical-plant", 8, 1, 2 },
    { "angels-clarifier", 5, 1, 2 },
    { "angels-flare-stack", 5, 1, 2 },
    { "angels-liquifier", 6, 1, 2 },
    { "angels-electrolyser", 6, 1, 2, "scarce" },
    { "angels-filtration-unit", 4, 1, 2, "known" },
    { "angels-hydro-plant", 4, 1, 2, "known" },
  } },
  { "green", {
    { "bi-bio-greenhouse", 7, 2, 3 },
    { "bi-wooden-pole-big", 6, 3, 5 },
    { "angels-washing-plant", 6, 1, 2 },
    { "angels-air-filter", 5, 1, 2, "known" },
    { "angels-crystallizer", 3, 1, 1, "known" },
  } },
  { "logistics", {
    { "iron-chest", 6, 6, 10 },
    { "steel-chest", 7, 3, 6 },
    { "transport-belt", 7, 24, 40, nil, { { "underground-belt", 4 }, { "splitter", 2 } } },
    { "fast-transport-belt", 5, 24, 40, "known", { { "fast-underground-belt", 4 }, { "fast-splitter", 2 } } },
    { "storage-chest", 4, 2, 4, "known" },
    { "passive-provider-chest", 4, 2, 4, "known" },
  } },
  { "rail", {
    { "rail", 10, 40, 64, "known" },
    { "rail-signal", 6, 6, 10, "known", { { "rail-chain-signal", 4 } } },
    { "train-stop", 6, 2, 2, "known" },
    { "locomotive", 3, 1, 1, "rare" },
    { "concrete", 6, 40, 60 },
  } },
  { "defence", {
    { "stone-wall", 9, 24, 40 },
    { "gate", 4, 3, 5 },
    { "gun-turret", 7, 2, 3 },
    { "bob-gun-turret-2", 6, 1, 2, "scarce" },
    { "land-mine", 6, 10, 16, "known" },
    { "laser-turret", 4, 1, 2, "known" },
    { "bob-sniper-turret-1", 3, 1, 2, "known" },
  } },
  { "arsenal", {
    { "piercing-rounds-magazine", 10, 25, 50, citadel={50,80} },
    { "grenade", 9, 8, 16 },
    { "combat-shotgun", 6, 1, 1, "scarce", { { "piercing-shotgun-shell", 24 } } },
    { "poison-capsule", 4, 5, 8, "known" },
    { "defender-capsule", 5, 5, 10, "known" },
    { "rocket-launcher", 4, 1, 1, "known", { { "rocket", 20 } } },
    { "flamethrower", 3, 1, 1, "known", { { "flamethrower-ammo", 12 } } },
  } },
  { "gear", {
    { "heavy-armor", 5, 1, 1, "economy", until_item="modular-armor" },
    { "repair-pack", 6, 10, 16 },
    { "car", 4, 1, 1, "scarce" },
    { "modular-armor", 4, 1, 1, "rare" },
    { "solar-panel-equipment", 5, 2, 3, "known", { { "battery-equipment", 1 } }, grid=true },
    { "energy-shield-equipment", 4, 1, 1, "known", grid=true },
    { "night-vision-equipment", 3, 1, 1, "known", grid=true },
    { "exoskeleton-equipment", 3, 1, 1, "rare", grid=true },
  } },
  { "science", {
    { "burner-lab", 4, 1, 2, "economy", until_item="lab" },
    { "lab", 9, 1, 2 },
    { "radar", 8, 1, 2 },
    { "small-lamp", 5, 8, 12 },
    { "bob-radar-2", 4, 1, 1, "known" },
    { "bob-lab-2", 4, 1, 1, "rare" },
  } },
  { "automation", {
    { "constant-combinator", 5, 3, 5 },
    { "decider-combinator", 6, 2, 4 },
    { "arithmetic-combinator", 6, 2, 4 },
    { "programmable-speaker", 4, 1, 2 },
    { "roboport", 8, 1, 1, "rare", { { "construction-robot", 6 } } },
    { "personal-roboport-equipment", 6, 1, 1, "rare", { { "construction-robot", 4 } }, grid=true },
    { "logistic-robot", 4, 4, 6, "known" },
  } },
  { "modules", {
    { "speed-module", 6, 1, 2, "scarce" },
    { "efficiency-module", 6, 1, 2, "scarce" },
    { "productivity-module", 6, 1, 2, "scarce" },
    { "speed-module-2", 4, 1, 2, "rare" },
    { "efficiency-module-2", 4, 1, 2, "rare" },
    { "productivity-module-2", 4, 1, 2, "rare" },
  } },
}

return shelves
