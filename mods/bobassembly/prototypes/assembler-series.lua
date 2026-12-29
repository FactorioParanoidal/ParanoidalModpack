-- Each call publishes one complete tier. A compact assembler uses a single
-- offset input, its own connector and mask geometry, even on the same sheet.
local pipes = require("__base__.prototypes.entity.assembler-pictures")
local root = "__bobassembly__/graphics/entity/assembling-machine/assembling-machine-"
local models = {
  { height = 226, y = 2, shadow_width = 190, shadow_height = 165, dx = 8.5, dy = 5 },
  { height = 218, y = 4, shadow_width = 196, shadow_height = 163, dx = 12, dy = 4.75 },
  { height = 237, y = -0.75, shadow_width = 260, shadow_height = 162, dx = 28, dy = 4 },
}
local science = { "automation-science-pack", "logistic-science-pack", "chemical-science-pack",
  "production-science-pack", "utility-science-pack", "space-science-pack" }
local M = {}

function M.mask(tint, frames, compact)
  return {
    filename = root .. "mask.png", priority = "high", width = 214, height = 237,
    repeat_count = frames, scale = compact and 1 / 3 or 0.5, tint = tint,
    shift = not compact and util.by_pixel(0, -0.75) or nil,
  }
end

local function graphics(model, tint, compact)
  local sheet = models[model]
  local scale = compact and 1 / 3 or 0.5
  local y, dx, dy = sheet.y, sheet.dx, sheet.dy
  if compact then y, dx, dy = y * 2 / 3, dx * 2 / 3, dy * 2 / 3 end
  return { animation = { layers = {
    {
      filename = root .. model .. ".png", priority = "high", width = 214, height = sheet.height,
      frame_count = 32, line_length = 8, shift = util.by_pixel(0, y), scale = scale,
    },
    M.mask(tint, 32, compact),
    {
      filename = root .. model .. "-shadow.png", priority = "high",
      width = sheet.shadow_width, height = sheet.shadow_height,
      frame_count = model == 1 and 1 or 32, line_length = model == 1 and 1 or 8,
      repeat_count = model == 1 and 32 or nil, draw_as_shadow = true,
      shift = util.by_pixel(dx, dy), scale = scale,
    },
  } } }
end

local function port(flow, picture, direction, x, y)
  return {
    production_type = flow, pipe_picture = table.deepcopy(picture), pipe_covers = pipecoverspictures(),
    pipe_connections = { { flow_direction = flow, direction = direction, position = { x, y } } },
    volume = 1000, secondary_draw_orders = { north = -1 },
  }
end
local function fluid_boxes(model, compact)
  if compact then return { port("input", pipes.assembler3pipepictures, defines.direction.north, 0.5, -0.5) } end
  local picture = model == 2 and pipes.assembler2pipepictures or pipes.assembler3pipepictures
  return {
    port("input", picture, defines.direction.north, 0, -1),
    port("output", picture, defines.direction.south, 0, 1),
  }
end

local function sound(path, volume)
  return { filename = "__base__/sound/" .. path .. ".ogg", volume = volume }
end
local function module_icons(compact, slots)
  if not compact and slots == 4 then return end
  return { {
    inventory_index = defines.inventory.crafter_modules,
    shift = { 0, compact and (slots == 2 and 0.5 or 0.7) or 0.8 },
    scale = compact and 0.4 or nil,
    multi_row_initial_height_modifier = -0.3,
    max_icons_per_row = slots > 2 and (compact and slots / 2 or 3) or nil,
  } }
end

function M.item(name, amount) return { type = "item", name = name, amount = amount } end

function M.add(spec)
  local compact, tier = spec.compact, spec.tier
  local stem = compact and "electronics-machine-" or "assembling-machine-"
  local name = "bob-" .. stem .. tier
  local icon = "__bobassembly__/graphics/icons/" .. stem .. tier .. ".png"
  local next_tier = tier < (compact and 3 or 6) and "bob-" .. stem .. (tier + 1) or nil
  local sound_stem = "assembling-machine-t" .. spec.sound .. "-"
  local ingredients = {}
  for i = 1, spec.packs do ingredients[i] = { science[i], 1 } end
  local connector = circuit_connector_definitions["assembling-machine"]
  if compact then connector = spec.connector() end
  data:extend({
    {
      type = "item", name = name, icon = icon, icon_size = 32, subgroup = "bob-assembly-machine",
      order = compact and ("d[" .. stem .. tier .. "]") or ("c[" .. name .. "]"),
      place_result = name, stack_size = 50,
      drop_sound = sound("item/mechanical-inventory-move", 0.7),
      inventory_move_sound = sound("item/mechanical-inventory-move", 0.7),
      pick_sound = sound("item/mechanical-inventory-pickup", 0.8),
      weight = compact and 10000 or 20000,
    },
    {
      type = "assembling-machine", name = name, icon = icon, icon_size = 32,
      flags = { "placeable-neutral", "placeable-player", "player-creation" },
      minable = { mining_time = 0.5, result = name }, max_health = spec.health,
      circuit_wire_max_distance = assembling_machine_circuit_wire_max_distance, circuit_connector = connector,
      corpse = compact and "medium-remnants" or "big-remnants", dying_explosion = "medium-explosion",
      resistances = { { type = "fire", percent = 70 } },
      fluid_boxes = fluid_boxes(spec.model, compact), fluid_boxes_off_when_no_fluid_recipe = true,
      use_mirroring = compact or nil,
      collision_box = compact and { { -0.7, -0.7 }, { 0.7, 0.7 } } or { { -1.2, -1.2 }, { 1.2, 1.2 } },
      selection_box = compact and { { -1, -1 }, { 1, 1 } } or { { -1.5, -1.5 }, { 1.5, 1.5 } },
      fast_replaceable_group = "assembling-machine", next_upgrade = next_tier,
      graphics_set = graphics(spec.model, spec.tint, compact),
      open_sound = sound("machine-open", 0.85), close_sound = sound("machine-close", 0.75),
      impact_category = "metal",
      working_sound = {
        sound = { sound(sound_stem .. "1", 0.8), sound(sound_stem .. "2", 0.8) },
        idle_sound = sound("idle1", 0.6),
      },
      crafting_categories = compact and { "electronics", "electronics-with-fluid" }
        or { "basic-crafting", "crafting", "advanced-crafting", "crafting-with-fluid" },
      crafting_speed = spec.speed,
      energy_source = { type = "electric", usage_priority = "secondary-input", emissions_per_minute = { pollution = spec.pollution } },
      energy_usage = spec.power, module_slots = spec.slots, icons_positioning = module_icons(compact, spec.slots),
      icon_draw_specification = compact and { scale = 0.66, shift = { 0, -0.15 } } or { shift = { 0, -0.3 } },
      allowed_effects = { "consumption", "speed", "productivity", "pollution" },
    },
    {
      type = "recipe", name = name, enabled = false,
      ingredients = spec.ingredients, results = { M.item(name, 1) },
    },
    {
      type = "technology", name = spec.tech or name,
      icon = "__base__/graphics/technology/automation-1.png", icon_size = 256,
      effects = { { type = "unlock-recipe", recipe = name } }, prerequisites = spec.parents,
      unit = { count = spec.count, ingredients = ingredients, time = spec.time }, order = spec.order,
    },
  })
end
return M
