require "model.PrototypeFilter"
-------------------------------------------------------------------------------
---Description of the module.
---@class PrototypeFilters
local PrototypeFilters = {
  classname = "HMPrototypeFilters"
}

local prototype_filters = {}

-- Use the engine's parameter name in both the exported row and the query.
-- In particular, setting-type and type share a parameter, not a filter.
local option_keys = {
  ["crafting-category"] = "crafting_category",
  ["setting-type"] = "type",
  ["research-unit-ingredient"] = "ingredient",
  ["unlocks-recipe"] = "recipe",
  -- Nested filters are optional, but dropping them broadens a pasted query.
  ["burnt-result"] = "elem_filters",
  ["place-as-tile"] = "elem_filters",
  ["place-result"] = "elem_filters",
  ["placed-as-equipment-result"] = "elem_filters",
  ["plant-result"] = "elem_filters",
  ["spoil-result"] = "elem_filters",
  ["has-ingredient-fluid"] = "elem_filters",
  ["has-ingredient-item"] = "elem_filters",
  ["has-product-fluid"] = "elem_filters",
  ["has-product-item"] = "elem_filters"
}
function PrototypeFilters.getOptionKey(filter)
  return option_keys[filter] or filter
end

local function prototypeValues(collection, key)
  local values = {}
  for _, prototype in pairs(collection) do
    values[prototype[key]] = true
  end
  return values
end

-------------------------------------------------------------------------------
---Get types
---@return table
function PrototypeFilters.getTypes()
  local types = {}
  for type,_ in pairs(prototype_filters) do
    table.insert(types, type)
  end
  return types
end

-------------------------------------------------------------------------------
---Get modes
---@return table
function PrototypeFilters.getModes()
  local modes = {"or","and"}
  return modes
end

-------------------------------------------------------------------------------
---Get inverts
---@return table
function PrototypeFilters.getInverts()
  local modes = {"false","true"}
  return modes
end

-------------------------------------------------------------------------------
---Get comparison
---@return table
function PrototypeFilters.getComparison()
  local modes = {"<", ">", "=", "≥", "≤", "≠"}
  return modes
end

-------------------------------------------------------------------------------
---Add filter type
---@param filter string
---@return PrototypeFilter
function PrototypeFilters.addFilterType(filter)
  prototype_filters[filter] = PrototypeFilter(filter)
  return prototype_filters[filter]
end

-------------------------------------------------------------------------------
---Get filter type
---@param filter_type string
---@return PrototypeFilter
function PrototypeFilters.getFilterType(filter_type)
  return prototype_filters[filter_type]
end

-------------------------------------------------------------------------------
---Get Collision Mask
---@return table
function PrototypeFilters.getCollisionMask()
  local collision_mask = {}
  for layer in pairs(prototypes.collision_layer) do
    table.insert(collision_mask, layer)
  end
  table.sort(collision_mask)
  return collision_mask
end

-------------------------------------------------------------------------------
---Get Collision Mask Mode
---@return table
function PrototypeFilters.getCollisionMaskMode()
  local collision_mask_mode = {}
  table.insert(collision_mask_mode, "collides")
  table.insert(collision_mask_mode, "layers-equals")
  return collision_mask_mode
end

