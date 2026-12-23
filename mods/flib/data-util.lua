--- Utilities for data stage prototype manipulation.
--- ```lua
--- local flib_data_util = require("__flib__.data-util")
--- ```
--- @class flib_data_util
local flib_data_util = {}

local function retarget_products(def, old_name, new_name, kind)
  local renamed, retained = false, false
  if def.result == old_name and kind ~= "fluid" then def.result, renamed = new_name, true end
  for _, result in ipairs(def.results or {}) do
    if (result.name or result[1]) == old_name then
      if not kind or (result.type or "item") == kind then
        if result.name then result.name = new_name else result[1] = new_name end
        renamed = true
      else
        retained = true
      end
    end
  end
  if renamed and not retained and def.main_product == old_name then def.main_product = new_name end
end

--- Copy a prototype, retargeting its own products but not unrelated byproducts.
--- @param prototype table
--- @param new_name string string
--- @param remove_icon? boolean
--- @param product_type? "item"|"fluid" Limit output substitutions to this namespace.
--- @return table
function flib_data_util.copy_prototype(prototype, new_name, remove_icon, product_type)
  if not prototype.type or not prototype.name then
    error("Недопустимый прототип: у прототипов должны быть свойства name и type.")
  end
  local p = table.deepcopy(prototype)
  p.name = new_name
  if p.minable then retarget_products(p.minable, prototype.name, new_name, product_type) end
  if p.place_result then p.place_result = new_name end
  retarget_products(p, prototype.name, new_name, product_type)
  if remove_icon then
    p.icon = nil
    p.icon_size = nil
    p.icons = nil
    p.dark_background_icon, p.dark_background_icon_size, p.dark_background_icons = nil, nil, nil
  end

  return p
end

local function append_layers(icons, layers, default_size)
  for _, layer in pairs(layers) do
    if type(layer) ~= "table" or type(layer.icon) ~= "string" or layer.icon == "" then return false end
    local size = layer.icon_size or default_size
    if type(size) ~= "number" or size <= 0 then return false end
    local copy = table.deepcopy(layer)
    copy.icon_size = size
    icons[#icons + 1] = copy
  end
  return true
end

--- Copy prototype.icon/icons to a new fully defined icons array, optionally adding new icon layers.
---
--- Returns `nil` if the prototype's icons are incorrectly or incompletely defined.
--- @param prototype table
--- @param new_layers? data.IconData[]
--- @return data.IconData[]|nil
function flib_data_util.create_icons(prototype, new_layers)
  local icons = {}
  local default_size = defines.constant.default_icon_size
  local size = prototype.icon_size or default_size
  if prototype.icons then
    if not append_layers(icons, prototype.icons, size) or not icons[1] then return nil end
  elseif type(prototype.icon) == "string" and prototype.icon ~= "" and type(size) == "number" and size > 0 then
    icons[1] = { icon = prototype.icon, icon_size = size, tint = { r = 1, g = 1, b = 1, a = 1 } }
  else
    return nil
  end
  if new_layers and not append_layers(icons, new_layers, default_size) then return nil end
  return icons
end

local exponent_multipliers = {
  ["q"] = 0.000000000000000000000000000001,
  ["r"] = 0.000000000000000000000000001,
  ["y"] = 0.000000000000000000000001,
  ["z"] = 0.000000000000000000001,
  ["a"] = 0.000000000000000001,
  ["f"] = 0.000000000000001,
  ["p"] = 0.000000000001,
  ["n"] = 0.000000001,
  ["u"] = 0.000001, -- μ is invalid
  ["m"] = 0.001,
  ["c"] = 0.01,
  ["d"] = 0.1,
  [""] = 1,
  ["da"] = 10,
  ["h"] = 100,
  ["k"] = 1000,
  ["M"] = 1000000,
  ["G"] = 1000000000,
  ["T"] = 1000000000000,
  ["P"] = 1000000000000000,
  ["E"] = 1000000000000000000,
  ["Z"] = 1000000000000000000000,
  ["Y"] = 1000000000000000000000000,
  ["R"] = 1000000000000000000000000000,
  ["Q"] = 1000000000000000000000000000000,
}

--- Convert an energy string to base unit value + suffix.
---
--- Returns `nil` if `energy_string` is incorrectly formatted.
--- @param energy_string string
--- @return number?
--- @return string?
function flib_data_util.get_energy_value(energy_string)
  if type(energy_string) == "string" then
    local v, exp, unit = string.match(energy_string, "^([%-+]?%d*%.?%d+)(%a*)([WJ])$")
    if not v then
      v, exp, unit = string.match(energy_string, "^([%-+]?%d*%.?%d+[eE][%-+]?%d+)(%a*)([WJ])$")
    end
    local value = tonumber(v)
    if value and exp and exponent_multipliers[exp] then
      value = value * exponent_multipliers[exp]
      return value, unit
    end
  end
  return nil
end

--- Build a sprite from constituent parts.
--- @param name? string
--- @param position? MapPosition
--- @param filename? string
--- @param size? Vector
--- @param mods? table
--- @return data.Sprite
function flib_data_util.build_sprite(name, position, filename, size, mods)
  --- @type data.Sprite
  local def = {
    type = "sprite",
    name = name,
    filename = filename,
    position = position and { position[1] or position.x, position[2] or position.y },
    size = type(size) == "table" and { size[1] or size.x, size[2] or size.y } or size,
    flags = { "icon" },
  }
  if mods then
    for k, v in pairs(mods) do
      def[k] = type(v) == "table" and table.deepcopy(v) or v
    end
  end
  return def
end

--- Transparent Core image, also used in GUI styles.
flib_data_util.empty_image = "__core__/graphics/empty.png"

--- A black image, for use with tool backgrounds. This image is 1x1.
flib_data_util.black_image = "__flib__/graphics/black.png"

--- A desaturated planner image. Tint this sprite to easily add your own planners.
flib_data_util.planner_base_image = "__flib__/graphics/planner.png"

--- A dark red button tileset. Used for the `flib_tool_button_dark_red` style.
flib_data_util.dark_red_button_tileset = "__flib__/graphics/dark-red-button.png"

return flib_data_util
