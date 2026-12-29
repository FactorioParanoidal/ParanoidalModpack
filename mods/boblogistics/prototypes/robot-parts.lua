local R = require("prototypes.robot-series")
local item = R.item
local function sound(id, volume)
  return { filename = "__base__/sound/item/" .. id .. ".ogg", volume = volume }
end

local base = data.raw.item["flying-robot-frame"]
base.weight = 10000
if settings.startup["bobmods-logistics-flyingrobotframes"].value == true then
  local move = sound("mechanical-inventory-move", 0.7)
  local pick = sound("mechanical-inventory-pickup", 0.8)
  local function icons(tier)
    local path = "__boblogistics__/graphics/icons/flying-robot-frame/flying-robot-frame-icon-"
    return {
      { icon = path .. "baked.png", icon_size = 64, scale = 0.5 },
      { icon = path .. "mask.png", icon_size = 64, scale = 0.5,
        tint = util.get_color_with_alpha(bobmods.lib.standard_tier_colors[tier + 1], 0) },
    }
  end
  base.order, base.subgroup = "j[flying-robot-frame-1]", "bob-robot-parts"
  base.icon, base.icons = nil, icons(1)
  bobmods.lib.recipe.remove_ingredient("flying-robot-frame", "electronic-circuit")

  -- Item group first, then recipes in the same registration. Material
  -- upgrades and battery substitutions do not run until data-updates.
  local frames = {}
  for tier = 2, 4 do
    frames[#frames + 1] = {
      type = "item", name = R.frame(tier), icons = icons(tier), subgroup = "bob-robot-parts",
      order = "j[flying-robot-frame-" .. tier .. "]", stack_size = 50, weight = 10000,
      drop_sound = move, inventory_move_sound = move, pick_sound = pick,
    }
  end
  for tier = 2, 4 do
    frames[#frames + 1] = R.recipe(R.frame(tier), {
      item("electric-engine-unit", 1), item("battery", 2), item("steel-plate", 1),
    }, 20, true)
  end
  data:extend(frames)

  local function research(tier, previous, pack)
    local inputs = { { "automation-science-pack", 1 }, { "logistic-science-pack", 1 }, { "chemical-science-pack", 1 } }
    -- Utility precedes production in the tree, not in the ingredient list.
    if tier == 4 then inputs[#inputs + 1] = { "production-science-pack", 1 } end
    if tier >= 3 then inputs[#inputs + 1] = { "utility-science-pack", 1 } end
    return {
      type = "technology", name = "bob-robotics-" .. tier,
      icon = "__base__/graphics/technology/robotics.png", icon_size = 256,
      effects = { { type = "unlock-recipe", recipe = R.frame(tier) } },
      prerequisites = { previous, pack }, unit = { count = 150, ingredients = inputs, time = 30 },
    }
  end
  data:extend({
    research(2, "robotics", "chemical-science-pack"),
    research(3, "bob-robotics-2", "utility-science-pack"),
    research(4, "bob-robotics-3", "production-science-pack"),
  })
end

if settings.startup["bobmods-logistics-robotparts"].value == true then
  local tool_move, tool_pick = sound("inserter-inventory-move", 0.8), sound("inserter-inventory-pickup", 0.8)
  local brain_move, brain_pick = sound("electric-small-inventory-move", 1), sound("electric-small-inventory-pickup", 0.7)
  local products = {}
  local function part(name, icon, order, move, pick)
    products[#products + 1] = {
      type = "item", name = name, icon = "__boblogistics__/graphics/icons/" .. icon .. ".png", icon_size = 32,
      subgroup = "bob-robot-parts", order = "r[" .. order .. "]", stack_size = 100, weight = 5000,
      drop_sound = move, inventory_move_sound = move, pick_sound = pick,
    }
  end
  for tier = 1, 4 do
    local name = R.brain(tier)
    part(name, tier == 1 and "robot-brain" or "robot-brain-" .. tier, "bob-robot-brain-" .. tier, brain_move, brain_pick)
  end
  -- Parts use the opposite family order from the finished robots.
  local tools = { "construction", "logistic" }
  for _, kind in ipairs(tools) do
    local icon = "robot-tool-" .. kind
    for tier = 1, 4 do part(R.tool(kind, tier), icon, icon .. "-" .. tier, tool_move, tool_pick) end
  end
  data:extend(products)

  local recipes = {
    R.recipe(R.brain(1), { item("electronic-circuit", 4) }, 5, true),
    R.recipe(R.brain(2), { item("electronic-circuit", 2), item("advanced-circuit", 2) }, 10, true),
    R.recipe(R.brain(3), { item("advanced-circuit", 2), item("processing-unit", 2) }, 15, true),
    R.recipe(R.brain(4), { item("processing-unit", 4) }, 20, true),
  }
  for _, kind in ipairs(tools) do
    for tier = 1, 4 do recipes[#recipes + 1] = R.recipe(R.tool(kind, tier), {}, tier, true) end
  end
  data:extend(recipes)
end
