-- Shared dependency of Refining and Infinite Ores. Merely loading this library
-- does not install an API, create resources or change planet settings. The
-- caller selects the profile and passes its own store and Core autoplace API.
local graphics = require("__angelsrefininggraphics__/ore-graphics")

local function make_control(input)
  if data.raw["autoplace-control"][input.name] then return end
  data:extend({{
    type = "autoplace-control", name = input.name,
    localised_name = {"", "[entity=" .. input.name .. "] ", {"entity-name." .. input.name}},
    richness = true, order = "b-" .. input.order, category = "resource",
  }})
end

local presets = {
  ["rich-resources"] = {richness = "very-good"},
  ["rail-world"] = {frequency = 0.33333333333, size = 3},
  ["ribbon-world"] = {frequency = 3, size = 0.5, richness = 2},
}

local function branch(source)
  local copy = {}
  if source then for key, value in pairs(source) do copy[key] = value end end
  return copy
end

local function generate_presets(name)
  local defaults = data.raw["map-gen-presets"].default
  for preset, conf in pairs(presets) do
    local settings = defaults[preset] and defaults[preset].basic_settings
    local controls = settings and settings.autoplace_controls
    if controls and not controls[name] then controls[name] = branch(conf) end
  end
end

-- A second planet can inherit a whole map, just its control set, or only
-- the entity filter. Detach each path we change, not the noise expressions.
local function map_entry(planet, name, add)
  local map = planet and planet.map_gen_settings
  if not (map and name) then return end
  local controls, filters = map.autoplace_controls, map.autoplace_settings
  local entities = filters and filters.entity
  local rows = entities and entities.settings
  local control_present = controls and controls[name] ~= nil or false
  local entity_present = rows and rows[name] ~= nil or false
  if control_present == add and (not entities or entity_present == add) then return end
  local own = branch(map)
  if control_present ~= add then
    own.autoplace_controls = branch(controls)
    own.autoplace_controls[name] = add and {} or nil
  end
  if entities and entity_present ~= add then
    own.autoplace_settings = branch(filters)
    own.autoplace_settings.entity = branch(entities)
    local entries = branch(rows)
    entries[name] = add and {} or nil
    own.autoplace_settings.entity.settings = entries
  end
  planet.map_gen_settings = own
end

local function needs_fluid(input)
  if angelsmods.ores and angelsmods.ores.enablefluidreq and input.acid_to_mine then return true end
  local uranium = input.name == "uranium-ore" or input.name == "infinite-uranium-ore"
  local keep = uranium and settings.startup["angels-keepuranacid"]
  return keep and keep.value
end

local function mining_particle(input)
  if input.type ~= "item" then return end
  local particles = data.raw["optimized-particle"]
  if input.get and particles and particles[input.get .. "-particle"] then return input.get .. "-particle" end
  local name = input.name .. "-particle"
  if not particles[name] then data:extend({graphics.particle(name, input.tint)}) end
  return name
end

local function placement(input)
  local spec = input.autoplace
  -- The patch set uses the original order, before the resource prefix.
  return {
    name = input.name, order = input.order, base_density = spec.base_density,
    has_starting_area_placement = spec.starting_area,
    regular_rq_factor_multiplier = spec.regular_rq_factor_multiplier,
    starting_rq_factor_multiplier = spec.starting_rq_factor_multiplier,
    base_spots_per_km2 = spec.base_spots_per_km2, random_probability = spec.random_probability,
    random_spot_size_minimum = spec.random_spot_size_minimum,
    random_spot_size_maximum = spec.random_spot_size_maximum,
    additional_richness = spec.additional_richness,
    richness_post_multiplier = spec.richness_post_multiplier or nil,
  }
end

local function configure(input, standalone)
  input.particle = mining_particle(input)
  if input.infinite and angelsmods.ores and angelsmods.ores.yield then
    input.minimum = angelsmods.ores.yield * 15
    input.output_probability = angelsmods.ores.loweryield
  else
    input.minimum = 300
    input.output_probability = 1
  end
  if input.infinite then
    input.normal = 1500
    if standalone then input.maximum = 6000 end
  end
  input.map_grid = input.type == "item"
  if input.type == "fluid" then
    input.order = "d-" .. input.order
    input.highlight = true
    if input.sheet == 1 then
      input.collision_box = {{-4.4, -4.4}, {4.4, 4.4}}
      input.selection_box = {{-2.5, -2.5}, {2.5, 2.5}}
    elseif input.sheet == 2 or input.sheet == 3 then
      input.collision_box = {{-1.4, -1.4}, {1.4, 1.4}}
      input.selection_box = {{-0.5, -0.5}, {0.5, 0.5}}
    end
  else
    input.category = nil
    input.order = "a-" .. input.order
    input.highlight = false
    input.collision_box = {{-0.1, -0.1}, {0.1, 0.1}}
    input.selection_box = {{-0.5, -0.5}, {0.5, 0.5}}
  end
  if needs_fluid(input) then input.acid_amount = input.acid_amount or 10 end
