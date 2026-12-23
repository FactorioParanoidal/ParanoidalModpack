-- Only furnace IV has the extra south inlet. Keep the donor's output at
-- (2, -2) and do not duplicate a connection already installed by another mod.
local entity = data.raw["assembling-machine"]["angels-induction-furnace-4"]
if not entity then return end
local boxes = entity.fluid_boxes or {}
for _, box in ipairs(boxes) do
  for _, port in ipairs(box.pipe_connections or {}) do
    local p = port.position
    if p and (p[1] or p.x) == -2 and (p[2] or p.y) == 2 and port.direction == defines.direction.south then
      return
    end
  end
end
local extended = {}
for k, box in pairs(boxes) do extended[k] = box end
extended[#extended + 1] = {
  production_type = "input", pipe_covers = pipecoverspictures(), volume = 1000,
  pipe_connections = { { flow_direction = "input", position = { -2, 2 }, direction = defines.direction.south } },
}
entity.fluid_boxes = extended

local path = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-pipe-"
local function picture(direction, connected, flipped)
  local prefix = path .. (connected and "connected-" or "capped-") .. direction
  local suffix = flipped and "-flipped" or ""
  return { layers = {
    util.sprite_load(prefix .. suffix, { priority = "high", scale = 0.5 }),
    util.sprite_load(prefix .. "-shadow" .. suffix, { priority = "high", scale = 0.5, draw_as_shadow = true }),
  } }
end

local function pipe_view(secondary, flipped)
  local first, second
  if secondary then
    first, second = "north", flipped and "east" or "west"
  elseif flipped then
    first, second = "south", "west"
  else
    first, second = "east", "south"
  end
  local function animation(vertical)
    local first_connected = (secondary or flipped) == vertical
    local layers = { picture(first, first_connected, flipped), picture(second, not first_connected, flipped) }
    if not secondary then
      if not vertical then
        layers[3] = angelsmods.functions.get_horizontal_pipe_shadow({ -2, flipped and 2 or -2 })
      elseif not flipped then
        layers[3] = angelsmods.functions.get_vertical_pipe_shadow({ 2, -2 })
      end
    end
    return { layers = layers }
  end
  local north, east = animation(true), animation(false)
  return {
    always_draw = true, secondary_draw_order = secondary and -1 or nil,
    north_animation = north, south_animation = table.deepcopy(north),
    east_animation = east, west_animation = table.deepcopy(east),
  }
end

-- A skin can insert a badge before the pipes or supply a completely different
-- graphics set. Identify Angel's pipe layers by their sheet, never by position.
local function update_view(field, flipped)
  local set = entity[field]
  if not (set and set.working_visualisations) then return end
  local primary, secondary
  for index, view in ipairs(set.working_visualisations) do
    local north = view.north_animation
    local pipe = north and north.layers and north.layers[1]
    local layer = pipe and pipe.layers and pipe.layers[1]
    local file = layer and layer.filename
    if file and file:sub(1, #path) == path then
      if view.secondary_draw_order == -1 then secondary = index else primary = index end
    end
  end
  if not (primary and secondary) then return end
  local copy, views = {}, {}
  for k, v in pairs(set) do copy[k] = v end
  for k, v in pairs(set.working_visualisations) do views[k] = v end
  views[primary], views[secondary] = pipe_view(false, flipped), pipe_view(true, flipped)
  copy.working_visualisations = views
  entity[field] = copy
end
update_view("graphics_set", false)
update_view("graphics_set_flipped", true)
