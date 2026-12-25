local startup = settings.startup
if not (startup["bobmods-power-steam"].value or startup["bobmods-power-nuclear"].value
    or startup["bobmods-power-heatsources"].value) then return end

local series = require("prototypes.heat-series")
local base = data.raw["heat-pipe"]["heat-pipe"]
local science = {"automation-science-pack", "logistic-science-pack", "chemical-science-pack",
  "production-science-pack", "utility-science-pack"}
local function bill()
  return {{type = "item", name = "steel-plate", amount = 5}, {type = "item", name = "copper-plate", amount = 10}}
end
local function sound(id)
  return {filename = "__base__/sound/item/metal-small-" .. id .. ".ogg", volume = 0.8}
end
local function pictures(tier)
  return make_heat_pipe_pictures("__bobpower__/graphics/heat-pipe-" .. tier .. "/", "heat-pipe", {
    single = {name = "straight-vertical-single", ommit_number = true},
    straight_vertical = {variations = 6}, straight_horizontal = {variations = 6},
    corner_right_up = {name = "corner-up-right", variations = 6},
    corner_left_up = {name = "corner-up-left", variations = 6},
    corner_right_down = {name = "corner-down-right", variations = 6},
    corner_left_down = {name = "corner-down-left", variations = 6},
    t_up = {}, t_down = {}, t_right = {}, t_left = {}, cross = {name = "t"},
    ending_up = {}, ending_down = {}, ending_right = {}, ending_left = {},
  })
end
local function research(tier, spec)
  local ingredients = {}
  for i = 1, tier + 1 do ingredients[i] = {science[i], 1} end
  local parents = tier == 1 and {"logistic-science-pack", "steel-processing"}
    or {"bob-heat-pipe-" .. (tier - 1), science[tier + 1]}
  return {
    type = "technology", name = "bob-heat-pipe-" .. tier,
    icon = "__bobpower__/graphics/icons/technology/heat-pipe.png", icon_size = 256,
    prerequisites = parents, effects = {{type = "unlock-recipe", recipe = spec.name}},
    unit = {time = 30, count = spec.count, ingredients = ingredients}, order = "[heat-pipe]-" .. spec.order,
  }
end

local base_item = data.raw.item[base.name]
base_item.order, base_item.weight = "f[nuclear-energy]-c[heat-pipe-1]", 10000
base.heat_buffer = table.deepcopy(base.heat_buffer)
bobmods.lib.recipe.set_ingredients(base.name, bill())
local items, recipes, pipes, technologies = {}, {}, {}, {}
for tier, spec in ipairs(series) do
  local name = spec.name
  local pipe = tier == 1 and base or table.deepcopy(base)
  pipe.fast_replaceable_group = "heat-pipe"
  -- Explicit end of chain: the base already points to tier 2 when copied.
  pipe.next_upgrade = series[tier + 1] and series[tier + 1].name or nil
  pipe.localised_description = {"entity-description.bob-heat-pipe", tostring(spec.max)}
  local buffer = pipe.heat_buffer
  buffer.max_transfer, buffer.max_temperature, buffer.minimum_glow_temperature = spec.transfer, spec.max, spec.glow
  if tier > 1 then
    local icon = "__bobpower__/graphics/icons/heat-pipe-" .. tier .. ".png"
    items[#items + 1] = {
      type = "item", name = name, icon = icon, subgroup = "energy", place_result = name,
      order = "f[nuclear-energy]-c[heat-pipe-" .. tier .. "]", stack_size = 50, weight = 10000,
      drop_sound = sound("inventory-move"), inventory_move_sound = sound("inventory-move"), pick_sound = sound("inventory-pickup"),
    }
    recipes[#recipes + 1] = {
      type = "recipe", name = name, energy_required = 1, enabled = false,
      ingredients = bill(), results = {{type = "item", name = name, amount = 1}},
    }
    pipe.name, pipe.icon, pipe.icons, pipe.max_health = name, icon, nil, spec.hp
    pipe.minable = {mining_time = 0.1, result = name}
    pipe.connection_sprites = pictures(tier)
    pipes[#pipes + 1] = pipe
  end
  technologies[tier] = research(tier, spec)
end
for _, group in ipairs({items, recipes, pipes, technologies}) do data:extend(group) end
