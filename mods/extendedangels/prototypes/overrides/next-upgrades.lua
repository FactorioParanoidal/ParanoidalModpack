local function link(kind, from, to)
  local prototypes = data.raw[kind]
  local source, target = prototypes[from], prototypes[to]
  if not source or not target or not source.fast_replaceable_group then return end
  if target.fast_replaceable_group ~= source.fast_replaceable_group then return end
  if not source.next_upgrade or source.next_upgrade == to then source.next_upgrade = to end
end

if angelsmods.bioprocessing then
  local bio = require("prototypes.bio-families")
  for _, family in ipairs({
    bio.press, bio.processor, bio.crop, bio.seed, bio.temperate, bio.desert, bio.swamp, bio.nutrient,
    bio.fish, bio.puffer, bio.biter, bio.arboretum, bio.temperate_generator, bio.swamp_generator,
    bio.desert_generator, bio.algae, bio.hatchery, bio.butchery, bio.composter,
  }) do
    link(family.type or "assembling-machine", family[family.donor], family[family.donor + 1])
  end
  for name, order in pairs({ [bio.desert[1]] = "bd", [bio.swamp[1]] = "bg" }) do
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
