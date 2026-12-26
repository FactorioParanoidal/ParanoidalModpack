-- Declare the four mixers directly in the 2.1 format. Each owns its artwork,
-- connectors and fluid boxes; the later Paranoidal skin can replace them freely.
local induction_icons = "__reskins-angels__/graphics/icons/smelting/induction-furnace/induction-furnace-icon-"
local function icons(tier, colour)
  return {
    { icon = induction_icons .. "base-normal-baked.png", icon_size = 64 },
    { icon = induction_icons .. "mask-normal-baked.png", icon_size = 64, tint = util.color(colour) },
    {
      icon = "__angelsextended-remelting-fixed__/graphics/icons/num_" .. tier .. ".png",
      tint = { r = 0.8, g = 0.8, b = 0.8, a = 0.5 }, scale = 0.32, shift = { -12, -12 },
    },
  }
end

local function port(flow, x)
  local input = flow == "input"
  return {
    -- Standalone recipes consume up to several hundred units per craft, e.g.
    -- 480 molten iron in steel II. Match the pack's induction buffer.
    volume = 1000, production_type = flow, pipe_covers = pipecoverspictures(),
    pipe_connections = { {
      flow_direction = flow, position = { x, input and 2 or -2 },
      direction = input and defines.direction.south or defines.direction.north,
    } },
  }
end

local function suffix(tier) return tier == 1 and "" or "-" .. tier end
return function(tier, spec)
  local name = "alloy-mixer" .. suffix(tier)
  local furnace = data.raw["assembling-machine"]["angels-induction-furnace" .. suffix(tier)]
  local ingredients = {}
  if tier > 1 then
    ingredients[1] = { type = "item", name = "alloy-mixer" .. suffix(tier - 1), amount = 1 }
  end
  for _, row in ipairs(spec.bill) do
    ingredients[#ingredients + 1] = { type = "item", name = row[1], amount = row[2] }
  end
  local layers = icons(tier, spec.tint)
  data:extend({
    {
      type = "item", name = name, place_result = name, stack_size = 10,
      icons = layers, icon_size = 64, subgroup = "aragas-molten-alloy-mixer",
      order = spec.order .. "[" .. name .. "]",
    },
    {
      type = "recipe", name = name, energy_required = 5, enabled = false,
      ingredients = ingredients, results = { { type = "item", name = name, amount = 1 } },
    },
    {
      type = "assembling-machine", name = name, icons = table.deepcopy(layers), icon_size = 64,
      flags = { "placeable-neutral", "player-creation" }, minable = { mining_time = 1, result = name },
      fast_replaceable_group = "alloy-mixer", max_health = 300,
      corpse = "big-remnants", dying_explosion = "medium-explosion",
      collision_box = { { -2.4, -2.4 }, { 2.4, 2.4 } }, selection_box = { { -2.5, -2.5 }, { 2.5, 2.5 } },
      drawing_box_vertical_extension = 0.5,
      module_slots = 2, allowed_effects = { "consumption", "speed", "productivity", "pollution" },
      crafting_categories = { "molten-alloy-mixing" }, crafting_speed = spec.speed,
      energy_source = {
        type = "electric", usage_priority = "secondary-input",
        emissions_per_minute = { pollution = spec.pollution },
      },
      energy_usage = spec.power, ingredient_count = tier * 2,
      graphics_set = table.deepcopy(furnace.graphics_set), use_mirroring = true,
      impact_category = "metal",
      working_sound = {
        sound = { filename = "__angelssmeltinggraphics__/sound/induction-furnace.ogg", volume = 0.45, audible_distance_modifier = 0.5 },
        idle_sound = { filename = "__base__/sound/idle1.ogg", volume = 0.6, audible_distance_modifier = 0.5 },
      },
      -- Order matters for recipes with up to three distinct input fluids.
      fluid_boxes = { port("input", 2), port("input", 0), port("input", -2), port("output", 0) },
    },
  })
end
