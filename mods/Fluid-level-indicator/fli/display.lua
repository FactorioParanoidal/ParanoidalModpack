-- A whole display is attached to one entity. Do not mix parts from different
-- surfaces or reuse a cached reading after a render object has disappeared.
local display = {}
local font = settings.startup["font-picker"].value
local sprites = font == "sprite"
local offsets = {-0.29, -0.12, 0.1, 0.28}
local initial = {"flinumber ", "flinumber ", "flinumber0", "flinumberpc"}
local numbers = {}
for i = 0, 100 do
  local text = tostring(i)
  if sprites then
    local padded = ("   " .. text):sub(-3)
    numbers[i] = {"flinumber" .. padded:sub(1, 1),
      "flinumber" .. padded:sub(2, 2), "flinumber" .. padded:sub(3, 3)}
  else
    numbers[i] = text .. "%"
  end
end

-- All three modes use the same gradient, indexed by integer distance (0..100).
-- LuaRenderObject takes a Color value; never mutate these tables after creation.
local palette = {}
local function color(percent, mode)
  local distance = mode == 2 and math.abs(50 - percent) * 2
    or mode == 3 and percent or 100 - percent
  local tint = palette[distance]
  if not tint then
    tint = {r = 0.8 * math.min(1, distance / 50), g = 0.8 * math.min(1, (100 - distance) / 50), b = 0, a = 1}
    palette[distance] = tint
  end
  return tint
end

function display.clear(node)
  if node.parts then
    for _, object in pairs(node.parts) do
      if object.valid then object.destroy() end
    end
  end
  node.parts, node.shown, node.surface = nil, nil, nil
end

local function rebuild(node, entity)
  display.clear(node)
  local parts = {}
  node.parts, node.surface = parts, entity.surface_index
  local surface = entity.surface
  if sprites then
    for i, x in ipairs(offsets) do
      parts[i] = rendering.draw_sprite{
        sprite = initial[i], surface = surface,
        target = {entity = entity, offset = {x, -0.06}}, x_scale = 0.05, y_scale = 0.05,
      }
    end
  else
    local regular = font == "default"
    parts[1] = rendering.draw_text{
      text = "0%", surface = surface, color = {1, 0, 0},
      target = {entity = entity, offset = regular and {0, -0.34} or {0.03, -0.32}},
      font = font, scale = regular and 0.90 or 1, alignment = "center", vertical_alignment = "top",
    }
  end
  return parts
end

function display.update(node, entity, mode)
  local parts = node.parts
  if not (parts and node.surface == entity.surface_index and parts[1] and parts[1].valid
    and (not sprites or (parts[2] and parts[2].valid and parts[3] and parts[3].valid and parts[4] and parts[4].valid))) then
    parts = rebuild(node, entity)
  end
  -- A storage tank has one fluid storage. Its live capacity already includes quality.
  local amount = entity.get_fluid_count()
  local capacity = amount > 0 and entity.get_fluid_capacity(1) or 0
  local percent = capacity > 0 and math.min(100, math.floor(100 * amount / capacity + 0.5)) or 0
  local key = mode * 101 + percent
  if node.shown == key then return end
  local number, tint = numbers[percent], color(percent, mode)
  if sprites then
    for i = 1, 3 do parts[i].sprite = number[i] end
    for i = 1, 4 do parts[i].color = tint end
  else
    parts[1].text, parts[1].color = number, tint
  end
  node.shown = key
end

return display
