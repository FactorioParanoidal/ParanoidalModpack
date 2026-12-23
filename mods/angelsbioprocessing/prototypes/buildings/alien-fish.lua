local simulations = require("prototypes.factoriopedia-simulations")
local register = require("prototypes.buildings.nauvis-placement")
local species = require("prototypes.fish-families")

-- Four disjoint tile classes. Unary '+' does not invert parity; use the
-- complement of the odd mask, including on the negative half of the map.
local x, y = "(abs(floor(x)) % 2)", "(abs(floor(y)) % 2)"
local function chance(odd_x, odd_y)
  local xx = odd_x and x or "(1 - " .. x .. ")"
  local yy = odd_y and y or "(1 - " .. y .. ")"
  return xx .. " * " .. yy .. " * 0.01"
end

local entities = {}
for i = 2, #species do
  local row = species[i]
  register(row.entity)
  local order = "x" .. species[i - 1].order
  entities[#entities + 1] = {
    type = "fish", name = row.entity, icon = row.icon, icon_size = row.size,
    flags = {"placeable-neutral", "not-on-map"},
    minable = {mining_time = 1, result = row.item, count = 5},
    factoriopedia_simulation = simulations["factoriopedia_angels_alien_fish_" .. row.id],
    max_health = 20, subgroup = "creatures", order = order,
    collision_box = {{-0.75, -0.75}, {0.75, 0.75}}, selection_box = {{-0.5, -0.5}, {0.5, 0.5}},
    pictures = {{
      filename = "__angelsbioprocessinggraphics__/graphics/entity/aliens/fish-" .. row.id .. ".png",
      priority = "extra-high", width = 64, height = 64, scale = 0.5,
    }},
    autoplace = {order = order, probability_expression = chance(row.id ~= 2, row.id ~= 3)},
    protected_from_tile_building = false,
  }
end
data:extend(entities)
local base = data.raw.fish.fish
if base and base.autoplace then
  local placement = table.deepcopy(base.autoplace)
  placement.probability_expression = chance(false, false)
  base.autoplace = placement
end
