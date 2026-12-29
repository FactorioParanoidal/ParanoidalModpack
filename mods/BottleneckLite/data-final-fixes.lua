if not settings.startup["bnl-enable"].value then
  return
end

local flib_bounding_box = require("__flib__.bounding-box")

local additional_vertical_offset = 0.1

local horizontal_position = 0.3

local ignored_entities = {
  -- Mining Drones
  ["mining-depot"] = true,
  -- Space Exploration
  ["se-core-miner"] = true,
  ["se-rocket-launch-pad-silo"] = true,
  -- Transport Drones
  ["buffer-depot"] = true,
  ["fluid-depot"] = true,
  ["fuel-depot"] = true,
  ["request-depot"] = true,
  ["supply-depot"] = true,
}

local sizes = {
  tiny = 0.075,
  small = 0.15,
  medium = 0.2,
  large = 0.25,
  huge = 0.5,
}

--- @type table<string, Color>
local status_colors = {}
for name, spec in pairs(settings.startup) do
  local key = string.match(name, "^bnl%-color%-(.-)$")
  if key then
    status_colors[key] = util.premul_color(spec.value --[[@as Color]])
  end
end

local enable_glow = settings.startup["bnl-glow"].value --[[@as boolean]]
local size = sizes[settings.startup["bnl-indicator-size"].value] --[[@as double]]

local function indicator_positions(box)
  box = flib_bounding_box.ensure_explicit(box)
  local lt, rb = box.left_top, box.right_bottom
  local h = type(rb) == "table" and rawget(rb, "x")
  -- Rotating a centred square preserves its corners. Keep the two pairs independently mutable.
  if type(h) == "number" and h > 0 and h + h < math.huge and rawget(rb, "y") == h
    and type(lt) == "table" and rawget(lt, "x") == -h and rawget(lt, "y") == -h then
    local x = -h + (h + h) * horizontal_position
    local y = h - size - additional_vertical_offset
    return { x = x, y = y }, { x = x, y = y }
  end

  local function at(bounds)
    return {
      x = bounds.left_top.x + flib_bounding_box.width(bounds) * horizontal_position,
      y = bounds.right_bottom.y - size - additional_vertical_offset,
    }
  end
  return at(box), at(flib_bounding_box.rotate(box))
end

local function with_indicator(source, north_south, east_west)
  -- A variant, an opted-out machine and a flipped drill can all reference
  -- the same graphics set or list. Detach just the two tables we modify.
  local graphics_set, working_visualisations = {}, {}
  for key, value in pairs(source) do graphics_set[key] = value end
  local existing = source.working_visualisations
  if existing then
    for i, visual in ipairs(existing) do working_visualisations[i] = visual end
  end
  graphics_set.status_colors = status_colors
  graphics_set.working_visualisations = working_visualisations
  working_visualisations[#working_visualisations + 1] = {
    always_draw = true,
    apply_tint = "status",
    render_layer = "light-effect",
    animation = {
      filename = "__BottleneckLite__/graphics/solid.png",
      flags = { "icon" },
      size = 64,
      scale = size,
      line_length = 1,
      frame_count = 1,
      animation_speed = 1,
      draw_as_glow = enable_glow,
    },
    north_position = north_south,
    east_position = east_west,
    south_position = north_south,
    west_position = east_west,
  }
  return graphics_set
end

local fields = { "graphics_set", "graphics_set_flipped", "wet_mining_graphics_set", "wet_mining_graphics_set_flipped" }

local function add_indicators(prototype, count)
  if prototype.bottleneck_ignore then
    prototype.bottleneck_ignore = nil --- @diagnostic disable-line:inject-field
    return
  end
  local box = prototype.selection_box or prototype.collision_box
  if not box then return end

  -- The box is shared by all variants, but later mods can edit each pair.
  local north, east
  for i = 1, count do
    local field = fields[i]
    local source = prototype[field]
    if source then
      if not north then
        north, east = indicator_positions(box)
      else
        north, east = { x = north.x, y = north.y }, { x = east.x, y = east.y }
      end
      prototype[field] = with_indicator(source, north, east)
    end
  end
end

for _, kind in ipairs({ "assembling-machine", "furnace", "rocket-silo" }) do
  for name, crafter in pairs(data.raw[kind]) do
    if not ignored_entities[name] then add_indicators(crafter, 2) end
  end
end

if settings.startup["bnl-include-mining-drills"].value then
  for name, drill in pairs(data.raw["mining-drill"]) do
    if not ignored_entities[name] then add_indicators(drill, #fields) end
  end
end