end

local function stage_counts(input)
  if input.type ~= "item" then return {0} end
  if input.infinite == true then return {1} end
  return {15000, 8000, 4000, 2000, 1000, 500, 200, 80}
end

local function register(input, autoplace, standalone)
  local patch = placement(input)
  autoplace.initialize_patch_set(input.name, input.autoplace.starting_area)
  make_control(input)
  generate_presets(input.name)
  if input.planets then
    for _, name in pairs(input.planets) do map_entry(data.raw.planet[name], input.name, true) end
  else
    map_entry(data.raw.planet.nauvis, input.name, true)
  end
  configure(input, standalone)
  local ore = {
    type = "resource", flags = {"placeable-neutral"}, tree_removal_probability = 0.8,
    tree_removal_max_distance = 32 * 32, infinite_depletion_amount = 10, resource_patch_search_radius = 12,
  }
  if input.get then
    local parent = data.raw.resource[input.get]
    input.map_color = table.deepcopy(parent.map_color or input.map_color)
    input.icon_size = parent.icon_size or 64
    if not input.icon then
      if parent.icon then ore.icon = parent.icon end
      if parent.icons then ore.icons = table.deepcopy(parent.icons) end
    end
  elseif not input.icon_size then
    input.icon_size = 64
  end
  if input.icon then ore.icons = {{icon = input.icon, icon_size = input.icon_size}} end
  ore.name = input.name
  if not standalone then ore.subgroup = input.subgroup end
  ore.icon_size = input.icon_size
  ore.category = input.category
  ore.order = input.order
  ore.highlight = input.highlight
  ore.infinite = input.infinite
  ore.minimum = input.minimum
  ore.normal = input.normal
  if standalone then ore.maximum = input.maximum end
  ore.minable = {
    mining_particle = input.particle, mining_time = input.mining_time, fluid_amount = input.acid_amount,
    results = {{
      type = input.type, name = input.output_name, amount_min = input.output_min, amount_max = input.output_max,
      independent_probability = input.output_probability, temperature = input.temperature,
    }},
  }
  ore.collision_box = input.collision_box
  ore.selection_box = input.selection_box
  ore.stage_counts = stage_counts(input)
  ore.stages = graphics.stages(input, standalone)
  ore.stages_effect = graphics.glow(input, standalone)
  ore.effect_animation_period = input.gfx_ani_per
  ore.effect_animation_period_deviation = input.gfx_ani_dev
  ore.effect_darkness_multiplier = input.gfx_dark_mul
  ore.min_effect_alpha = input.gfx_alpha_min
  ore.max_effect_alpha = input.gfx_alpha_max
  ore.map_color = input.map_color
  ore.map_grid = input.map_grid
  ore.autoplace = autoplace.resource_autoplace_settings(patch)
  data:extend({ore})
  input.created_resource = data.raw.resource[input.name]
end

local function control_names(resource)
  local normalized = resource:gsub("-", "_")
  if normalized == resource then return {resource} end
  return {resource, normalized}
end

local function used_off_nauvis(resource, names)
  for key, planet in pairs(data.raw.planet or {}) do
    local map = key ~= "nauvis" and planet.map_gen_settings
    if map then
      local entities = map.autoplace_settings and map.autoplace_settings.entity
      if entities and entities.settings and entities.settings[resource] then return true end
      local controls = map.autoplace_controls
      if controls then
        for _, name in ipairs(names) do
          if controls[name] or controls[planet.name .. "_" .. name] then return true end
        end
      end
    end
  end
  return false
end

