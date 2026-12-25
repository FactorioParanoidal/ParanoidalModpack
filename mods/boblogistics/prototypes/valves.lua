local pipe_drop_move = {
  filename = "__base__/sound/item/metal-small-inventory-move.ogg",
  volume = 0.8,
}
local pipe_pick = {
  filename = "__base__/sound/item/metal-small-inventory-pickup.ogg",
  volume = 0.8,
}

local function valve_animations(r, g, b)
  local pipe = "__boblogistics__/graphics/entity/pipe/"

  local function direction(axis, arrow, width, height, x, y)
    return {
      layers = {
        {
          filename = pipe .. "iron/pipe-straight-" .. axis .. ".png",
          priority = "extra-high",
          width = 128,
          height = 128,
          scale = 0.5,
        },
        {
          filename = pipe .. "pipe-arrow-" .. arrow .. ".png",
          width = width,
          height = height,
          shift = { x, y },
        },
        {
          filename = pipe .. "pipe-arrow-" .. arrow .. "-mask.png",
          width = width,
          height = height,
          shift = { x, y },
          tint = { r = r, g = g, b = b, a = 1 },
        },
      },
    }
  end

  local north = direction("vertical", "up", 46, 52, 0.09375, 0.03125 + 0.0625)
  local south = direction("vertical", "down", 61, 58, 0.421875, -0.125)
  local west = direction("horizontal", "left", 56, 44, 0.46875, 0.21875)
  local east = direction("horizontal", "right", 51, 56, 0.109375, -0.0625)

  return { north = north, south = south, west = west, east = east }
end

data:extend({
  {
    type = "item",
    name = "bob-valve",
    icon = "__boblogistics__/graphics/icons/pipe/valve.png",
    icon_size = 32,
    subgroup = "bob-pipe",
    order = "a[pipe]-c[valve]",
    place_result = "bob-valve",
    stack_size = 100,
    weight = 10000,
    drop_sound = pipe_drop_move,
    inventory_move_sound = pipe_drop_move,
    pick_sound = pipe_pick,
  },
  {
    type = "recipe",
    name = "bob-valve",
    energy_required = 2,
    enabled = false,
    ingredients = {
      { type = "item", name = "iron-plate", amount = 1 },
      { type = "item", name = "pipe", amount = 1 },
    },
    results = { { type = "item", name = "bob-valve", amount = 1 } },
    auto_recycle = true,
  },
  {
    type = "valve",
    name = "bob-valve",
    localised_name = { "entity-name.one-way-valve" },
    localised_description = { "entity-description.one-way-valve" },
    icon = "__boblogistics__/graphics/icons/pipe/valve.png",
    icon_size = 32,
    icon_draw_specification = {
      scale = 0.5,
    },
    flags = { "placeable-neutral", "player-creation" },
    minable = { mining_time = 0.1, result = "bob-valve" },
    max_health = 50,
    fast_replaceable_group = "pipe",
    corpse = "small-remnants",
    resistances = {
      {
        type = "fire",
        percent = 80,
      },
    },
    collision_box = { { -0.29, -0.29 }, { 0.29, 0.29 } },
    selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } },
    fluid_box = {
      volume = 100,
      pipe_covers = pipecoverspictures(),
      pipe_connections = {
        { position = { 0, 0 }, direction = defines.direction.north, flow_direction = "output" },
        { position = { 0, 0 }, direction = defines.direction.south, flow_direction = "input-output" },
      },
    },
    flow_rate = 20,
    mode = "one-way",
    impact_category = "metal",
    animations = valve_animations(0, 0, 1),
  },

  {
    type = "item",
    name = "bob-overflow-valve",
    icon = "__boblogistics__/graphics/icons/pipe/overflow-valve.png",
    icon_size = 32,
    subgroup = "bob-pipe",
    order = "a[pipe]-d[overflow-valve]",
    place_result = "bob-overflow-valve",
    stack_size = 100,
    weight = 10000,
    drop_sound = pipe_drop_move,
    inventory_move_sound = pipe_drop_move,
    pick_sound = pipe_pick,
  },
  {
    type = "recipe",
    name = "bob-overflow-valve",
    enabled = false,
    energy_required = 2,
    ingredients = {
      { type = "item", name = "iron-plate", amount = 1 },
      { type = "item", name = "pipe", amount = 1 },
    },
    results = { { type = "item", name = "bob-overflow-valve", amount = 1 } },
    auto_recycle = true,
  },
  {
    type = "valve",
    name = "bob-overflow-valve",
    localised_name = { "entity-name.overflow-valve" },
    localised_description = { "entity-description.overflow-valve" },
    icon = "__boblogistics__/graphics/icons/pipe/overflow-valve.png",
    icon_size = 32,
    icon_draw_specification = {
      scale = 0.5,
    },
    flags = { "placeable-neutral", "player-creation" },
    minable = { mining_time = 0.1, result = "bob-overflow-valve" },
    max_health = 50,
    fast_replaceable_group = "pipe",
    corpse = "small-remnants",
    resistances = {
      {
        type = "fire",
        percent = 80,
      },
    },
    collision_box = { { -0.29, -0.29 }, { 0.29, 0.29 } },
    selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } },
    fluid_box = {
      volume = 100,
      pipe_covers = pipecoverspictures(),
      pipe_connections = {
        { position = { 0, 0 }, direction = defines.direction.north, flow_direction = "output" },
        { position = { 0, 0 }, direction = defines.direction.south, flow_direction = "input-output" },
      },
    },
    flow_rate = 20,
    mode = "overflow",
    threshold = 0.8,
    impact_category = "metal",
    animations = valve_animations(1, 0, 0),
  },

  {
    type = "item",
    name = "bob-topup-valve",
    icon = "__boblogistics__/graphics/icons/pipe/topup-valve.png",
    icon_size = 32,
    subgroup = "bob-pipe",
    order = "a[pipe]-d[topup-valve]",
    place_result = "bob-topup-valve",
    stack_size = 100,
    weight = 10000,
    drop_sound = pipe_drop_move,
    inventory_move_sound = pipe_drop_move,
    pick_sound = pipe_pick,
  },
  {
    type = "recipe",
    name = "bob-topup-valve",
    enabled = false,
    energy_required = 2,
    ingredients = {
      { type = "item", name = "iron-plate", amount = 1 },
      { type = "item", name = "pipe", amount = 1 },
    },
    results = { { type = "item", name = "bob-topup-valve", amount = 1 } },
    auto_recycle = true,
  },
  {
    type = "valve",
    name = "bob-topup-valve",
    localised_name = { "entity-name.top-up-valve" },
    localised_description = { "entity-description.top-up-valve" },
    icon = "__boblogistics__/graphics/icons/pipe/topup-valve.png",
    icon_size = 32,
    icon_draw_specification = {
      scale = 0.5,
    },
    flags = { "placeable-neutral", "player-creation" },
    minable = { mining_time = 0.1, result = "bob-topup-valve" },
    max_health = 50,
    fast_replaceable_group = "pipe",
    corpse = "small-remnants",
    resistances = {
      {
        type = "fire",
        percent = 80,
      },
    },
    collision_box = { { -0.29, -0.29 }, { 0.29, 0.29 } },
    selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } },
    fluid_box = {
      volume = 100,
      pipe_covers = pipecoverspictures(),
      pipe_connections = {
        { position = { 0, 0 }, direction = defines.direction.north, flow_direction = "output" },
        { position = { 0, 0 }, direction = defines.direction.south, flow_direction = "input-output" },
      },
    },
    flow_rate = 20,
    mode = "top-up",
    threshold = 0.2,
    impact_category = "metal",
    animations = valve_animations(0, 1, 0),
  },
})

