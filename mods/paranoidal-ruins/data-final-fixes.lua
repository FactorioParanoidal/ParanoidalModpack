-- Legendary ruins: relics take the final categories / science packs of the buildings they copy,
-- after the other mods have extended those buildings.
local function union(...)
  local seen, out = {}, {}
  -- A missing optional donor must not hide the relic's own categories.
  for i = 1, select("#", ...) do
    local list = select(i, ...)
    for _, v in ipairs(list or {}) do
      if not seen[v] then
        seen[v] = true
        out[#out + 1] = v
      end
    end
  end
  return out
end

local function get(type_name, name) return data.raw[type_name] and data.raw[type_name][name] end

-- Ordinary local fauna, including Bob's ordinary tiers when enabled. Do not inherit boss lists.
local nest = get("unit-spawner", "pd-infected-ship-nest")
nest.result_units = {}
for _, name in ipairs({"biter-spawner", "spitter-spawner"}) do
  for _, entry in ipairs(get("unit-spawner", name).result_units) do
    -- UnitSpawnDefinition and each individual SpawnPoint independently
    -- support either positional or named fields in 2.1.
    local copy = table.deepcopy(entry)
    for _, point in ipairs(copy.spawn_points or copy[2]) do
      local key = point.spawn_weight ~= nil and "spawn_weight" or 2
      point[key] = point[key] * 0.5
    end
    nest.result_units[#nest.result_units + 1] = copy
  end
end

local daedalus = get("assembling-machine", "pd-relic-daedalus-workshop")
local am2 = get("assembling-machine", "assembling-machine-2")
if daedalus and am2 then daedalus.crafting_categories = union(am2.crafting_categories or daedalus.crafting_categories) end

local crucible, chemical = get("assembling-machine", "pd-relic-crucible"), get("assembling-machine", "chemical-plant")
if crucible and chemical then
  crucible.crafting_categories = union(chemical.crafting_categories or crucible.crafting_categories)
end

local forge = get("furnace", "pd-relic-hephaestus-forge")
if forge then
  local stone, steel = get("furnace", "stone-furnace"), get("furnace", "steel-furnace")
  forge.crafting_categories = union(stone and stone.crafting_categories, steel and steel.crafting_categories, forge.crafting_categories)
  -- The donor was copied before the final slag recipes were installed. A
  -- plate and its slag must fit at the same time. Never shrink an old forge.
  forge.result_inventory_size = math.max(2, forge.result_inventory_size or 0,
    stone and stone.result_inventory_size or 0, steel and steel.result_inventory_size or 0)
end

local blast = get("assembling-machine", "angels-blast-furnace")
local upgraded = get("assembling-machine", "pd-relic-hephaestus-blast")
if upgraded and blast then
  upgraded.crafting_categories = union(blast.crafting_categories)
  upgraded.crafting_speed = 3 * blast.crafting_speed
  upgraded.module_slots = 2
end

-- Ammunition research already follows the bullet category. Only the separate
-- effects targeting the donor by name need a corresponding turret ID.
local fist = "pd-relic-knuckle"
if get("ammo-turret", fist) then
  for _, tech in pairs(data.raw.technology) do
    local source, present
    for _, effect in ipairs(tech.effects or {}) do
      if effect.type == "turret-attack" then
        if effect.turret_id == "gun-turret" then source = effect end
        if effect.turret_id == fist then present = true end
      end
    end
    if source and not present then
      local effect = table.deepcopy(source)
      effect.turret_id, effect.hidden = fist, true
      tech.effects[#tech.effects + 1] = effect
    end
  end
end

local archive, lab = get("lab", "pd-relic-archive"), get("lab", "lab")
if archive and lab then archive.inputs = union(lab.inputs or archive.inputs) end

local drill = get("mining-drill", "pd-relic-deep-drill")
if drill then
  local electric, area = get("mining-drill", "electric-mining-drill"), get("mining-drill", "bob-area-mining-drill-1")
  drill.resource_categories = union(electric and electric.resource_categories, area and area.resource_categories, drill.resource_categories)
  -- No spoiler in the "Mined by" list of every ore tooltip.
  drill.hidden = true
end

-- Relics are found only in legendary ruins: report a recipe that makes one (another mod).
for name, recipe in pairs(data.raw.recipe) do
  if name:sub(1, 9) == "pd-relic-" then recipe.hidden_in_factoriopedia = true end
  for _, result in pairs(recipe.results or {}) do
    if type(result) == "table" and type(result.name) == "string" and result.name:find("^pd%-relic%-") then
      log("[legendary] warning: recipe " .. name .. " produces relic " .. result.name)
    end
  end
end

-- Hide the relics and their fixed production chains, not unrelated prototypes
-- of other mods. The subgroup also owns every placeable relic item.
local subgroup = data.raw["item-subgroup"]["pd-legendary-relics"]
subgroup.hidden_in_factoriopedia = true
for name, prototype in pairs(data.raw["recipe-category"]) do
  if name:sub(1, 9) == "pd-relic-" then prototype.hidden_in_factoriopedia = true end
end
