bobmods.lib.resource = bobmods.lib.resource or {}
bobmods.lib.resource_autoplace = require("resource-autoplace")
local resource = bobmods.lib.resource
local tile_sounds = require("__base__.prototypes.tile.tile-sounds")

-- Bob's vehicles use different fade thresholds and oil volume from Base.
local function driving_sound(surface)
  return {
    sound = {
      filename = "__base__/sound/driving/vehicle-surface-" .. surface .. ".ogg",
      volume = 0.8,
      advanced_volume_control = {
        fades = {
          fade_in = {
            curve_type = "cosine",
            from = { control = 0.5, volume_percentage = 0.0 },
            to = { control = 1.5, volume_percentage = 100.0 },
          },
        },
      },
    },
    fade_ticks = 6,
  }
end

-- The peak helpers are a compatibility interface for old ore definitions.
-- Keep their input format separate from Factorio's AutoplaceSpecification.
function resource.autoplace_peak(inputs)
  local peak = { influence = inputs.influence }
  if inputs.starting_area ~= nil then
    peak.starting_area_weight_optimal = inputs.starting_area
    peak.starting_area_weight_range = 0
    peak.starting_area_weight_max_range = 2
  end
  if inputs.noise then
    peak.noise_layer = inputs.noise.layer
    peak.noise_octaves_difference = inputs.noise.octaves
    peak.noise_persistence = inputs.noise.persistence or inputs.noise.persistance
  end
  return peak
end

