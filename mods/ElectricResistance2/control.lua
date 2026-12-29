local RESISTOR = "hidden-electric-resistance"
local SEASON_KW = require("seasons")
local BASE_KW = settings.startup["electric-resistance-power-consumption"].value
local E = defines.events
local REVISION = 4
local pole_filter = {{filter = "type", type = "electric-pole"}}

local function nb_season()
  local api = remote.interfaces.NightBrightness
  if not (api and api.get_season) then return nil end
  local ok, key = pcall(remote.call, "NightBrightness", "get_season")
  if ok and SEASON_KW[key] then return key end
end

local function kw_on(surface)
  return surface.name == "nauvis" and SEASON_KW[storage.season] or BASE_KW
end

local function usage_on(surface)
  return kw_on(surface) * 1000 / 60 -- joules per tick
end

-- The proxy poles of compounds and raised rails must not be billed twice.
local eligible = {}
local function visible(pole)
  local name = pole.name
  if eligible[name] == nil then
    local proto = pole.prototype
    eligible[name] = not (proto.hidden or proto.has_flag("not-on-map"))
  end
  return eligible[name]
end

-- Both sides have destruction registrations. Clear the reverse edge *before*
-- destroying the interface: a delayed notification must never rebuild a retired load.
local function detach(pair)
  if pair.load_id then storage.owner[pair.load_id] = nil end
  local load = pair.load
  pair.load, pair.load_id = nil, nil
  if load and load.valid then load.destroy() end
end

local function retire(id)
  local pair = storage.poles[id]
  if pair then
    storage.poles[id] = nil
    detach(pair)
  end
end

local function connect(id, pair, usage)
  local pole = pair.pole
  if not pole.valid then return retire(id) end
  local surface, position = pole.surface, pole.position
  local load = pair.load
  if load and load.valid and load.surface == surface then
    local old = load.position
    if (old.x ~= position.x or old.y ~= position.y) and not load.teleport(position, nil, false, false) then
      detach(pair)
    end
  else
    detach(pair)
  end
  if not pair.load then
    load = surface.create_entity{
      name = RESISTOR, position = position, force = pole.force,
      snap_to_grid = false, create_build_effect_smoke = false,
    }
    if not (load and load.valid) then return end
    pair.load = load
    pair.load_id = script.register_on_object_destroyed(load)
    storage.owner[pair.load_id] = id
  end
  load.destructible = false
  if load.force ~= pole.force then load.force = pole.force end
  load.power_usage = usage or usage_on(surface)
end

local function track(pole, usage)
  if storage.revision ~= REVISION or not (pole and pole.valid and pole.type == "electric-pole" and visible(pole)) then return end
  local id = script.register_on_object_destroyed(pole)
  local pair = storage.poles[id] or {pole = pole}
  storage.poles[id] = pair
  connect(id, pair, usage)
  return id
end

local function on_built(event) track(event.entity) end
local function on_removed(event)
  local pole = event.entity
  if storage.revision == REVISION and pole and pole.valid and pole.type == "electric-pole" and visible(pole) then
    retire(script.register_on_object_destroyed(pole))
  end
end

for _, event in ipairs({E.on_built_entity, E.on_robot_built_entity, E.script_raised_built,
                        E.script_raised_revive, E.script_raised_teleported}) do
  script.on_event(event, on_built, pole_filter)
end
for _, event in ipairs({E.on_player_mined_entity, E.on_robot_mined_entity, E.script_raised_destroy}) do
  script.on_event(event, on_removed, pole_filter)
end
script.on_event(E.on_space_platform_built_entity, on_built)
script.on_event(E.on_space_platform_mined_entity, on_removed)
script.on_event(E.on_entity_cloned, function(event)
  local entity = event.destination
  if not (entity and entity.valid) then return end
  if entity.name == RESISTOR then
    entity.destroy() -- each cloned pole creates its own load, in either clone order
  else
    track(entity)
  end
end, {{filter = "type", type = "electric-pole"}, {filter = "name", name = RESISTOR}})

-- A dying pole can still be saved by another handler. Retire on confirmed destruction.
script.on_event(E.on_object_destroyed, function(event)
  if storage.revision ~= REVISION then return end
  local id = event.registration_number
  local owner = storage.owner[id]
  if not owner then return retire(id) end
  storage.owner[id] = nil
  local pair = storage.poles[owner]
  if pair and pair.load_id == id then
    pair.load, pair.load_id = nil, nil
    connect(owner, pair)
  end
end)

local function resync()
  local rebuild = storage.revision ~= REVISION or storage.base_kw ~= BASE_KW
  if rebuild then
    storage.poles, storage.owner = {}, {}
    storage.revision, storage.base_kw = REVISION, BASE_KW
  end
  storage.season = nb_season()
  -- Only an incremental resync can leave old pairs to retire.
  local seen = not rebuild and {}
  for _, surface in pairs(game.surfaces) do
    if rebuild then
      -- Older buffers and flow limits were fixed when the load was created.
      for _, load in pairs(surface.find_entities_filtered{name = RESISTOR}) do load.destroy() end
    end
    local usage = usage_on(surface)
    for _, pole in pairs(surface.find_entities_filtered{type = "electric-pole"}) do
      local id = track(pole, usage)
      if seen and id then seen[id] = true end
    end
  end
  if not seen then return end
  for id in pairs(storage.poles) do
    if not seen[id] then retire(id) end
  end
end

local function apply_season(surface)
  if not surface then return end
  local usage = usage_on(surface)
  for _, load in pairs(surface.find_entities_filtered{name = RESISTOR}) do load.power_usage = usage end
end

script.on_init(resync)
script.on_configuration_changed(resync)
script.on_event(E.on_surface_renamed, function(event)
  if event.old_name == "nauvis" or event.new_name == "nauvis" then
    apply_season(game.get_surface(event.surface_index))
  end
end)
script.on_nth_tick(60, function()
  if storage.revision ~= REVISION then return resync() end
  local season = nb_season()
  if season ~= storage.season then
    storage.season = season
    apply_season(game.surfaces.nauvis)
  end
end)

-- Read-only interface used by EvoUi.
remote.add_interface("ElectricResistance2", {
  get_season_kw = function(season) return SEASON_KW[season] end,
  get_kw = function(surface_index)
    local surface = game.get_surface(surface_index or "nauvis")
    return surface and kw_on(surface) or BASE_KW
  end,
})
