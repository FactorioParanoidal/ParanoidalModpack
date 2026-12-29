-- Ore Radar: each radar has a mode chosen in a panel next to the radar's window. In the resource
-- mode (default) a completed scan reveals a generated chunk with resources; in the signal mode it
-- marks an undiscovered ruin of AbandonedRuins-paranoidal; in the survey mode RSO Reforged marks on
-- the map the nearest field the force has not charted yet. The last two fall back to ore.
local WORK_PER_TICK = 8
local SCANS_PER_TICK = 4
local MAX_DELETIONS_PER_JOB = 64
-- Random picks per ore scan: depleted chunks are dropped, chunks unknown to the force are preferred.
local PICKS_PER_SCAN = 8
local RUINS = "AbandonedRuins-paranoidal"
local RSO = "RSO"
local SURVEY = "survey"
local NAME = "ore-radar"
local FRAME = "ore-radar-mode"
local requests = require("requests")
-- storage.modes[unit number] = true for radars in the signal mode, "survey" in the survey mode;
-- absent means resources.
local on_tick
local ticking = false

local function queue()
  return {first = 1, last = 0}
end

local function push(q, value)
  q.last = q.last + 1
  q[q.last] = value
end

local function pop(q)
  local value = q[q.first]
  q[q.first] = nil
  q.first = q.first + 1
  if q.first > q.last then q.first, q.last = 1, 0 end
  return value
end

local function pending()
  return storage.work and (storage.work.last > 0 or storage.scans.last > 0)
end

local function set_ticking(want)
  if ticking == want then return end
  script.on_event(defines.events.on_tick, want and on_tick or nil)
  ticking = want
end

local function key(p)
  return p.x .. ":" .. p.y
end

local function area(p, bounds)
  local x, y = p.x * 32, p.y * 32
  bounds = bounds or {{}, {}}
  bounds[1][1], bounds[1][2] = x, y
  bounds[2][1], bounds[2][2] = x + 32, y + 32
  return bounds
end

-- Only this synchronous count sees the scratch bounds. Charting gets its own
-- inclusive box and can raise events without exposing or reusing this one.
local resource_filter = {area = {{}, {}}, type = "resource", limit = 1}
local function has_resource(surface, position)
  area(position, resource_filter.area)
  return surface.count_entities_filtered(resource_filter) > 0
end

local function remove_chunk(index, position)
  local k = key(position)
  local i = index.lookup[k]
  if not i then return end
  local n = #index.chunks
  if i ~= n then
    local last = index.chunks[n]
    index.chunks[i] = last
    index.lookup[key(last)] = i
  end
  index.chunks[n] = nil
  index.lookup[k] = nil
end

local function get_index(surface_index)
  local index = storage.surfaces[surface_index]
  if not index then
    index = {chunks = {}, lookup = {}, ready = true, pending = 0}
    storage.surfaces[surface_index] = index
  end
  return index
end