local function infinite_resource(store, resource)
  local conventional = "infinite-" .. resource
  -- Registrations which were skipped or replaced do not own a matching ID.
  if not store[conventional] and data.raw.resource[conventional] and not resource:match("^bob%-") then return conventional end
  for name, spec in pairs(store) do
    if spec.infinite and spec.get == resource and spec.created_resource
        and spec.created_resource == data.raw.resource[name] then return name end
  end
end

local function remove_prototype(resource, names)
  if used_off_nauvis(resource, names) then return true end
  data.raw.resource[resource] = nil
  data.raw["autoplace-control"][resource] = nil
  return false
end

local function remove_placement(resource, names, keep)
  for _, preset in pairs(data.raw["map-gen-presets"].default) do
    local controls = preset and preset.basic_settings and preset.basic_settings.autoplace_controls
    if controls then controls[resource] = nil end
  end
  map_entry(data.raw.planet and data.raw.planet.nauvis, resource, false)
  if not keep then
    for planet in pairs(data.raw.planet or {}) do
      for _, name in ipairs(names) do data.raw["autoplace-control"][planet .. "_" .. name] = nil end
    end
  end
end

return function(api, autoplace, standalone)
  function api.add_resource(action, input)
    if action == "make" or action == "update" then
      local store = api.store[action]
      if not store[input.name] then store[input.name] = input end
    end
  end

  function api.make_resource()
    -- Several mods run the same queue. Do not construct placement and
    -- prototype tables for earlier registrations or inactive entries.
    for _, input in pairs(api.store.make) do
      if not input.inactive and not data.raw.resource[input.name] and (not input.get or data.raw.resource[input.get]) then
        register(input, autoplace, standalone)
      end
    end
  end

  function api.remove_resource(resource)
    local names = control_names(resource)
    local keep = remove_prototype(resource, names)
    local core = infinite_resource(api.store.make, resource)
    local core_names = core and control_names(core)
    local keep_core = core and remove_prototype(core, core_names)
    remove_placement(resource, names, keep)
    if core then remove_placement(core, core_names, keep_core) end
    for _, store in pairs(api.store) do
      if store[resource] and not keep then store[resource].inactive = true end
      if core and store[core] and not keep_core then store[core].inactive = true end
    end
  end

  function api.set_index()
    -- An external Bob parent may not be registered in either store.
    local ids, count = {}, 0
    for _, store in pairs(api.store) do
      for _, input in pairs(store) do
        if not input.inactive and input.autoplace then
          local root = input.get or input.name
          if not ids[root] then count = count + 1; ids[root] = count end
          input.autoplace.resource_index = ids[root]
        end
      end
    end
  end

  function api.update_autoplace()
    for _, store in pairs(api.store) do
      for _, input in pairs(store) do
        if not input.inactive then
          input.richness_post_multiplier = input.infinite and 1 / 20 or 1
          local ore = data.raw.resource[input.name]
          local owned = store ~= api.store.make or input.created_resource == ore
          if owned and ore and ore.minable and needs_fluid(input) then
            local fluid = data.raw.fluid[input.acid_to_mine] or data.raw.fluid["sulfuric-acid"]
            if fluid then
              local mining = branch(ore.minable)
              input.acid_req, mining.required_fluid = fluid.name, fluid.name
              mining.fluid_amount = input.acid_amount or mining.fluid_amount or 10
              ore.minable = mining
            end
          end
        end
      end
    end
  end

  function api.update_resource()
    local total, starts, region = 0, 0, 1024
    for _, store in pairs(api.store) do
      for _, input in pairs(store) do
        if not input.inactive then
          if input.name then total = total + 1 end
          if input.autoplace and input.autoplace.starting_area then starts = starts + 1 end
          region = region + (region <= 1536 and 32 or 16)
        end
      end
    end
    api.set_index()
    -- Keep Angel's public data-stage counters and debug entry point.
    regular_resource_count = total
    starting_resource_count = starts
    starting_size = starts * 30
    region_size = region
    api.update_autoplace()
  end

  function api.index_check()
    api.test = {}
    for _, store in pairs(api.store) do
      for _, input in pairs(store) do
        if not input.inactive then api.test[input.name] = input.autoplace.resource_index end
      end
    end
    log(serpent.block(api.test))
    log(serpent.block("regular_resource_count = " .. regular_resource_count))
    log(serpent.block("starting_resource_count = " .. starting_resource_count))
    log(serpent.block("starting_size = " .. starting_size))
    log(serpent.block("region_size = " .. region_size))
  end
end
