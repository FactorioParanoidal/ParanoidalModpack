local series = require("__angelsrefining__/prototypes/buildings/machine-series")
local AF = angelsmods.functions
local first, second = "clowns-sluicer", "clowns-sluicer-2"
circuit_connector_definitions.sluicer = series.connector({{4, 45.25, 65.25}})

local function recipe(name, ingredients)
  return {
    type = "recipe", name = name, enabled = false, energy_required = 10,
    ingredients = ingredients, results = {{type = "item", name = name, amount = 1}},
  }
end

-- Only the second machine is tinted. Item I alone specifies icon_mipmaps.
local function machine_tint(tier)
  if tier == 2 then return {r = 237 / 255, g = 191 / 255, b = 29 / 255} end
end
local function icon(tier, item)
  local layer = {icon = "__paranoidal-clowns__/graphics/icons/sluicer.png", icon_size = 32}
  if item then
    if tier == 1 then layer.icon_mipmaps = 1 end
  else
    layer.tint = machine_tint(tier)
  end
  return AF.add_number_icon_layer({layer}, tier, angelsmods.refining.number_tint)
end
local function item(name, tier)
  return {
    type = "item", name = name, icons = icon(tier, true), subgroup = "angels-washing-building",
    order = "c-a", place_result = name, stack_size = 20,
  }
end

local function machine(name, tier, spec)
  return {
    type = "assembling-machine", name = name, icons = icon(tier, false),
    flags = {"placeable-neutral", "placeable-player", "player-creation"},
    collision_mask = AF.set_building_collision_mask("asm", {"elevated_rail"}),
    minable = {mining_time = spec.mining_time, result = name},
    fast_replaceable_group = "sluicer", next_upgrade = spec.next_upgrade,
    max_health = spec.health, corpse = "medium-remnants", dying_explosion = "medium-explosion",
    collision_box = {{-1.4, -1.4}, {1.4, 1.4}}, selection_box = {{-1.5, -1.5}, {1.5, 1.5}},
    drawing_box_vertical_extension = 0.3,
    module_slots = spec.slots, allowed_effects = {"consumption", "speed", "pollution"},
    crafting_categories = {"sluicing"}, crafting_speed = spec.speed,
    energy_source = {type = "electric", usage_priority = "secondary-input", emissions_per_minute = {pollution = 0.1}},
    energy_usage = spec.energy,
    circuit_connector = circuit_connector_definitions.sluicer, circuit_wire_max_distance = default_circuit_wire_max_distance,
    graphics_set = {animation = {layers = {{
      filename = "__paranoidal-clowns__/graphics/entity/sluicer.png", width = 160, height = 160,
      frame_count = 30, line_length = 6, animation_speed = 0.4, shift = {0, 0}, tint = machine_tint(tier),
    }}}},
    fluid_boxes = {series.port("input", 200, 0, -1), series.port("output", 100, 0, 1)},
    resistances = {{type = "fire", percent = spec.fire}}, impact_category = "metal",
    working_sound = {
      sound = {filename = "__base__/sound/assembling-machine-t1-1.ogg", volume = 0.8},
      idle_sound = {filename = "__base__/sound/idle1.ogg", volume = 0.6},
    },
  }
end

data:extend({
  recipe(first, {
    {type = "item", name = "iron-plate", amount = 10},
    {type = "item", name = "pipe", amount = 20},
    {type = "item", name = "iron-gear-wheel", amount = 20},
    {type = "item", name = "stone-brick", amount = 10},
  }),
  item(first, 1),
  machine(first, 1, {
    next_upgrade = second, mining_time = 0.8, health = 500, slots = 2, speed = 1, energy = "75kW", fire = 70,
  }),
  recipe(second, {
    {type = "item", name = "steel-plate", amount = 20},
    {type = "item", name = first, amount = 1},
    {type = "item", name = "iron-gear-wheel", amount = 20},
    {type = "item", name = "concrete", amount = 20},
  }),
  item(second, 2),
  machine(second, 2, {mining_time = 1.2, health = 1000, slots = 3, speed = 1.75, energy = "150kW", fire = 90}),
})