-------------------------------------------------------------------------------
---initialization
function PrototypeFilters.initialization()

  local PrototypeFiltercustom = PrototypeFilters.addFilterType("custom")
  PrototypeFiltercustom:addFilter("custom")
 
  -------------------------------------------------------------------------------
  -------------------------------------------------------------------------------
  local PrototypeFilterEntity = PrototypeFilters.addFilterType("entity")

  PrototypeFilterEntity:addFilter("type", Player.getEntityPrototypeTypes())
  PrototypeFilterEntity:addFilter("name")
  PrototypeFilterEntity:addFilter("flying-robot")
  PrototypeFilterEntity:addFilter("robot-with-logistics-interface")
  PrototypeFilterEntity:addFilter("rail")
  PrototypeFilterEntity:addFilter("ghost")
  PrototypeFilterEntity:addFilter("explosion")
  PrototypeFilterEntity:addFilter("vehicle")
  PrototypeFilterEntity:addFilter("crafting-machine")
  PrototypeFilterEntity:addFilter("rolling-stock")
  PrototypeFilterEntity:addFilter("turret")
  PrototypeFilterEntity:addFilter("transport-belt-connectable")
  PrototypeFilterEntity:addFilter("wall-connectable")
  PrototypeFilterEntity:addFilter("buildable")
  PrototypeFilterEntity:addFilter("placable-in-editor")
  PrototypeFilterEntity:addFilter("clonable")
  PrototypeFilterEntity:addFilter("selectable")
  PrototypeFilterEntity:addFilter("hidden")
  PrototypeFilterEntity:addFilter("entity-with-health")
  PrototypeFilterEntity:addFilter("building")
  PrototypeFilterEntity:addFilter("fast-replaceable")
  PrototypeFilterEntity:addFilter("uses-direction")
  PrototypeFilterEntity:addFilter("minable")
  PrototypeFilterEntity:addFilter("circuit-connectable")
  PrototypeFilterEntity:addFilter("autoplace")
  PrototypeFilterEntity:addFilter("blueprintable")
  PrototypeFilterEntity:addFilter("item-to-place")
  PrototypeFilterEntity:addFilter("collision-mask")
  
  local entity_flag={}
  entity_flag["not-rotatable"]=true
  entity_flag["placeable-neutral"]=true
  entity_flag["placeable-player"]=true
  entity_flag["placeable-enemy"]=true
  entity_flag["placeable-off-grid"]=true
  entity_flag["player-creation"]=true
  entity_flag["building-direction-8-way"]=true
  entity_flag["filter-directions"]=true
  entity_flag["breaths-air"]=true
  entity_flag["not-repairable"]=true
  entity_flag["not-on-map"]=true
  entity_flag["not-deconstructable"]=true
  entity_flag["not-blueprintable"]=true
  entity_flag["not-in-bonus-gui"]=true
  entity_flag["hide-alt-info"]=true
  entity_flag["not-flammable"]=true
  entity_flag["no-automated-item-removal"]=true
  entity_flag["no-automated-item-insertion"]=true
  entity_flag["no-copy-paste"]=true
  entity_flag["not-selectable-in-game"]=true
  entity_flag["not-upgradable"]=true
  PrototypeFilterEntity:addFilter("flag", entity_flag)
  -- Factorio 2.1: the "build-base-evolution-requirement" filter was removed with the prototype property.
  PrototypeFilterEntity:addFilter("selection-priority", "comparison")
  PrototypeFilterEntity:addFilter("emissions-per-second", "comparison")
  PrototypeFilterEntity:addFilter("crafting-category", prototypes.recipe_category)

  -------------------------------------------------------------------------------
  -------------------------------------------------------------------------------
  local PrototypeFilterItem = PrototypeFilters.addFilterType("item")
  PrototypeFilterItem:addFilter("type", Player.getItemPrototypeTypes())
  PrototypeFilterItem:addFilter("name")
  PrototypeFilterItem:addFilter("tool")
  PrototypeFilterItem:addFilter("mergeable")
  PrototypeFilterItem:addFilter("hidden")
  PrototypeFilterItem:addFilter("hidden-in-factoriopedia")
  PrototypeFilterItem:addFilter("is-parameter")
  PrototypeFilterItem:addFilter("item-with-inventory")
  PrototypeFilterItem:addFilter("selection-tool")
  PrototypeFilterItem:addFilter("item-with-label")
  PrototypeFilterItem:addFilter("has-rocket-launch-products")
  PrototypeFilterItem:addFilter("fuel")
  PrototypeFilterItem:addFilter("place-result")
  PrototypeFilterItem:addFilter("burnt-result")
  PrototypeFilterItem:addFilter("place-as-tile")
  PrototypeFilterItem:addFilter("placed-as-equipment-result")
  PrototypeFilterItem:addFilter("plant-result")
  PrototypeFilterItem:addFilter("spoil-result")

  local item_flag = {}
  item_flag["hide-from-bonus-gui"] = true
  item_flag["hide-from-fuel-tooltip"] = true
  item_flag["not-stackable"] = true
  item_flag["primary-place-result"] = true
  item_flag["mod-openable"] = true
  item_flag["only-in-cursor"] = true
  PrototypeFilterItem:addFilter("flag", item_flag)
  PrototypeFilterItem:addFilter("subgroup", prototypes.item_subgroup)
  PrototypeFilterItem:addFilter("fuel-category", prototypes.fuel_category)
  PrototypeFilterItem:addFilter("stack-size", "comparison")
  PrototypeFilterItem:addFilter("fuel-value", "comparison")
  PrototypeFilterItem:addFilter("fuel-acceleration-multiplier", "comparison")
  PrototypeFilterItem:addFilter("fuel-top-speed-multiplier", "comparison")
  PrototypeFilterItem:addFilter("fuel-emissions-multiplier", "comparison")

  -------------------------------------------------------------------------------
  -------------------------------------------------------------------------------
  local PrototypeFilterEquipement = PrototypeFilters.addFilterType("equipment")
  PrototypeFilterEquipement:addFilter("type", prototypeValues(prototypes.equipment, "type"))
  PrototypeFilterEquipement:addFilter("item-to-place")

  -------------------------------------------------------------------------------
  -------------------------------------------------------------------------------
  local PrototypeFilterModSetting = PrototypeFilters.addFilterType("mod")
  PrototypeFilterModSetting:addFilter("type", prototypeValues(prototypes.mod_setting, "type"))
  PrototypeFilterModSetting:addFilter("mod", prototypeValues(prototypes.mod_setting, "mod"))
  local setting_type = {}
  setting_type["startup"] = true
  setting_type["runtime-global"] = true
  setting_type["runtime-per-user"] = true
  PrototypeFilterModSetting:addFilter("setting-type", setting_type)

  -------------------------------------------------------------------------------
  -------------------------------------------------------------------------------
  local PrototypeFilterAchievement = PrototypeFilters.addFilterType("achievement")
  PrototypeFilterAchievement:addFilter("type", prototypeValues(prototypes.achievement, "type"))
  PrototypeFilterAchievement:addFilter("allowed-without-fight")

  -------------------------------------------------------------------------------
  -------------------------------------------------------------------------------
  local PrototypeFilterTile = PrototypeFilters.addFilterType("tile")
  PrototypeFilterTile:addFilter("minable")
  PrototypeFilterTile:addFilter("autoplace")
  PrototypeFilterTile:addFilter("blueprintable")
  PrototypeFilterTile:addFilter("item-to-place")
  PrototypeFilterTile:addFilter("collision-mask")
  PrototypeFilterTile:addFilter("walking-speed-modifier", "comparison")
  PrototypeFilterTile:addFilter("vehicle-friction-modifier", "comparison")
  PrototypeFilterTile:addFilter("decorative-removal-probability", "comparison")
  PrototypeFilterTile:addFilter("absorptions-per-second", "comparison")

  -------------------------------------------------------------------------------
  -------------------------------------------------------------------------------
  local PrototypeFilterDecorative = PrototypeFilters.addFilterType("decorative")
  PrototypeFilterDecorative:addFilter("decal")
  PrototypeFilterDecorative:addFilter("autoplace")
  PrototypeFilterDecorative:addFilter("collision-mask")

  -------------------------------------------------------------------------------
  -------------------------------------------------------------------------------
  local PrototypeFilterFluid = PrototypeFilters.addFilterType("fluid")
  PrototypeFilterFluid:addFilter("name")
  PrototypeFilterFluid:addFilter("hidden")
  PrototypeFilterFluid:addFilter("subgroup", Player.getFluidPrototypeSubgroups())
  PrototypeFilterFluid:addFilter("default-temperature", "comparison")
  PrototypeFilterFluid:addFilter("max-temperature", "comparison")
  PrototypeFilterFluid:addFilter("heat-capacity", "comparison")
  PrototypeFilterFluid:addFilter("fuel-value", "comparison")
  PrototypeFilterFluid:addFilter("emissions-multiplier", "comparison")
  PrototypeFilterFluid:addFilter("gas-temperature", "comparison")

  -------------------------------------------------------------------------------
  -------------------------------------------------------------------------------
  local PrototypeFilterRecipe = PrototypeFilters.addFilterType("recipe")
  PrototypeFilterRecipe:addFilter("enabled")
  PrototypeFilterRecipe:addFilter("hidden")
  PrototypeFilterRecipe:addFilter("hidden-from-flow-stats")
  PrototypeFilterRecipe:addFilter("hidden-from-player-crafting")
  PrototypeFilterRecipe:addFilter("allow-as-intermediate")
  PrototypeFilterRecipe:addFilter("allow-intermediates")
  PrototypeFilterRecipe:addFilter("allow-decomposition")
  PrototypeFilterRecipe:addFilter("always-show-made-in")
  PrototypeFilterRecipe:addFilter("has-ingredients")
  PrototypeFilterRecipe:addFilter("has-products")
  PrototypeFilterRecipe:addFilter("subgroup", prototypes.item_subgroup)
  PrototypeFilterRecipe:addFilter("category", prototypes.recipe_category)
  PrototypeFilterRecipe:addFilter("energy", "comparison")
  PrototypeFilterRecipe:addFilter("emissions-multiplier", "comparison")
  PrototypeFilterRecipe:addFilter("request-paste-multiplier", "comparison")
  PrototypeFilterRecipe:addFilter("overload-multiplier", "comparison")
  
    -------------------------------------------------------------------------------
  -------------------------------------------------------------------------------
  local PrototypeFilterTechnology = PrototypeFilters.addFilterType("technology")
  PrototypeFilterTechnology:addFilter("enabled")
  PrototypeFilterTechnology:addFilter("hidden")
  PrototypeFilterTechnology:addFilter("upgrade")
  PrototypeFilterTechnology:addFilter("visible-when-disabled")
  PrototypeFilterTechnology:addFilter("has-effects")
  PrototypeFilterTechnology:addFilter("has-prerequisites")
  PrototypeFilterTechnology:addFilter("research-unit-ingredient", PrototypeFilter("item"):getElements({{filter="type", type="tool"}}))
  PrototypeFilterTechnology:addFilter("level", "comparison")
  PrototypeFilterTechnology:addFilter("max-level", "comparison")
  PrototypeFilterTechnology:addFilter("time", "comparison")

end

return PrototypeFilters