if feature_flags["freezing"] then
  data.raw.valve["bob-valve"].heating_energy = "10kW"
  data.raw.valve["bob-overflow-valve"].heating_energy = "10kW"
  data.raw.valve["bob-topup-valve"].heating_energy = "10kW"

  if mods["space-age"] then
    local function frozenpatchcovers()
      local result = util.table.deepcopy(data.raw.pipe.pipe.fluid_box.pipe_covers_frozen)
      return result
    end
    local function frozenpatchNS()
      return {
        filename = "__space-age__/graphics/entity/frozen/pipe/pipe-straight-vertical.png",
        width = 128,
        height = 128,
        priority = "extra-high",
        scale = 0.5,
      }
    end
    local function frozenpatchEW()
      return {
        filename = "__space-age__/graphics/entity/frozen/pipe/pipe-straight-horizontal.png",
        width = 128,
        height = 128,
        priority = "extra-high",
        scale = 0.5,
      }
    end
    data.raw.valve["bob-valve"].fluid_box.pipe_covers_frozen = frozenpatchcovers()
    data.raw.valve["bob-valve"].frozen_patch = {}
    data.raw.valve["bob-valve"].frozen_patch.north = frozenpatchNS()
    data.raw.valve["bob-valve"].frozen_patch.south = frozenpatchNS()
    data.raw.valve["bob-valve"].frozen_patch.east = frozenpatchEW()
    data.raw.valve["bob-valve"].frozen_patch.west = frozenpatchEW()

    data.raw.valve["bob-overflow-valve"].fluid_box.pipe_covers_frozen = frozenpatchcovers()
    data.raw.valve["bob-overflow-valve"].frozen_patch = {}
    data.raw.valve["bob-overflow-valve"].frozen_patch.north = frozenpatchNS()
    data.raw.valve["bob-overflow-valve"].frozen_patch.south = frozenpatchNS()
    data.raw.valve["bob-overflow-valve"].frozen_patch.east = frozenpatchEW()
    data.raw.valve["bob-overflow-valve"].frozen_patch.west = frozenpatchEW()

    data.raw.valve["bob-topup-valve"].fluid_box.pipe_covers_frozen = frozenpatchcovers()
    data.raw.valve["bob-topup-valve"].frozen_patch = {}
    data.raw.valve["bob-topup-valve"].frozen_patch.north = frozenpatchNS()
    data.raw.valve["bob-topup-valve"].frozen_patch.south = frozenpatchNS()
    data.raw.valve["bob-topup-valve"].frozen_patch.east = frozenpatchEW()
    data.raw.valve["bob-topup-valve"].frozen_patch.west = frozenpatchEW()
  end
end
