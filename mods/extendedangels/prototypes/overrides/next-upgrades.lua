local function link(kind, from, to)
  local prototypes = data.raw[kind]
  local source, target = prototypes[from], prototypes[to]
  if not source or not target or not source.fast_replaceable_group then return end
  if target.fast_replaceable_group ~= source.fast_replaceable_group then return end
  if not source.next_upgrade or source.next_upgrade == to then source.next_upgrade = to end
end

if angelsmods.bioprocessing then
  for _, family in ipairs({
    "angels-bio-press", "angels-bio-processor", "angels-crop-farm", "angels-seed-extractor",
    "angels-temperate-farm", "angels-desert-farm", "angels-swamp-farm", "angels-nutrient-extractor",
    "angels-bio-refugium-fish", "angels-bio-refugium-puffer", "angels-bio-refugium-biter",
  }) do link("assembling-machine", family, family .. "-2") end
  for _, family in ipairs({ "angels-bio-arboretum", "angels-bio-generator-temperate",
      "angels-bio-generator-swamp", "angels-bio-generator-desert" }) do
    link("assembling-machine", family .. "-1", family .. "-2")
  end
  link("assembling-machine", "angels-algae-farm-4", "angels-algae-farm-5")
  for _, family in ipairs({ "angels-bio-hatchery", "angels-bio-butchery", "angels-composter" }) do
    link("furnace", family, family .. "-2")
  end
  for name, order in pairs({ ["angels-desert-farm"] = "bd", ["angels-swamp-farm"] = "bg" }) do
    if data.raw.recipe[name] then data.raw.recipe[name].order = order end
  end
end

if angelsmods.petrochem then
  link("assembling-machine", "angels-advanced-chemical-plant-2", "angels-advanced-chemical-plant-3")
  link("assembling-machine", "angels-air-filter-3", "angels-air-filter-4")
end

if angelsmods.refining then
  for family, tier in pairs({
    ["angels-hydro-plant"] = 3, ["angels-salination-plant"] = 2, ["angels-washing-plant"] = 2,
    ["angels-ore-crusher"] = 3, ["angels-ore-floatation-cell"] = 3, ["angels-ore-leaching-plant"] = 3,
    ["angels-ore-refinery"] = 2,
  }) do
    link("assembling-machine", family .. "-" .. tier, family .. "-" .. (tier + 1))
  end
end

if mods["angelsaddons-storage"] and angelsmods.addons.storage.warehouses then
  for _, family in ipairs(require("prototypes.warehouse-families")) do
    link(family.type, family.name, family.names[2])
  end
end
