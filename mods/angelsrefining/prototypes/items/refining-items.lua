local graphics = require("__angelsrefininggraphics__/ore-graphics")
local root = "__angelsrefininggraphics__/graphics/icons/"
local prototypes = {}

local function item(id, group, order, icon)
  local entry = {
    type = "item", name = "angels-" .. id, icon = root .. (icon or id) .. ".png", icon_size = 32,
    subgroup = "angels-" .. group, order = order, stack_size = 200,
  }
  prototypes[#prototypes + 1] = entry
  return entry
end

local function color(rgb)
  return {r = rgb[1] / 255, g = rgb[2] / 255, b = rgb[3] / 255}
end

local function fluid(id, layers, base, order, flow)
  prototypes[#prototypes + 1] = {
    type = "fluid", name = "angels-" .. id,
    icons = angelsmods.functions.create_viscous_liquid_fluid_icon(nil, layers),
    subgroup = order and "angels-ore-sorting-fluid" or "angels-fluids-refining", order = order,
    default_temperature = 0, max_temperature = 0, heat_capacity = "1kJ",
    base_color = color(base), flow_color = color(flow or base),
  }
end

-- Keep the registration order: ores 8 and 9 have their own intermediate
-- products and flat icon paths, interleaved with the four main stages.
local function stage(suffix, group)
  for i = 1, 6 do
    local ore = "angels-ore" .. i
    local name = ore .. "-" .. suffix
    -- The crushed family shares the ore1 order suffix, not its icon.
    local order_name = suffix == "crushed" and "angels-ore1-crushed" or name
    local entry = item("ore" .. i .. "-" .. suffix, "ore-processing-" .. group,
      string.char(96 + i) .. "[" .. order_name .. "]", ore .. "/" .. name)
    if suffix == "crushed" then entry.pictures = graphics.ground_pictures(i, true) end
  end
end

local function intermediate(id, group, order)
  item(id, "ore-processing-" .. group, order, "angels-" .. id)
end

stage("crushed", "a")
intermediate("ore8-crushed", "a", "g")
intermediate("ore8-powder", "b", "h")
intermediate("ore9-crushed", "a", "i")
intermediate("ore9-powder", "b", "j")

stage("chunk", "b")
fluid("ore8-sludge", {{104,112,113}, {104,112,113}, {133,196,60}, {133,196,60}}, {132,176,11})
intermediate("ore8-dust", "c", "g")
fluid("ore9-sludge", {{95,106,90}, {95,106,90}, {254,110,22,0.8}, {254,110,22,0.8}}, {254,110,22})
intermediate("ore9-dust", "c", "h")

stage("crystal", "c")
fluid("ore8-solution", {{104,112,113}, nil, {133,196,60}}, {132,176,11})
fluid("ore8-anode-sludge", {{104,112,113}, {104,112,113}, {133,196,60,0.7}, {165,93,51}}, {132,116,11})
fluid("ore8-slime", {{133,196,60}, nil, {113,224,28,0.9}}, {133,224,28})
intermediate("ore8-crystal", "d", "g")
fluid("ore9-solution", {{95,106,90}, nil, {254,110,22,0.8}}, {254,110,22})
fluid("ore9-anode-sludge", {{95,106,90}, {95,106,90}, {254,110,22,0.7}, {165,93,51}}, {186,110,22})
fluid("ore9-slime", {{254,110,22}, nil, {252,103,5,0.9}}, {252,103,5})
intermediate("ore9-crystal", "d", "g")

stage("pure", "d")
for i, shade in ipairs({"blue", "purple", "yellow", "lightgreen", "cyan", "red"}) do
  item("geode-" .. shade, "geode-processing-1", string.char(96 + i))
end
item("crystal-dust", "geode-processing-1", "g")
item("stone-crushed", "slag-processing-1", "b").pictures = graphics.ground_pictures("stone", true)
item("milling-drum", "powderizer", "z[milling-drum]-a[new]")
item("milling-drum-lubricated", "powderizer", "z[milling-drum]-b[lubricated]")
item("slag", "slag-processing-1", "a")
fluid("slag-slurry", {{140,73,29}}, {140,73,29}, "a[slag]-b[stone]")
fluid("mineral-sludge", {{230,116,17}, {135,71,28}}, {135,71,28}, "b[mineral]")

item("filter-frame", "processing-crafting", "b[filter]-a[frame]")
item("filter-coal", "processing-crafting", "b[filter]-b[coal]")
item("filter-ceramic", "processing-crafting", "b[filter]-c[ceramic]-a[new]")
item("filter-ceramic-used", "processing-crafting", "b[filter]-c[ceramic]-b[used]")
fluid("crystal-slurry", {{105,237,38}, {211,255,52}, {100,255,0}, {147,207,47}}, {147,207,47}, "c[crystal]-a", {100,255,0})
fluid("crystal-seedling", {{105,237,38}, nil, {100,255,0}}, {105,237,38}, "c[crystal]-b", {100,255,0})
for i, shade in ipairs({"brown", "green", "orange"}) do
  item("catalysator-" .. shade, "processing-crafting", "a[catalysator]-" .. string.char(96 + i) .. "[" .. shade .. "]")
end
item("void", "processing-crafting").hidden = true

-- Nuggets are registered first, but pebbles sort before them.
local function metal(id, order)
  item(id, "ore-processing-t0", order .. "[angels-" .. id .. "]")
end
metal("iron-nugget", "b")
metal("iron-pebbles", "a")
metal("iron-slag", "c")
metal("copper-nugget", "e")
metal("copper-pebbles", "d")
metal("copper-slag", "f")

data:extend(prototypes)
