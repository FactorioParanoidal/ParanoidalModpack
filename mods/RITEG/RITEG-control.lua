local mod_name = "__RITEG__"
local ln_2 = 0.69314718
local heater_name = "RITEG-heater"
local rtg_names_list = { 'RITEG-1', 'RITEG-cyan', 'RITEG-breeder' }
local RTG_prop =
{
  ['RITEG-1'] = { energy = 40 * 10 ^ 9 },      -- 40 GJ
  ['RITEG-cyan'] = { energy = 200 * 10 ^ 9 },  -- 200 GJ
  ['RITEG-breeder'] = { energy = 40 * 10 ^ 9 } -- 40GJ
}

-- everything is local, writing into the top scope of control.lua is not allowed

-- Derived membership for bursts of builds. Rebuild lazily after load or removal;
-- only the ordered storage list determines service and decay.
local built_units
local on_tick
local function update_tick_listener()
  script.on_event(defines.events.on_tick, (storage.total_rtgs or 0) > 0 and on_tick or nil)
end

local function is_rtg_name(name)
  for _, rtg_name in pairs(rtg_names_list) do
    if name == rtg_name then return true end
  end
  return false
end

local function add_glow(entity)
  -- the object is kept, otherwise a second glow is drawn every time the mod
  -- configuration changes and the old ones stay forever
  return rendering.draw_light
  {
    sprite = "utility/light_small",
    surface = entity.surface,
    target = entity
  }
end

-- the hidden heat source under the RITEG, only there with the freezing mechanic
local function add_heater(entity)
  if not prototypes.entity[heater_name] then return nil end
  local heater = entity.surface.create_entity
  {
    name = heater_name,
    position = entity.position,
    force = entity.force,
    create_build_effect_smoke = false
  }
  if heater then
    heater.destructible = false
    heater.temperature = 100
  end
  return heater
end

local function drop_rtg_extras(rtg)
  if rtg.render_obj and rtg.render_obj.valid then rtg.render_obj.destroy() end
  if rtg.heater and rtg.heater.valid then rtg.heater.destroy() end
  rtg.render_obj = nil
  rtg.heater = nil
end

local function try_init()
  storage.rtgs = storage.rtgs or {}
  storage.tick_id = storage.tick_id or 1
  storage.total_rtgs = storage.total_rtgs or 0
  storage.retired_rtgs = storage.retired_rtgs or {}
end

local threshold_setting = mod_name .. "autodeconstruct-health-threshold"
local function update_settings()
  storage.threshold = settings.global[threshold_setting].value
end

local function update_ritegs()
  for _, rtg in pairs(storage.rtgs) do
    local entity = rtg.entity
    if entity and entity.valid then
      rtg.health_threshold = entity.max_health * storage.threshold / 100
    end
  end
end

local function update_recipes()
  for _, force in pairs(game.forces) do
    force.reset_technology_effects()
  end
end

local function power_of_RITEG(rtg, tick)
  return rtg.first_power / (2 ^ ((tick - rtg.first_tick) / (rtg.half_life * 60))) / 60
end

local function make_rtg_prototype(data)
  local entity = data.entity
  local quality_multiplier = 1.0 + (entity.quality.level * 0.3)
  local rtg = {
    name = data.name,
    first_tick = data.tick,
    first_energy = RTG_prop[data.name].energy * quality_multiplier, -- 40 GJ
    entity = entity,
    first_power = (entity.health * 10 ^ 3),                         -- 600 kW
    health_threshold = entity.max_health * storage.threshold / 100,
    pause_to_tick = data.tick + 120
  }
  rtg.half_life = rtg.first_energy * ln_2 / rtg.first_power
  rtg.power = power_of_RITEG(rtg, data.tick)
  rtg.render_obj = add_glow(entity)
  rtg.heater = add_heater(entity)
  return rtg
end