function resource.create_autoplace(inputs)
  local richness, size = inputs.richness or 1, inputs.size or 1.2
  local autoplace = {
    control = inputs.control or inputs.name,
    sharpness = 1,
    richness_multiplier = 1250 * richness,
    richness_base = 8 * richness,
    richness_multiplier_distance_bonus = 20,
    coverage = size / 600,
    peaks = {},
  }
  if inputs.starting_area == 1 then
    autoplace.starting_area_size = 5500 * size / 600
    autoplace.starting_area_amount = 1300 * size
  end
  local noise = { layer = inputs.name, octaves = -0.85, persistence = 0.4 }
  if inputs.starting_area == true or inputs.starting_area == 1 then
    autoplace.peaks[1] = resource.autoplace_peak({ starting_area = 1, noise = noise })
  end
  autoplace.peaks[#autoplace.peaks + 1] = resource.autoplace_peak({ starting_area = 0, noise = noise })
  return autoplace
end

function resource.add_autoplace_peak(inputs)
  local ore = data.raw.resource[inputs.resource]
  local peaks = ore and ore.autoplace and ore.autoplace.peaks
  if not peaks then
    log("Cannot add a legacy peak to " .. tostring(inputs.resource) .. " without a peak specification")
    return
  end
  peaks[#peaks + 1] = resource.autoplace_peak(inputs)
end

local private = require("private-list")
local function mining_results(name)
  local ore = type(name) == "string" and data.raw.resource[name]
  if not ore then
    bobmods.lib.error.resource(name)
  elseif not ore.minable then
    log("Resource " .. name .. " is not minable.")
  else
    -- Some infinite cores borrow their parent's mining table. Own both
    -- containers before promoting a scalar result or changing the array.
    local mining = private(ore.minable)
    mining.results = private(mining.results)
    bobmods.lib.minable_result_check(mining)
    return ore, mining
  end
end

-- Duplicate IDs belong to the first provider. Do not substitute our chance
-- for its chance: a valid insertion request need not yield an obtainable item.
local function productive(row)
  local amount = row.amount or row[2] or row.amount_max or 0
  local probability = row.independent_probability or row.probability or 1
  return (amount > 0 or (row.extra_count_fraction or 0) > 0)
    and probability > 0 and (row.shared_probability or 1) > 0
end

-- The first return retains the public success contract. The second reports
-- whether all requested products have at least one nonzero roll. A zero
-- chance is a valid user option, not permission to append a second roll.
function resource.add_results(name, products, retired_item)
  if type(products) ~= "table" or not products[1] then return false, false end
  local ore, mining = mining_results(name)
  if not mining then return false, false end
  local seen = {item = {}, fluid = {}}
  for _, row in ipairs(mining.results) do
    local group, id = seen[row.type or "item"], row.name or row[1]
    if group and id then group[id] = group[id] or productive(row) end
  end
  local available = true
  for _, input in ipairs(products) do
    local row = bobmods.lib.item.result(input)
    if not row or (row.type == "item" and row.name == retired_item) then return false, false end
    local group = seen[row.type]
    if group[row.name] == nil then
      mining.results[#mining.results + 1] = row
      group[row.name] = productive(row)
    end
    if not group[row.name] then available = false end
  end
  if retired_item then bobmods.lib.item.remove(mining.results, retired_item, "item") end
  ore.minable = mining
  return true, available
end

function resource.add_result(name, item_in)
  return resource.add_results(name, {item_in})
end

function resource.remove_result(name, item, kind)
  if type(item) ~= "string" then
    bobmods.lib.error.item(item)
    return
  end
  local ore, mining = mining_results(name)
  if mining then
    bobmods.lib.item.remove(mining.results, item, kind)
    ore.minable = mining
  end
end

function resource.stage_counts(stages, mult)
  local counts = {}
  for i = 1, stages do counts[i] = mult * 2 ^ (stages - i) end
  return counts
end

local graphics = "__boblibrary__/graphics/"
local ore_types = { 1, 2, 3, 4, [6] = 5 }

-- Built-in sheets have fixed dimensions. Only an external sheet can supply
-- its own geometry. Do not write an ore's tint back into a shared descriptor.
local function make_sheet(inputs, tint, glow)
  local custom = inputs.filename
  local liquid = not custom and not glow and inputs.sheet == 5
  local filename = custom
  if not filename then
    if glow then
      filename = graphics .. "entity/ores/ore-5-glow.png"
    elseif liquid then
      filename = graphics .. "entity/liquid.png"
    else
      filename = graphics .. "entity/ores/ore-" .. (ore_types[inputs.sheet] or 1) .. ".png"
    end
  end
  local sheet = {
    filename = filename,
    priority = "extra-high",
    width = custom and inputs.width or (liquid and 75 or 128),
    height = custom and inputs.height or (liquid and 61 or 128),
    frame_count = custom and inputs.frame_count or (liquid and 4 or 8),
    variation_count = custom and inputs.variation_count or (liquid and 1 or 8),
    tint = tint or inputs.tint,
    scale = custom and inputs.scale or 0.5,
  }
  if glow then
    sheet.blend_mode = "additive"
    sheet.flags = { "light" }
  end
  return { sheet = sheet }
end

function resource.sprite(inputs, tint)
  return make_sheet(inputs, tint, false)
end

function resource.effect(inputs, tint)
  return make_sheet(inputs, tint, true)
end

function resource.create_icon(inputs)
  local sheet = inputs.sprite and inputs.sprite.sheet
  local name = sheet == 5 and "liquid" or ("ore-" .. (ore_types[sheet] or 1))
  return { { icon = graphics .. "icons/" .. name .. ".png", tint = inputs.tint, icon_size = 32 } }
end

local function set_icon(prototype, inputs)
  if inputs.icon then
    prototype.icon = inputs.icon
    prototype.icon_size = inputs.icon_size or 32
  elseif inputs.icons then
    prototype.icons = table.deepcopy(inputs.icons)
    prototype.icon_size = inputs.icon_size
  else
    prototype.icons = resource.create_icon(inputs)
  end
end

function resource.create_item(inputs)
  local item = {
    type = "item",
    name = inputs.name,
    subgroup = inputs.subgroup or "raw-resource",
    order = "b-d[" .. inputs.name .. "]",
    stack_size = inputs.stack_size or 200,
    drop_sound = inputs.drop_sound,
    inventory_move_sound = inputs.inventory_move_sound,
    pick_sound = inputs.pick_sound,
    weight = inputs.weight or 5000,
  }
  set_icon(item, inputs)
  if inputs.create_variations then
    local kind = ore_types[inputs.sprite and inputs.sprite.sheet] or 1
    item.pictures = {}
    for i = 1, 16 do
      item.pictures[i] = resource.get_icon_variation_single(kind, inputs.tint)
    end
  end
  data:extend({ item })
end

function resource.create(inputs)
  local richness = type(inputs.autoplace) == "table" and inputs.autoplace.richness_base
  local stages = resource.sprite(inputs.sprite or {}, inputs.tint)
  local ore = {
    type = "resource",
    name = inputs.name,
    flags = { "placeable-neutral" },
    category = inputs.category,
    subgroup = inputs.subgroup,
    order = "b-d-" .. inputs.name,
    minimum = math.max(1, inputs.minimum or (richness or 7) * 5),
    normal = math.max(1, inputs.normal or (richness or 7) * 50),
    highlight = inputs.highlight,
    resource_patch_search_radius = inputs.resource_patch_search_radius,
    infinite = inputs.infinite,
    collision_box = inputs.collision_box and table.deepcopy(inputs.collision_box) or { { -0.1, -0.1 }, { 0.1, 0.1 } },
    selection_box = inputs.selection_box and table.deepcopy(inputs.selection_box) or { { -0.5, -0.5 }, { 0.5, 0.5 } },
    stages = stages,
    stage_counts = inputs.stage_counts and private(inputs.stage_counts) or resource.stage_counts(stages.sheet.variation_count, inputs.stage_mult or 100),
    map_color = inputs.map_color and private(inputs.map_color),
    minable = { mining_particle = inputs.particle, mining_time = inputs.mining_time or 2 },
    factoriopedia_simulation = { init = make_resource(inputs.name) },
    walking_sound = inputs.walking_sound == "oil" and tile_sounds.walking.oil({}) or tile_sounds.walking.ore,
    driving_sound = driving_sound(inputs.driving_sound == "oil" and "oil" or "stone"),
  }
  if inputs.disable_map_grid then ore.map_grid = false end
  if inputs.infinite then ore.infinite_depletion_amount = inputs.infinite_depletion_amount or 10 end
  set_icon(ore, inputs)
  if inputs.required_fluid then
    ore.minable.required_fluid = inputs.required_fluid
    ore.minable.fluid_amount = inputs.fluid_amount or 10
  end
  local effect = inputs.effect
  if effect then
    ore.stages_effect = resource.effect(effect, inputs.tint)
    ore.effect_animation_period = effect.animation_period or 5
    ore.effect_animation_period_deviation = effect.animation_period_deviation or 1
    ore.effect_darkness_multiplier = effect.darkness_multiplier or 3.6
    ore.min_effect_alpha = effect.min_alpha or 0.2
    ore.max_effect_alpha = effect.max_alpha or 0.3
  end
  data:extend({ ore })
end

-- Paranoidal ships these frames with Angel's Refining Graphics, not Bob.
-- Select their final descriptors before any consumer can copy a particle.
local particle
if mods["angelsrefininggraphics"] then
  particle = require("__angelsrefininggraphics__/ore-graphics").particle
else
  -- Original Bob layout for installations with their own particle files.
  local sizes = { {5, 5}, {7, 5}, {6, 7}, {9, 8}, {5, 5}, {6, 4}, {7, 8}, {6, 5} }
  local function sprite(suffix, size, tint)
    return {
      filename = graphics .. "entity/ores/ore-particle-" .. suffix .. ".png",
      priority = "extra-high", tint = tint, width = size[1], height = size[2], frame_count = 1,
    }
  end
  particle = function(name, tint)
    local pictures, shadows = {}, {}
    for i, size in ipairs(sizes) do
      pictures[i] = sprite(i, size, tint)
      shadows[i] = sprite("shadow-" .. i, size)
    end
    return {type = "optimized-particle", name = name, life_time = 180, pictures = pictures, shadows = shadows}
  end
end

function resource.create_particle(inputs)
  data:extend({particle(inputs.name, inputs.tint)})
end

local function move_sound()
  return { filename = "__base__/sound/item/resource-inventory-move.ogg", volume = 0.8 }
end

function resource.generate_data_stage(inputs)
  if not inputs.name then return end
  if not inputs.particle then
    inputs.particle = inputs.name .. "-particle"
    resource.create_particle({ name = inputs.particle, tint = inputs.tint })
  end
  local item, products = inputs.item, inputs.items
  if item and item.create then
    resource.create_item({
      name = inputs.name,
      icon = inputs.icon,
      icons = inputs.icons,
      icon_size = inputs.icon_size,
      subgroup = item.subgroup,
      stack_size = item.stack_size,
      tint = inputs.tint,
      sprite = inputs.sprite,
      create_variations = item.create_variations,
      weight = item.weight,
      drop_sound = inputs.drop_sound or move_sound(),
      inventory_move_sound = inputs.inventory_move_sound or move_sound(),
      pick_sound = inputs.pick_sound or { filename = "__base__/sound/item/resource-inventory-pickup.ogg", volume = 0.6 },
    })
    -- The definition can share its optional product list with another ore.
    -- Keep the implicit primary result local to this resource.
    products = private(products)
    products[#products + 1] = { type = "item", name = inputs.name, amount = 1 }
  end
  local placement = inputs.autoplace
  if placement == nil then
    inputs.autoplace = resource.create_autoplace({ name = inputs.name, starting_area = true, size = 1 })
  elseif type(placement) == "table" and placement.create then
    inputs.autoplace = resource.create_autoplace({
      name = inputs.name,
      control = placement.control,
      starting_area = placement.starting_area,
      size = placement.size,
      richness = placement.richness,
    })
  end
  resource.create(inputs)
  if products then
    for _, result in pairs(products) do resource.add_result(inputs.name, result) end
  end
end

local function preset_control(presets, name, control, defaults)
  local preset = presets and presets[name]
  local settings = preset and preset.basic_settings
  if not settings then return end
  settings.autoplace_controls = settings.autoplace_controls or {}
  local controls = settings.autoplace_controls
  if not controls[control] then controls[control] = defaults end
end

function resource.generate_autoplace_control(control)
  if data.raw["autoplace-control"][control] then return end
  data:extend({ {
    type = "autoplace-control", name = control, richness = true, order = "b-d-" .. control, category = "resource",
  } })
  local presets = data.raw["map-gen-presets"].default
  preset_control(presets, "rich-resources", control, { richness = "very-good" })
  preset_control(presets, "rail-world", control, { frequency = 0.33333333333, size = 3 })
  preset_control(presets, "ribbon-world", control, { frequency = 3, size = 0.5, richness = 2 })
end

local function add_to_planet(world, name, control)
  local planet = data.raw.planet and data.raw.planet[world]
  local map = planet and planet.map_gen_settings
  if not map then return end
  local controls, filters = map.autoplace_controls, map.autoplace_settings
  local entity = filters and filters.entity
  local add_control = not controls or controls[control] == nil
  local add_entity = entity and (not entity.settings or entity.settings[name] == nil)
  if not (add_control or add_entity) then return end
  -- A mod may base a second planet on Nauvis before Bob's data-updates.
  -- Detach only the paths receiving an entry; do not turn an implicit
  -- all-entities map into an explicit whitelist.
  local own = private(map)
  if add_control then
    own.autoplace_controls = private(controls)
    own.autoplace_controls[control] = {}
  end
  if add_entity then
    own.autoplace_settings = private(filters)
    own.autoplace_settings.entity = private(entity)
    local entries = private(entity.settings)
    entries[name] = {}
    own.autoplace_settings.entity.settings = entries
  end
  planet.map_gen_settings = own
end

local function autoplace_specification(name, control, placement)
  if placement.probability_expression ~= nil or not placement.peaks then return table.deepcopy(placement) end
  -- The old default generator describes density via richness and coverage.
  -- 2.1 requires a probability expression; let Core register the patch set.
  local starting = false
  for _, peak in pairs(placement.peaks) do
    if peak.starting_area_weight_optimal == 1 then starting = true end
  end
  return bobmods.lib.resource_autoplace.resource_autoplace_settings({
    name = name,
    autoplace_control_name = control,
    base_density = (placement.richness_base or 8) * (placement.coverage or 1 / 600) * 600,
    has_starting_area_placement = starting,
  })
end

function resource.generate_updates_stage(inputs)
  local ore, placement = data.raw.resource[inputs.name], inputs.autoplace
  if not ore or not placement then return end
  -- A provider may set enabled for a by-product, without registering any
  -- autoplacement. Do not list that prototype in a planet's entity filter.
  if placement == "control-only" and not ore.autoplace then return end
  local control = type(placement) == "table" and placement.control or inputs.name
  resource.generate_autoplace_control(control)
  local prototype = data.raw["autoplace-control"][control]
  if not prototype.localised_name then
    prototype.localised_name = { "", "[entity=" .. inputs.name .. "] ", { "entity-name." .. inputs.name } }
  end
  if type(placement) == "table" then
    ore.autoplace = autoplace_specification(inputs.name, control, placement)
  end
  if type(inputs.planets) == "table" then
    for _, world in pairs(inputs.planets) do
      if type(world) == "string" then add_to_planet(world, inputs.name, control) end
    end
  else
    add_to_planet("nauvis", inputs.name, control)
  end
end

function resource.generate(inputs)
  resource.generate_data_stage(inputs)
  resource.generate_updates_stage(inputs)
end
