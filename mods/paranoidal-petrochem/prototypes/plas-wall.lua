local pixel = util.by_pixel
local function sprite(file, shadow, width, height, x, y)
  local root = shadow and "__base__/graphics/entity/wall/wall-" or "__paranoidal-petrochem__/graphics/plastic-wall/hr-wall-"
  return {
    filename = root .. file .. (shadow and "-shadow.png" or ".png"),
    priority = "extra-high", width = width, height = height,
    shift = pixel(x, y), scale = 0.5, draw_as_shadow = shadow or nil,
  }
end

-- Only the foreground has multiple frames. Base provides one repeated shadow.
local function section(file, count, height, dy, shadow_width, shadow_height, sx, sy)
  local face = sprite(file, false, 64, height, 0, dy)
  face.variation_count, face.line_length = count, count
  local shadow = sprite(file, true, shadow_width, shadow_height, sx, sy)
  shadow.repeat_count = count
  return {layers = {face, shadow}}
end

local function patch(file, width, height, dy, shadow_width, shadow_height, sx, sy)
  return {sheets = {
    sprite(file, false, width, height, 0, dy),
    sprite(file, true, shadow_width, shadow_height, sx, sy),
  }}
end

local filling = sprite("filling", false, 48, 56, 0, -1)
filling.variation_count, filling.line_length = 8, 8
-- Copy the donor graph once, omitting only the pictures we replace below.
-- Other fields can share subtrees (even with pictures); don't detach them
-- from the live donor or copy each field with a separate lookup table.
local function inherit_wall(source)
  local copies = {}
  local function copy(value)
    if type(value) ~= "table" then return value end
    if copies[value] then return copies[value] end
    local result = {}
    copies[value] = result
    for key, child in pairs(value) do
      if value ~= source or key ~= "pictures" then result[copy(key)] = copy(child) end
    end
    return setmetatable(result, getmetatable(value))
  end
  return copy(source)
end
local wall = inherit_wall(data.raw.wall["stone-wall"])
wall.name = "plaswall"
wall.minable.result = wall.name
wall.max_health = 750
wall.pictures = {
  single = section("single", 2, 86, -5, 98, 60, 10, 17),
  straight_vertical = section("vertical", 5, 134, 8, 98, 110, 10, 29),
  straight_horizontal = section("horizontal", 6, 92, -2, 124, 68, 14, 15),
  corner_right_down = section("corner-right", 2, 128, 7, 124, 120, 17, 28),
  corner_left_down = section("corner-left", 2, 134, 7, 102, 120, 9, 28),
  t_up = section("t", 4, 134, 7, 124, 120, 14, 28),
  ending_right = section("ending-right", 2, 92, -3, 124, 68, 17, 15),
  ending_left = section("ending-left", 2, 92, -3, 102, 68, 9, 15),
  filling = filling,
  water_connection_patch = patch("patch", 116, 128, -2, 144, 100, 9, 15),
  gate_connection_patch = patch("gate", 82, 108, -7, 130, 78, 14, 18),
}
local item = table.deepcopy(data.raw.item["stone-wall"])
item.name, item.place_result = wall.name, wall.name
item.order = "a[stone-wall]-b[plastic-wall]"

data:extend({wall, item, {
  type = "recipe", name = wall.name, enabled = false,
  ingredients = {{type = "item", name = "plastic-bar", amount = 3}, {type = "item", name = "stone-brick", amount = 2}},
  results = {{type = "item", name = item.name, amount = 1}},
}})
angelsmods.functions.OV.add_unlock("plastics", wall.name)
