local catalog = require("prototypes.recipe.families")
local sounds = require("__base__.prototypes.item_sounds")
local settings = bobmods.modules

-- Both the initial amounts and the per-level coefficients are public Bob
-- settings. Consumption deliberately scales differently for each family.
local effects = {
  speed = function(n)
    return {
      speed = n * settings.SpeedPerLevel + settings.SpeedBonus,
      consumption = (n + 1) * settings.ConsumptionPenaltyPerLevel + settings.ConsumptionPenalty,
      quality = -n * settings.QualityPerLevel - settings.QualityBonus,
    }
  end,
  efficiency = function(n)
    return {consumption = -n * settings.ConsumptionPerLevel - settings.ConsumptionBonus}
  end,
  productivity = function(n)
    return {
      productivity = n * settings.ProductivityPerLevel + settings.ProductivityBonus,
      consumption = 2 * n * settings.ConsumptionPenaltyPerLevel + settings.ConsumptionPenalty,
      pollution = n * settings.PollutionPenaltyPerLevel + settings.PollutionPenalty,
      speed = -n * settings.SpeedPenaltyPerLevel - settings.SpeedPenalty,
    }
  end,
  ["pollution-clean"] = function(n)
    return {pollution = -n * settings.PollutionPerLevel - settings.PollutionBonus}
  end,
  ["pollution-create"] = function(n)
    return {pollution = n * settings.PollutionCreatePerLevel + settings.PollutionCreateBonus}
  end,
  quality = function(n)
    return {quality = n * settings.QualityPerLevel + settings.QualityBonus, speed = -settings.SpeedPenalty}
  end,
}

local function art(path, order, primary, secondary)
  return {path = "__bobmodules__/graphics/icons/" .. path, order = order,
    tint = {primary = util.color(primary), secondary = util.color(secondary)}}
end
local styles = {
  speed = art("blue/blue", "m-s-", "70b6ff", "30d2ff"),
  efficiency = art("green/green", "m-e-", "95e26c", "2bff2b"),
  productivity = art("red-yellow/red-yellow", "m-p-", "f27c52", "ffe27c"),
  ["pollution-clean"] = art("pine/pine", "m-p-cl-", "7a9e96", "bfffd2"),
  ["pollution-create"] = art("brown/brown", "m-p-cr-", "9c7c60", "fff0d9"),
  quality = art("quality/gray-red", nil, "b7b7b7", "ff5959"),
}
local function new_module(family, tier, name)
  local module = {
    type = "module", name = name, tier = tier, category = family.key,
    inventory_move_sound = sounds.module_inventory_move, pick_sound = sounds.module_inventory_pickup,
    drop_sound = sounds.module_inventory_move, stack_size = 50, requires_beacon_alt_mode = false, weight = 20000,
  }
  if family.native then
    local first = family.modules[1]
    module.localised_name = {"", {"item-name." .. first}, " " .. tier}
    module.localised_description = {"item-description." .. first}
  end
  if family.key == "quality" then
    module.color_hint = {text = "Q"}
    module.order = "d[quality]-" .. (tier == 4 and "d" or "e") .. "[quality-module-" .. tier .. "]"
  end
  return module
end

local additions = {}
for _, family in ipairs(catalog.families) do
  local style = styles[family.key]
  for tier, name in ipairs(family.modules) do
    local module
    if family.native and tier <= 3 then
      module = data.raw.module[name]
    else
      module = new_module(family, tier, name)
      additions[#additions + 1] = module
    end
    module.icons, module.icon, module.icon_size = nil, style.path .. "_0" .. tier .. ".png", 64
    module.subgroup = family.key .. "-module"
    if style.order then module.order = style.order .. tier end
    module.beacon_tint = table.deepcopy(style.tint)
    module.art_style = "bob-5-lights"
    module.effect = effects[family.key](tier - 1)
  end
end
data:extend(additions)
