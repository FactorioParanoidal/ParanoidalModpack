local constants = require "scripts.constants"
local name = constants.ENTITY_NAME
local recipe, item = data.raw.recipe[name], data.raw.item[name]
local owner = data.raw.technology["cybersyn-train-network"] or data.raw.technology["circuit-network"]

local function unlock(technology)
  local effects = technology.effects or {}
  for _, effect in ipairs(effects) do
    if effect.type == "unlock-recipe" and effect.recipe == name then return end
  end
  local copy = {}
  for i, effect in ipairs(effects) do copy[i] = effect end
  copy[#copy + 1] = {type = "unlock-recipe", recipe = name}
  technology.effects = copy
end
if recipe and owner then unlock(owner) end

local combinators = data.raw["constant-combinator"]
local donor, target = combinators["constant-combinator"], combinators[name]
if donor and target then
  -- Keep manual fast replacement independent of the upgrade planner switch.
  donor.fast_replaceable_group = donor.fast_replaceable_group or "constant-combinator"
  target.fast_replaceable_group = donor.fast_replaceable_group
  if settings.startup[constants.SETTINGS.UPGRADEABLE].value then donor.next_upgrade = name end
end

if mods["nullius"] and item and recipe then
  item.subgroup = data.raw.item["train-stop"].subgroup
  recipe.subgroup = data.raw.recipe["train-stop"].subgroup or item.subgroup
end
