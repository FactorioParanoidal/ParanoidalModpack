-- Each call owns its rows. The Angel override queue and the pack can change
-- individual ingredients, carrier returns and icon layers independently.
local parts = {}
local icons = "__paranoidal-petrochem__/graphics/icons/"

function parts.recipe(name, family, seconds, fields)
  fields.type, fields.name, fields.enabled = "recipe", name, false
  fields.categories = fields.categories or {"chemistry"}
  fields.subgroup = "angels-petrochem-" .. family
  fields.energy_required = seconds
  return fields
end

function parts.item(name, amount) return {type = "item", name = name, amount = amount} end
function parts.fluid(name, amount) return {type = "fluid", name = name, amount = amount} end

function parts.carrier(count)
  return {
    type = "item", name = "angels-catalyst-metal-carrier", amount = count,
    ignored_by_stats = count, ignored_by_productivity = count, affected_by_quality = false,
  }
end

-- Recipe bands need not match the fluid's formula or its item icon.
local function molecule(file)
  return {icon = icons .. "raw/" .. file .. ".png", icon_size = 72}
end
function parts.liquid(file, bands)
  return angelsmods.functions.create_liquid_recipe_icon({molecule(file)}, bands)
end
function parts.gas(file, bands, coproduct)
  return angelsmods.functions.create_gas_recipe_icon({molecule(file), coproduct}, bands)
end

-- These are the old num_N badges, not the numbered machine icon layers.
local function badge(number, size)
  return {
    icon = "__angelsrefininggraphics__/graphics/icons/num_" .. number .. ".png", icon_size = size,
    tint = {r = 0.8, g = 0.8, b = 0.8, a = 0.5}, scale = 0.32, shift = {-12, -12},
  }
end
function parts.numbered_solid(file, size, number, badge_size)
  return {{icon = icons .. file .. ".png", icon_size = size}, badge(number, badge_size)}
end
function parts.numbered_fluid(name, number)
  local base = angelsmods.functions.get_object_icons(name)
  -- get_object_icons can return a shared array or the missing-icon path.
  -- Copy only the donor. The new layer already has its final scale and shift.
  local layers = type(base) == "string" and {{icon = base, icon_size = 32}} or table.deepcopy(base)
  layers[#layers + 1] = badge(number, 32)
  return layers
end

return parts