-- Reconcile membership and accessories, but never restart a live unit's decay clock.
local function rebuild_rtg_table()
  local previous, by_unit, kept, rebuilt = storage.rtgs, {}, {}, {}
  for _, rtg in ipairs(previous) do
    local e = rtg.entity
    local unit = e and e.valid and e.unit_number
    if unit then
      local old = by_unit[unit]
      if not old or old.first_tick > rtg.first_tick then by_unit[unit] = rtg end
    end
  end
  for _, surface in pairs(game.surfaces) do
    for _, rtg_name in pairs(rtg_names_list) do
      if prototypes.entity[rtg_name] then
        for _, entity in ipairs(surface.find_entities_filtered { name = rtg_name }) do
          if not storage.retired_rtgs[entity.unit_number] then
            local rtg = by_unit[entity.unit_number]
            if rtg and rtg.entity == entity then
              kept[rtg] = true
              rtg.health_threshold = entity.max_health * storage.threshold / 100
              if not (rtg.render_obj and rtg.render_obj.valid) then rtg.render_obj = add_glow(entity) end
              if not (rtg.heater and rtg.heater.valid) then rtg.heater = add_heater(entity) end
            else
              rtg = make_rtg_prototype { name = rtg_name, tick = game.tick, entity = entity }
            end
            rebuilt[#rebuilt + 1] = rtg
          end
        end
      end
    end
  end
  for _, rtg in ipairs(previous) do if not kept[rtg] then drop_rtg_extras(rtg) end end
  built_units = nil
  storage.rtgs, storage.total_rtgs = rebuilt, #rebuilt
  storage.tick_id = math.min(storage.tick_id, math.max(1, #rebuilt))

  -- A heat-interface has a unit_number. Match the retained heaters by ID rather than
  -- testing each heater against every generator; the generator's service order stays intact.
  if not prototypes.entity[heater_name] then return end
  local heaters = {}
  for _, rtg in ipairs(rebuilt) do
    local heater = rtg.heater
    if heater and heater.valid then heaters[heater.unit_number] = true end
  end
  for _, surface in pairs(game.surfaces) do
    for _, heater in pairs(surface.find_entities_filtered { name = heater_name }) do
      if not heaters[heater.unit_number] then heater.destroy() end
    end
  end
end

local function remove_rtg(tick_id)
  local rtg = storage.rtgs[tick_id]
  if rtg then drop_rtg_extras(rtg) end
  built_units = nil
  table.remove(storage.rtgs, tick_id)
  storage.total_rtgs = storage.total_rtgs - 1
  if storage.total_rtgs == 0 then update_tick_listener() end
end

local function onBuildHandler(event)
  local entity = event.entity
  if not (entity and entity.valid) then return end
  local unit = entity.unit_number
  if unit then
    if storage.retired_rtgs and storage.retired_rtgs[unit] then return end
    if not built_units then
      built_units = {}
      for _, rtg in ipairs(storage.rtgs) do
        local e = rtg.entity
        local id = e and e.valid and e.unit_number
        if id then built_units[id] = e end
      end
    end
    if built_units[unit] == entity then return end
  else
    for _, rtg in ipairs(storage.rtgs) do
      if rtg.entity == entity then return end
    end
  end
  table.insert(storage.rtgs, make_rtg_prototype { name = entity.name, tick = game.tick, entity = entity })
  if unit then built_units[unit] = entity end
  storage.total_rtgs = storage.total_rtgs + 1
  if storage.total_rtgs == 1 then update_tick_listener() end
end

local function onMinedHandler(event)
  local buffer = event.buffer
  if not buffer then return end
  for i = 1, #buffer do
    buffer[i].health = 1
  end
end

local function replace_rtg(entity)
  return entity.surface.create_entity {
    name = 'entity-ghost', position = entity.position,
    force = entity.force, inner_name = entity.name, quality = entity.quality
  }
end

script.on_event(defines.events.on_object_destroyed, function(event)
  local retired = storage.retired_rtgs
  if retired and retired[event.useful_id] == event.registration_number then retired[event.useful_id] = nil end
end)

script.on_init(function()
  try_init()
  update_settings()
  update_recipes()
  update_tick_listener()
end)

script.on_configuration_changed(function()
  try_init()
  update_settings()
  rebuild_rtg_table()
  update_tick_listener()
end)

script.on_load(update_tick_listener)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  if event.setting ~= threshold_setting then return end
  update_settings()
  update_ritegs()
end)

local build_filter = {}
for _, rtg_name in pairs(rtg_names_list) do
  table.insert(build_filter, { filter = "name", name = rtg_name })
end

script.on_event(defines.events.on_built_entity, onBuildHandler, build_filter)
script.on_event(defines.events.on_robot_built_entity, onBuildHandler, build_filter)
script.on_event(defines.events.script_raised_revive, onBuildHandler, build_filter)
if defines.events.on_space_platform_built_entity then
  script.on_event(defines.events.on_space_platform_built_entity, onBuildHandler, build_filter)
end

script.on_event(defines.events.on_player_mined_entity, onMinedHandler, build_filter)
script.on_event(defines.events.on_robot_mined_entity, onMinedHandler, build_filter)
if defines.events.on_space_platform_mined_entity then
  script.on_event(defines.events.on_space_platform_mined_entity, onMinedHandler, build_filter)
end

on_tick = function()
  if storage.total_rtgs == 0 then return end
  local tick_id = storage.tick_id
  if tick_id > storage.total_rtgs then
    tick_id = 1
    storage.tick_id = 1
  end

  local rtg = storage.rtgs[tick_id]
  if not (rtg and rtg.entity and rtg.entity.valid) then
    remove_rtg(tick_id)
    return
  end

  local tick = game.tick
  if tick < (rtg.pause_to_tick or 0) then
    storage.tick_id = tick_id + 1
    return
  end

  local power = power_of_RITEG(rtg, tick)
  local entity = rtg.entity
  entity.power_production = power
  rtg.power = power

  -- the heat source is topped up while its RITEG is alive
  if rtg.heater and rtg.heater.valid then
    rtg.heater.temperature = 100
  end

  local power_was = rtg.power_was or (entity.health * (50 / 3))
  if power_was > power then
    local last_update_tick = rtg.last_update_tick or (tick - 1)
    local pause = tick - last_update_tick
    rtg.last_update_tick = tick
    rtg.pause_to_tick = tick + pause
    rtg.power_was = math.floor(power)
    local health_was = math.floor(power / (50 / 3))
    if entity.health > health_was then
      entity.health = health_was
    end
  end

  local threshold_health = rtg.health_threshold or 60
  if entity.health < threshold_health and (entity.to_be_deconstructed() or entity.order_deconstruction(entity.force))
      and entity.valid then
    local replacement = replace_rtg(entity)
    if replacement and replacement.valid then
      local unit = entity.unit_number
      if unit then
        storage.retired_rtgs = storage.retired_rtgs or {}
        storage.retired_rtgs[unit] = script.register_on_object_destroyed(entity)
      end
      remove_rtg(tick_id)
      return
    end
  end

  storage.tick_id = tick_id + 1
end
