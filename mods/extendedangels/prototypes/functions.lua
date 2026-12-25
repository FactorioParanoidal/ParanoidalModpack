extangels = extangels or {}
extangels.triggers = extangels.triggers or {}

function extangels.numeral_tier(icon_data, tier, tint)
  return angelsmods.functions.add_number_icon_layer({ table.deepcopy(icon_data) }, tier, tint)
end

-- Replace only Angel's old numerals. Keeping just layer 1 would discard masks,
-- shifts and badges already applied to the donor by other mods.
function extangels.number_existing(prototype, tier, tint)
  if not prototype then return end
  local layers = {}
  for _, layer in ipairs(prototype.icons or {}) do
    local icon = layer.icon
    if icon and not icon:match("^__angelsrefininggraphics__/graphics/icons/numerals/num%-%d+%.png$")
        and not icon:match("^__angelsrefininggraphics__/graphics/icons/numerals/num%-%d+%-outline%.png$") then
      layers[#layers + 1] = table.deepcopy(layer)
    end
  end
  if not layers[1] and prototype.icon then
    layers[1] = { icon = prototype.icon, icon_size = prototype.icon_size or 64 }
  end
  if not layers[1] then return end
  layers[1].icon_size = layers[1].icon_size or prototype.icon_size or 64
  prototype.icons = angelsmods.functions.add_number_icon_layer(layers, tier, tint)
  prototype.icon = nil
end

-- util.merge cannot clear a donor's next_upgrade with a nil table entry, and
-- merging a new mining result into an existing results array keeps both forms.
function extangels.extend_building(name, spec, tint)
  local kind = spec.type or "assembling-machine"
  local source = data.raw[kind] and data.raw[kind][spec.source]
  if not source then return end
  local item = {
    type = "item", name = name, place_result = name, stack_size = spec.stack_size or 10,
    subgroup = spec.subgroup, order = spec.order,
    icons = extangels.numeral_tier({ icon = spec.icon, icon_size = spec.icon_size or 32 }, spec.tier, spec.tint or tint),
  }
  local entity = table.deepcopy(source)
  entity.name = name
  entity.icon, entity.icons = nil, table.deepcopy(item.icons)
  entity.next_upgrade = spec.next_upgrade
  entity.minable = entity.minable or { mining_time = 1 }
  entity.minable.results, entity.minable.result, entity.minable.count = nil, name, nil
  if spec.inventory_size then
    entity.inventory_size, entity.subgroup = spec.inventory_size, spec.subgroup
  end
  if spec.crafting_speed then entity.crafting_speed = spec.crafting_speed end
  if spec.module_slots then entity.module_slots = spec.module_slots end
  if spec.energy_usage then entity.energy_usage = spec.energy_usage end
  if spec.emissions_per_minute ~= nil then
    local energy = entity.energy_source
    local emissions = energy.emissions_per_minute or {}
    emissions.pollution = spec.emissions_per_minute
    energy.emissions_per_minute = emissions
  end
  data:extend({ item, entity })
  if spec.allow_bio_productivity then angelsmods.functions.allow_bio_productivity(name) end
  return entity
end

-- The named building may be a furnace. Only clear subgroups when a real item
-- can supply the replacement; never leave a recipe without a valid subgroup.
function extangels.sort_buildings(groups)
  if not settings.startup["extangels-adjust-ordering"].value then return end
  for name, subgroup in pairs(groups) do
    local item = data.raw.item[name]
    if item and data.raw["item-subgroup"][subgroup] then
      item.subgroup = subgroup
      local entity = data.raw["assembling-machine"][name] or data.raw.furnace[name]
      if entity and item.place_result == name then entity.subgroup = nil end
      local recipe = data.raw.recipe[name]
      if recipe then
        local results = recipe.results
        local product = results and results[1]
        if recipe.main_product == name or (not recipe.main_product and product and not results[2]
            and product.type ~= "fluid" and (product.name or product[1]) == name) then
          recipe.subgroup = nil
        end
      end
    end
  end
end