local function index_chunk(surface, position, index)
  if not surface.is_chunk_generated(position) then return end
  index = index or get_index(surface.index)
  if has_resource(surface, position) then
    local k = key(position)
    if not index.lookup[k] then
      index.chunks[#index.chunks + 1] = {x = position.x, y = position.y}
      index.lookup[k] = #index.chunks
    end
  else
    remove_chunk(index, position)
  end
end

local function work_step(q, job, surface)
  if not surface then pop(q); return end
  -- Clearing a surface invalidates work for its previous resource index.
  local index = storage.surfaces[job.surface_index]
  if job.index and index ~= job.index then pop(q); return end
  if job.iterator then
    if not job.iterator.valid then job.index.ready = true; pop(q); return end
    local position = job.iterator()
    if position then
      index_chunk(surface, position, index)
    else
      job.index.ready = true
      pop(q)
    end
  elseif job.positions then
    local position = job.positions[job.cursor]
    -- Old queues have no index reference. Never erase a regenerated chunk
    -- on behalf of an old deletion; its generation job owns the next update.
    if index and not surface.is_chunk_generated(position) then remove_chunk(index, position) end
    job.cursor = job.cursor + 1
    if job.cursor > #job.positions then pop(q) end
  else
    index_chunk(surface, job.position, index)
    job.index.pending = job.index.pending - 1
    pop(q)
  end
end

local function chart_chunk(force, surface, position)
  -- chart's upper bound is inclusive; stop inside this chunk.
  local bounds = area(position)
  bounds[2][1], bounds[2][2] = bounds[2][1] - 1, bounds[2][2] - 1
  force.chart(surface, bounds)
end

local function reveal_ore(surface, force, index)
  local fallback
  for _ = 1, PICKS_PER_SCAN do
    local count = #index.chunks
    if count == 0 then break end
    local position = index.chunks[math.random(count)]
    -- Keep every draw. The fallback was already checked in this scan; no world
    -- change or remote call intervenes before we either chart or try another pick.
    if position ~= fallback then
      if not surface.is_chunk_generated(position) or not has_resource(surface, position) then
        -- Swap with the last entry instead of shifting a potentially large ore index.
        remove_chunk(index, position)
      elseif not force.is_chunk_charted(surface, position) then
        chart_chunk(force, surface, position)
        return true
      else
        fallback = fallback or position
      end
    end
  end
  -- Every pick was already known: refresh one of them, as the 1.1 radar did.
  if fallback then chart_chunk(force, surface, fallback) end
  return fallback ~= nil
end

local function reveal_ruin(surface, force)
  local interface = remote.interfaces[RUINS]
  if not (interface and interface.signal_ruin) then return false end
  local position = remote.call(RUINS, "signal_ruin", surface.index, force.index)
  if not (type(position) == "table" and type(position.x) == "number" and type(position.y) == "number"
      and surface.valid and force.valid) then return false end
  chart_chunk(force, surface, {x = math.floor(position.x / 32), y = math.floor(position.y / 32)})
  if not (surface.valid and force.valid) then return true end
  force.print({"ore-radar.unusual-signal",
    string.format("[gps=%d,%d,%s]", math.floor(position.x), math.floor(position.y), surface.name)})
  return true
end

local function modes()
  storage.modes = storage.modes or {}
  return storage.modes
end

-- false (resources), true (signals) or "survey"
local function mode_of(entity)
  return storage.modes ~= nil and storage.modes[entity.unit_number] or false
end

requests.setup(mode_of)

local function scan_step()
  -- A table entry is a scan kept while its ore index was being built; older saves store the radar.
  local entry = pop(storage.scans)
  if type(entry) ~= "table" then entry = {radar = entry} end
  local radar = entry.radar
  if not (radar and radar.valid and radar.name == NAME) then return true end
  local surface, force = radar.surface, radar.force
  if not requests.matches(entry, surface, force) then return true end
  local mode, tried_mode = mode_of(radar), false
  if entry.order and (mode~=SURVEY or requests.withdrawn(entry,radar)) then
    entry.order=nil; entry.tried_survey=true
    requests.cancel(radar,true)
    if not (radar.valid and surface.valid and force.valid and radar.force==force and radar.surface==surface) then return true end
  end
  -- Old saves only recorded whether either remote mode was attempted. Keep
  -- that decision. New paid scans may try each distinct mode at most once.
  if mode and not entry.tried then
    if mode == SURVEY and not entry.tried_survey then
      entry.tried_survey, tried_mode = true, true
      if requests.scan(entry, surface, force) then return true end
    elseif mode == true and not entry.tried_signal then
      entry.tried_signal, tried_mode = true, true
      if reveal_ruin(surface, force) then return true end
    end
    if not (radar.valid and surface.valid and force.valid and radar.force == force and radar.surface == surface) then return true end
  end
  local index = storage.surfaces[surface.index]
  if index and (not index.ready or (#index.chunks == 0 and index.pending > 0)) then
    -- Keep the paid scan in rotation. A readiness-only probe should not
    -- slow down the very index it is waiting for; remote mode attempts still cost work.
    push(storage.scans, entry)
    return tried_mode
  end
  -- The last indexed chunk may have been depleted or deleted since the
  -- readiness check. If generation work is still queued, keep the same paid
  -- scan (and its remote attempts). The probes above still cost a work slot.
  if index and not reveal_ore(surface, force, index) and #index.chunks == 0 and index.pending > 0 then
    push(storage.scans, entry)
  end
  return true
end

on_tick = function()
  local remaining = WORK_PER_TICK
  local attempts = math.min(SCANS_PER_TICK, storage.scans.last - storage.scans.first + 1)
  for _ = 1, attempts do
    if scan_step() then remaining = remaining - 1 end
  end
  -- No remote calls or chart events in this read-only pass over the world.
  -- Reuse the surface only for consecutive jobs, never across ticks or scans.
  local q, surface_index, surface = storage.work
  for _ = 1, remaining do
    if q.last == 0 then break end
    local job = q[q.first]
    if surface_index ~= job.surface_index then
      surface_index = job.surface_index
      surface = game.get_surface(surface_index)
    end
    work_step(q, job, surface)
  end
  if not pending() then set_ticking(false) end
end

local function rebuild()
  modes()
  storage.surfaces = {}
  storage.work = queue()
  storage.scans = storage.scans or queue()
  for _, surface in pairs(game.surfaces) do
    local id = surface.index
    local index = get_index(id)
    index.ready = false
    push(storage.work, {surface_index = id, iterator = surface.get_chunks(), index = index})
  end
  set_ticking(not not pending())
end

script.on_init(rebuild)
script.on_load(function()
  set_ticking(not not pending())
end)

script.on_event(defines.events.on_chunk_generated, function(event)
  local id = event.surface.index
  local index = get_index(id)
  index.pending = index.pending + 1
  push(storage.work, {surface_index = id, position = event.position, index = index})
  set_ticking(true)
end)

script.on_event(defines.events.on_sector_scanned, function(event)
  if not event.radar.valid then return end
  push(storage.scans, requests.paid(event.radar,mode_of(event.radar)))
  set_ticking(true)
end, {{filter = "name", name = NAME}})

-- Mode panel ---------------------------------------------------------------------------------
-- Factorio 2.1.7 gives radars their own window (defines.relative_gui_type.radar_gui), which replaced
-- the standalone window the 2.0 version opened on a click. The mode panel is a relative GUI anchored
-- to the right of the radar window of ore radars; it is built when the window opens.
-- storage.open[player index] is the radar shown to the player.

local function ruins_available()
  local interface = remote.interfaces[RUINS]
  return interface ~= nil and interface.signal_ruin ~= nil
end

local function survey_available()
  local interface = remote.interfaces[RSO]
  return interface ~= nil and (interface.survey_forecast ~= nil or interface.forecast ~= nil)
end

local function is_radar(entity)
  return entity and entity.valid and entity.name == NAME and entity.unit_number ~= nil
end

local function can_operate(player, entity)
  return player and player.valid and player.connected and is_radar(entity)
    and (entity.force == player.force or entity.force.get_friend(player.force))
end

local function close_window(player_index, player)
  if storage.open then storage.open[player_index] = nil end
  player = player or game.get_player(player_index)
  if not (player and player.valid) then return end
  local frame = player.gui.relative[FRAME]
  if frame and frame.valid then frame.destroy() end
end

local function update_window(player, entity)
  local frame = player.gui.relative[FRAME]
  if not (frame and frame.valid) then return end
  local mode = mode_of(entity)
  frame.inner.resources.state = mode == false
  frame.inner.signals.state = mode == true
  frame.inner.survey.state = mode == SURVEY
  requests.draw(player,entity,frame.inner)
end

local function open_window(player, entity)
  close_window(player.index, player)
  local available = ruins_available()
  local frame = player.gui.relative.add{type = "frame", name = FRAME, direction = "vertical",
    caption = {"ore-radar.mode-caption"}, anchor = {gui = defines.relative_gui_type.radar_gui,
    position = defines.relative_gui_position.right, name = NAME}}
  local inner = frame.add{type = "frame", name = "inner", style = "inside_shallow_frame_with_padding",
    direction = "vertical"}
  inner.add{type = "radiobutton", name = "resources", state = true, caption = {"ore-radar.mode-resources"},
    tooltip = {"ore-radar.mode-resources-tooltip"}, tags = {ore_radar_mode = false}}
  inner.add{type = "radiobutton", name = "signals", state = false, caption = {"ore-radar.mode-signals"},
    tooltip = available and {"ore-radar.mode-signals-tooltip"} or {"ore-radar.mode-signals-unavailable"},
    enabled = available, tags = {ore_radar_mode = true}}
  local survey = survey_available()
  inner.add{type = "radiobutton", name = "survey", state = false, caption = {"ore-radar.mode-survey"},
    tooltip = survey and {"ore-radar.mode-survey-tooltip"} or {"ore-radar.mode-survey-unavailable"},
    enabled = survey, tags = {ore_radar_mode = SURVEY}}
  storage.open = storage.open or {}
  storage.open[player.index] = entity
  update_window(player, entity)
end

script.on_configuration_changed(function(event)
  -- Optional interfaces may have changed without a change of radar version.
  for _, player in pairs(game.players) do
    local old = player.gui.screen[FRAME]
    if old then old.destroy() end
    local entity = storage.open and storage.open[player.index]
    if can_operate(player, entity) and player.opened == entity then open_window(player, entity)
    else close_window(player.index, player) end
  end
  if not storage.surfaces or event.mod_changes[script.mod_name] then rebuild() end
end)

local function set_mode(entity, mode)
  if not is_radar(entity) then return end
  if mode ~= SURVEY then requests.cancel(entity) end
  if mode then
    modes()[entity.unit_number] = mode
    script.register_on_object_destroyed(entity)
  elseif storage.modes then
    storage.modes[entity.unit_number] = nil
  end
  for player_index, opened in pairs(storage.open or {}) do
    local player = game.get_player(player_index)
    if not can_operate(player, opened) or player.opened ~= opened then
      close_window(player_index, player)
    elseif opened == entity then
      update_window(player, entity)
    end
  end
end

script.on_event(defines.events.on_gui_opened, function(event)
  local entity = event.entity
  if not is_radar(entity) then return end
  local player = game.get_player(event.player_index)
  if not can_operate(player, entity) then
    close_window(event.player_index, player)
    return
  end
  open_window(player, entity)
end)

script.on_event(defines.events.on_gui_closed, function(event)
  local opened = storage.open and storage.open[event.player_index]
  if opened and (not opened.valid or event.entity == opened) then close_window(event.player_index) end
end)

script.on_event({defines.events.on_player_left_game, defines.events.on_player_removed,
  defines.events.on_player_changed_force, defines.events.on_player_changed_surface,
  defines.events.on_player_died, defines.events.on_player_controller_changed}, function(event)
  if storage.open and storage.open[event.player_index] then close_window(event.player_index) end
end)

script.on_event(defines.events.on_force_friends_changed, function(event)
  if event.added then return end
  for index, entity in pairs(storage.open or {}) do
    local player = game.get_player(index)
    if not can_operate(player, entity) then close_window(index, player) end
  end
end)

script.on_event(defines.events.on_gui_checked_state_changed, function(event)
  if not event.element.valid then return end
  local mode = event.element.tags.ore_radar_mode
  if mode == nil then return end
  local player = game.get_player(event.player_index)
  local entity = storage.open and storage.open[event.player_index]
  if not can_operate(player, entity) or player.opened ~= entity then
    close_window(event.player_index, player)
    return
  end
  local frame = player.gui.relative[FRAME]
  if not (frame and frame.valid and event.element.parent == frame.inner) then return end
  if not event.element.state or (mode == true and not ruins_available())
      or (mode == SURVEY and not survey_available()) then
    update_window(player, entity)
    return
  end
  if mode == false or mode == true or mode == SURVEY then set_mode(entity, mode) end
end)

script.on_event(defines.events.on_object_destroyed, function(event)
  if storage.modes and event.type == defines.target_type.entity and event.useful_id then
    storage.modes[event.useful_id] = nil
    requests.forget(event.useful_id)
  end
end)

-- Copy-paste, cloning and blueprints keep the mode.
script.on_event(defines.events.on_entity_settings_pasted, function(event)
  local source, destination = event.source, event.destination
  if is_radar(source) and is_radar(destination) and can_operate(game.get_player(event.player_index), destination) then
    set_mode(destination, mode_of(source))
  end
end)

script.on_event(defines.events.on_entity_cloned, function(event)
  if is_radar(event.source) then set_mode(event.destination, mode_of(event.source)) end
end, {{filter = "name", name = NAME}})

local function on_built(event)
  local tags = event.tags
  if not tags then return end
  if tags.ore_radar_survey == true then set_mode(event.entity, SURVEY)
  elseif tags.ore_radar_signal == true then set_mode(event.entity, true) end
end
script.on_event(defines.events.on_built_entity, on_built, {{filter = "name", name = NAME}})
script.on_event(defines.events.on_robot_built_entity, on_built, {{filter = "name", name = NAME}})
script.on_event(defines.events.script_raised_built, on_built, {{filter = "name", name = NAME}})
script.on_event(defines.events.script_raised_revive, on_built, {{filter = "name", name = NAME}})
script.on_event(defines.events.on_space_platform_built_entity, on_built, {{filter = "name", name = NAME}})

script.on_event(defines.events.on_player_setup_blueprint, function(event)
  if not event.record and (not storage.modes or next(storage.modes) == nil) then return end
  local blueprint = event.record
  if blueprint then
    if not (blueprint.valid and blueprint.valid_for_write and blueprint.type == "blueprint") then return end
  else
    blueprint = event.stack
    if not (blueprint and blueprint.valid and blueprint.valid_for_read and blueprint.is_blueprint) then return end
  end
  for i, entity in pairs(event.mapping.get()) do
    if is_radar(entity) then
      -- A reassigned blueprint can carry a previous mode. Only touch our two tags.
      local mode = mode_of(entity)
      blueprint.set_blueprint_entity_tag(i, "ore_radar_signal", mode == true or nil)
      blueprint.set_blueprint_entity_tag(i, "ore_radar_survey", mode == SURVEY or nil)
    end
  end
end)

script.on_event(defines.events.on_chunk_deleted, function(event)
  local count = #event.positions
  if count == 0 then return end
  local index = storage.surfaces[event.surface_index]
  if not index then return end
  local work = storage.work
  local tail = work[work.last]
  -- Match the actual index, not just its surface number. Deletion events can
  -- contain more than a batch; preserve ordering relative to generation jobs.
  local positions = tail and tail.index == index and tail.positions
  local size = positions and #positions or 0
  if not positions and count <= MAX_DELETIONS_PER_JOB then
    push(work, {surface_index = event.surface_index, index = index, positions = event.positions, cursor = 1})
  else
    for i = 1, count do
      if not positions or size >= MAX_DELETIONS_PER_JOB then
        positions, size = {}, 0
        push(work, {surface_index = event.surface_index, index = index, positions = positions, cursor = 1})
      end
      size = size + 1
      positions[size] = event.positions[i]
    end
  end
  set_ticking(true)
end)

script.on_event({defines.events.on_surface_deleted, defines.events.on_surface_cleared}, function(event)
  requests.clear(event.surface_index)
  local index = storage.surfaces[event.surface_index]
  if index then
    storage.surfaces[event.surface_index] = nil
    -- Queued jobs still hold the old identity until their FIFO turn. work_step
    -- rejects that identity before reading the index, so release its bulk now.
    index.chunks, index.lookup = nil, nil
  end
end)
