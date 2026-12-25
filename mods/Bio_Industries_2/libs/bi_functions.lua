
function BI_Functions.lib.allow_productivity(recipe_name)
  -- Factorio 2.1: module.limitation no longer controls recipe eligibility.
  local recipe = data.raw.recipe[recipe_name]
  if recipe and recipe.allow_productivity == nil then recipe.allow_productivity = true end
end


function BI_Functions.lib.remove_from_blueprint(check_tile)
  if data.raw.tile[check_tile] then
    data.raw.tile[check_tile].can_be_part_of_blueprint = false
  end
end


function BI_Functions.lib.fuel_emissions_multiplier_update(item2update, value)
  local target = thxbob.lib.item.find_item(item2update)
  if target and target.fuel_value then
    target.fuel_emissions_multiplier = value
  end
end
