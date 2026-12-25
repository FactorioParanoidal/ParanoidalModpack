require("prototypes.recipe.roboport-recipe-updates")
require("prototypes.recipe.robots-recipe-updates")
require("prototypes.recipe.inserter-recipe-updates")
require("prototypes.recipe.belt-recipe-updates")
require("prototypes.recipe.storage-tank-recipe-updates")
require("prototypes.recipe.train-recipe-updates")
require("prototypes.recipe.pump-recipe-updates")
require("prototypes.recipe.logistic-container-recipe-updates")
require("prototypes.technology-updates")
require("prototypes.repair-pack-updates")
require("prototypes.aai-updates")

local raw = data.raw
local burner = raw.inserter["burner-inserter"]
if burner then burner.allow_burner_leech = true end

-- A variant can still point at its donor's resistances. Install a private
-- array and fill only the damage types not already supplied by an integration.
local damage = raw["damage-type"]
local function protect(entity, armoured)
  if not entity then return end
  local rows, existing = {}, {}
  for i, row in ipairs(entity.resistances or {}) do
    rows[i], existing[row.type] = row, true
  end
  local function add(name, decrease, percent)
    if damage[name] and not existing[name] then
      rows[#rows + 1] = {type = name, decrease = decrease, percent = percent}
    end
  end
  add("bob-pierce", armoured and 15 or 5, armoured and 90 or 25)
  add("bob-plasma", armoured and 25 or 15, armoured and 90 or 50)
  if #rows > #(entity.resistances or {}) then entity.resistances = rows end
end
if settings.startup["bobmods-logistics-trains"].value and (damage["bob-pierce"] or damage["bob-plasma"]) then
  for _, kind in ipairs({"locomotive", "cargo-wagon", "fluid-wagon"}) do
    local family = raw[kind] or {}
    protect(family[kind], false)
    for i = 2, 3 do protect(family["bob-" .. kind .. "-" .. i], false) end
    protect(family["bob-armoured-" .. kind], true)
    protect(family["bob-armoured-" .. kind .. "-2"], true)
  end
end

local drainless = settings.startup["bobmods-logistics-drainlessinserters"].value
for _, inserter in pairs(raw.inserter) do
  if not inserter.bobinserter_non_adjustable then inserter.allow_custom_vectors = true end
  local power = inserter.energy_source
  if drainless and power and power.type == "electric" and power.drain ~= "0W" then
    local own = {}
    for key, value in pairs(power) do own[key] = value end
    own.drain = "0W"
    inserter.energy_source = own
  end
end
if settings.startup["bobmods-logistics-disableroboports"].value then
  bobmods.lib.item.hide_entity("roboport", "roboport")
  bobmods.lib.item.hide("roboport")
  bobmods.lib.recipe.hide("roboport")
end
for i, prefix in ipairs({"", "fast-", "express-"}) do
  for _, family in ipairs({"transport-belt", "underground-belt", "splitter"}) do
    bobmods.lib.item.set_subgroup(prefix .. family, "bob-logistic-tier-" .. i)
  end
end
if raw.pump.pump and raw.pump["bob-pump-2"] then raw.pump.pump.next_upgrade = "bob-pump-2" end
if not mods.recycler then return end

-- Generate the explicit Bob ranges only; unrelated prototypes that happen
-- to have the same suffix must not enter this reverse-recipe pass.
local names = {}
local function add(name)
  if raw.recipe[name] then names[#names + 1] = name end
end
local function numbered(family, first, last)
  for i = first, last do add("bob-" .. family .. "-" .. i) end
end
for _, family in ipairs({"active-provider-chest", "buffer-chest", "passive-provider-chest", "requester-chest", "storage-chest"}) do
  numbered(family, 2, 3)
end
for _, family in ipairs({"cargo-wagon", "fluid-wagon", "locomotive"}) do
  add("bob-armoured-" .. family)
  add("bob-armoured-" .. family .. "-2")
  numbered(family, 2, 3)
end
for _, family in ipairs({"construction-robot", "logistic-robot", "repair-pack"}) do numbered(family, 2, 5) end
for _, family in ipairs({"flying-robot-frame", "logistic-zone-expander", "pump", "robo-charge-port", "robo-charge-port-large",
    "robochest", "roboport-antenna", "roboport-chargepad", "storage-tank", "storage-tank-all-corners", "roboport"}) do
  numbered(family, 2, 4)
end
numbered("roboport-door", 1, 4)
for _, family in ipairs({"robot-brain", "robot-tool-construction", "robot-tool-logistic"}) do
  add("bob-" .. family)
  numbered(family, 2, 4)
end
for _, name in ipairs({"bob-express-bulk-inserter", "bob-express-inserter", "bob-red-bulk-inserter",
    "bob-storage-tank-all-corners", "bob-turbo-bulk-inserter", "bob-turbo-inserter", "bulk-inserter", "cargo-wagon",
    "construction-robot", "fast-inserter", "fluid-wagon", "flying-robot-frame", "inserter", "lab", "locomotive",
    "logistic-robot", "long-handed-inserter", "passive-provider-chest", "pump", "repair-pack", "roboport",
    "storage-chest", "storage-tank"}) do add(name) end
for _, prefix in ipairs({"bob-basic-", "", "fast-", "express-", "turbo-", "bob-ultimate-"}) do
  for _, family in ipairs({"splitter", "transport-belt", "underground-belt"}) do add(prefix .. family) end
end
-- Match the alphabetical order of the original main batch.
table.sort(names)
bobmods.lib.recipe.update_recycling_recipe(names)
local reverse = raw.recipe["long-handed-inserter-recycling"]
if reverse and settings.startup["bobmods-logistics-inserteroverhaul"].value then
  reverse.localised_name = {"recipe-name.recycling", {"entity-name.bob-red-inserter"}}
end
