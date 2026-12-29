local tiers = require("prototypes.tiers")
local pictures = require("__recycler__.recycler-pictures")
local vanilla = data.raw.furnace[tiers.final.name]
local by_pixel = require("util").by_pixel

-- The mirrored body has its own offsets, not just a negated horizontal shift.
local offsets = {
  normal = {N = {16.5, -75.5}, E = {42, -20.5}, S = {-16, 12.5}, W = {-42.5, -44.5}},
  flipped = {N = {-16.5, -75.5}, E = {43, -44.5}, S = {15.5, 12.5}, W = {-42, -21}},
}
local function graphics(name, flipped)
  local source = flipped and pictures.graphics_set_flipped or pictures.graphics_set
  local shifts = flipped and offsets.flipped or offsets.normal
  local prefix = "__recycler-progression__/graphics/entity/" .. name .. (flipped and "/overlay-flipped-" or "/overlay-")
  local function marker(direction)
    local pos = shifts[direction]
    return {filename = prefix .. direction .. ".png", width = 26, height = 26, frame_count = 1,
      shift = by_pixel(pos[1], pos[2]), scale = 0.5}
  end
  local graph = table.deepcopy(source)
  local list = graph.working_visualisations or {}
  list[#list + 1] = {always_draw = true, north_animation = marker("N"), east_animation = marker("E"),
    south_animation = marker("S"), west_animation = marker("W")}
  graph.working_visualisations = list
  return graph
end

-- Copy only shared hardware and audio. Do not inherit the fourth tier's
-- module restrictions, quality flags, inventories, output position or costs.
local shared = {"circuit_wire_max_distance", "circuit_connector", "circuit_connector_flipped", "dying_explosion",
  "corpse", "impact_category", "working_sound", "open_sound", "close_sound", "resistances", "collision_box",
  "selection_box", "custom_input_slot_tooltip_key", "cant_insert_at_source_message_key"}
local function furnace(tier)
  local entity = {
    type = "furnace", name = tier.name, icon = tier.icon,
    flags = {"placeable-neutral", "placeable-player", "player-creation"},
    fast_transfer_modules_into_module_slots_only = true,
    minable = {mining_time = 0.2, result = tier.name},
    max_health = tier.health, fast_replaceable_group = "recycler", next_upgrade = tier.upgrade,
    vector_to_place_result = {-0.5, -2.3},
    crafting_categories = {"recycling"}, source_inventory_size = 1, result_inventory_size = 12,
    energy_usage = tier.energy, crafting_speed = tier.speed,
    energy_source = {type = "electric", usage_priority = "secondary-input", emissions_per_minute = {pollution = tier.pollution}},
    module_slots = tier.slots, icon_draw_specification = {shift = {0, -0.55}},
    use_mirroring = true, graphics_set = graphics(tier.name, false), graphics_set_flipped = graphics(tier.name, true),
  }
  for _, key in ipairs(shared) do
    -- Core deepcopy allocates a traversal map even for scalar fields.
    local value = vanilla[key]
    if type(value) == "table" then value = table.deepcopy(value) end
    entity[key] = value
  end
  if tier.slots > 0 then
    entity.allowed_effects = {"consumption", "speed", "pollution", "quality"}
    entity.icons_positioning = {{inventory_index = defines.inventory.crafter_modules, shift = {0, 0.2}}}
  end
  return entity
end

local entities = {}
for i, tier in ipairs(tiers.early) do entities[i] = furnace(tier) end
data:extend(entities)
