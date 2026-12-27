local flib_dictionary = require("__flib__.dictionary")
local flib_math = require("__flib__.math")

--- @alias DivisorSource
--- | "inserter_divisor"
--- | "materials_divisor",
--- | "transport_belt_divisor"

--- @class TimescaleData
--- @field divisor_required boolean?
--- @field divisor_source DivisorSource
--- @field multiplier double?
--- @field prefer_si boolean?
--- @field type_filter string?
--- @field suffix LocalisedString?

--- @class GuiUtil
local gui_util = {}

function gui_util.build_divisor_filters()
  --- @type EntityPrototypeFilter[]
  local materials = {}
  for _, entity in
    pairs(prototypes.get_entity_filtered({
      { filter = "type", type = "container" },
      { filter = "type", type = "logistic-container" },
    }))
  do
    local stacks = entity.get_inventory_size(defines.inventory.chest)
    if stacks and stacks > 0 and entity.group.name ~= "other" and entity.group.name ~= "environment" then
      materials[#materials + 1] = { filter = "name", name = entity.name }
    end
  end
  for _, entity in pairs(prototypes.get_entity_filtered({ { filter = "type", type = "cargo-wagon" } })) do
    local stacks = entity.get_inventory_size(defines.inventory.cargo_wagon)
    if stacks and stacks > 0 and entity.group.name ~= "other" and entity.group.name ~= "environment" then
      materials[#materials + 1] = { filter = "name", name = entity.name }
    end
  end
  for _, entity in
    pairs(prototypes.get_entity_filtered({
      { filter = "type", type = "storage-tank" },
      { filter = "type", type = "fluid-wagon" },
    }))
  do
    local capacity = entity.get_fluid_capacity("normal")
    if capacity > 0 and entity.group.name ~= "other" and entity.group.name ~= "environment" then
      materials[#materials + 1] = { filter = "name", name = entity.name }
    end
  end

  --- @type table<DivisorSource, EntityPrototypeFilter[]>
  storage.elem_filters = {
    inserter_divisor = { { filter = "type", type = "inserter" } },
    materials_divisor = materials,
    transport_belt_divisor = { { filter = "type", type = "transport-belt" } },
  }
end

function gui_util.build_dictionaries()
  local entries = {}
  for name, prototype in pairs(prototypes.fluid) do
    entries["fluid/" .. name] = prototype.localised_name
  end
  for name, prototype in pairs(prototypes.item) do
    entries["item/" .. name] = prototype.localised_name
  end
  -- Hand off the complete table; older flib versions copy it instead.
  flib_dictionary.new("search", entries, true)
end

--- @param inserter LuaEntityPrototype
--- @param quality QualityID
--- @return double
function gui_util.calc_inserter_cycles_per_second(inserter, quality)
  local pickup_vector = inserter.inserter_pickup_position --[[@as Vector]]
  local drop_vector = inserter.inserter_drop_position --[[@as Vector]]
  local pickup_x, pickup_y, drop_x, drop_y = pickup_vector[1], pickup_vector[2], drop_vector[1], drop_vector[2]
  local pickup_length = math.sqrt(pickup_x * pickup_x + pickup_y * pickup_y)
  local drop_length = math.sqrt(drop_x * drop_x + drop_y * drop_y)
  local turns = 0
  if pickup_length > 0 and drop_length > 0 then
    local cosine = (pickup_x * drop_x + pickup_y * drop_y) / (pickup_length * drop_length)
    turns = math.acos(flib_math.clamp(cosine, -1, 1)) / (math.pi * 2)
  end
  -- The arm extends while turning. A stationary axis does not impose a time cost.
  local distance = math.abs(pickup_length - drop_length)
  local rotation = inserter.get_inserter_rotation_speed(quality) or 0
  local extension = inserter.get_inserter_extension_speed(quality) or 0
  if (turns > 0 and rotation <= 0) or (distance > 0 and extension <= 0) then return 0 end
  local ticks = math.ceil(math.max(1, turns > 0 and turns / rotation or 0, distance > 0 and distance / extension or 0))
  return 60 / (2 * ticks)
end

--- @param self GuiData
--- @return double|uint?, string?, boolean?, uint?
function gui_util.get_divisor(self)
  local timescale_data = gui_util.timescale_data[self.selected_timescale]
  local selection = self[timescale_data.divisor_source]
  if not selection then return end
  local prototype = prototypes.entity[selection.name]
  if not prototype then return end
  local kind = prototype.type
  local quality = selection.quality or "normal"
  if kind == "container" or kind == "logistic-container" or kind == "cargo-wagon" then
    local inventory = kind == "cargo-wagon" and defines.inventory.cargo_wagon or defines.inventory.chest
    return prototype.get_inventory_size(inventory, quality), "item", true
  elseif kind == "storage-tank" or kind == "fluid-wagon" then
    return prototype.get_fluid_capacity(quality), "fluid"
  elseif kind == "transport-belt" then
    return prototype.belt_speed * 480, "item"
  elseif kind == "inserter" then
    local hand = 1 + (prototype.inserter_stack_size_bonus or 0)
    if prototype.uses_inserter_stack_size_bonus ~= false then
      local force = self.player.force
      hand = hand + (prototype.bulk and force.bulk_inserter_capacity_bonus or force.inserter_stack_size_bonus)
    end
    -- Cycles/s is shared by every row. Only the row knows min(item stack, hand size).
    return gui_util.calc_inserter_cycles_per_second(prototype, quality), "item", false, hand
  end
end

--- @param filters EntityPrototypeFilter[]
--- @return EntityWithQualityID
function gui_util.get_first_prototype(filters)
  -- XXX: next() doesn't work on LuaCustomTable
  for name in pairs(prototypes.get_entity_filtered(filters)) do
    return { name = name, quality = "normal" }
  end
end

--- @type table<Timescale, TimescaleData>
gui_util.timescale_data = {
  ["per-second"] = { divisor_source = "materials_divisor", multiplier = 1 },
  ["per-minute"] = { divisor_source = "materials_divisor", multiplier = 60 },
  ["per-hour"] = { divisor_source = "materials_divisor", multiplier = 60 * 60 },
  ["transport-belts"] = { divisor_required = true, divisor_source = "transport_belt_divisor", type_filter = "item" },
  ["inserters"] = { divisor_required = true, divisor_source = "inserter_divisor", type_filter = "item" },
}

--- @type Timescale[]
gui_util.ordered_timescales = {
  "per-second",
  "per-minute",
  "per-hour",
  "transport-belts",
  "inserters",
}

return gui_util
