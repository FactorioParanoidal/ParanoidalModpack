local Solar = {}

Solar.OcclusionEnabled = false
Solar.ChunkUpdateInterval = 5
Solar.MaxUpdatesPerTick = 10
Solar.QualityEfficiencyIncrease = 0.3 -- +30% for each level
Solar.MaxEfficiencyReduction = 0.5 -- resulting in 50% of the original production of a normal panel

--- @class SolarSurface
--- @field index number
--- @field base_effectiveness number Amount of pure solar power on this surface
--- @field reduced_effectiveness number Amount of solar power on this surface, each value reduced by pollution
--- @field cells_by_key table<number, SolarCell> Chunks with Solar power on this Surface, indexed by their hashed key

--- @class SolarCell
--- @field key number
--- @field center MapPosition Center position of the chunk in map coordinates
--- @field pollution number Amount of pollution in this chunk
--- @field base_effectiveness number Amount of pure solar power in this chunk
--- @field reduced_effectiveness number Amount of solar power in this chunk, each value reduced by pollution
--- @field panels number Amount of panels in this chunk
--- @field panels_by_quality table<number, number> Amount of panels in this chunk, indexed by quality level

--- @class SolarChunkQueueItem
--- @field surface_index number
--- @field cell_key number

--- @class SolarRegistration
--- @field surface_index number
--- @field cell_key number
--- @field quality number

function Solar.init_storage()
  storage.solar_surfaces = {}
  storage.solar_registrations = {}
  storage.solar_segments = {}
  storage.solar_segment_index, storage.solar_cell_index = 1, 1
  storage.solar_pollution_update_queue, storage.solar_pollution_update_queue_index = nil, nil
  storage.solar_pollution_update_queue_surface_index = nil
  storage.solar_full_synchronize_tick = nil -- drop the old tick-based guard's saved marker
  storage.solar_queue_dirty = false -- the first populated chunk wakes the empty queue
  storage.solar_queue_finished = false
  storage.solar_cycle_totals = {}
  storage.solar_cycle_invalidated = {}
end

---@param quality number
local function calculate_base_effectiveness(quality)
  return 1 + quality * Solar.QualityEfficiencyIncrease
end

---@param pollution number
local function calculate_effectiveness_reduction(pollution)
  local reduced = pollution * Solar.MaxEfficiencyReduction
  if reduced < 0 then return 0 end
  if reduced > Solar.MaxEfficiencyReduction then return Solar.MaxEfficiencyReduction end
  return reduced
end

---@param surface LuaSurface
---@return SolarSurface
local function get_or_create_surface_data(surface)
  if not storage.solar_surfaces then storage.solar_surfaces = {} end
  ---@type SolarSurface | nil
  local surface_data = storage.solar_surfaces[surface.index]
  if not surface_data then
    surface_data = {
      index = surface.index,
      base_effectiveness = 0,
      reduced_effectiveness = 0,
      cells_by_key = {},
    }
    storage.solar_surfaces[surface.index] = surface_data
  end
  return surface_data
end

---@param surface_data SolarSurface
---@param position MapPosition
---@return SolarCell
local function get_or_create_cell_data(surface_data, position)
  local key = Grid.key_from_map_position(position)
  ----@type SolarCell | nil
  local cell_data = surface_data.cells_by_key[key]
  if not cell_data then
    cell_data = {
      key = key,
      center = position, -- a panel position in the chunk; pollution is chunk-constant
      pollution = Pollution.thickness(game.surfaces[surface_data.index], position),
      base_effectiveness = 0,
      reduced_effectiveness = 0,
      panels = 0,
      panels_by_quality = {},
    }
    surface_data.cells_by_key[key] = cell_data
    surface_data.queue_keys = nil -- never mutate a snapshot still being serviced
    storage.solar_queue_dirty = true
  end
  return cell_data
end

---@param cell_data SolarCell
---@param quality number
---@param panel LuaEntity
local function register_panel(cell_data, quality, panel, registration, reuse)
  registration = registration or script.register_on_object_destroyed(panel)
  -- Only reuse a record for an ID the engine just returned for a real panel. All values
  -- come from the current entity, and stale IDs never enter the new registry.
  local record = reuse and reuse[registration] or {}
  record.surface_index, record.cell_key, record.quality = panel.surface_index, cell_data.key, quality
  storage.solar_registrations[registration] = record
end

---@param surface_data SolarSurface
local function update_solar_multiplier(surface_data)
  local surface = game.surfaces[surface_data.index]
  if not surface then
    log("Solar Surface referencing an unknown Surface index: " .. surface_data.index)
    return
  end
  -- Paranoidal: compose pollution with NightBrightness instead of erasing seasons.
  local seasonal_multiplier = surface_data.seasonal_multiplier
  if seasonal_multiplier == nil then
    local night = remote.interfaces["NightBrightness"]
    seasonal_multiplier = night and night.get_solar_multiplier
      and remote.call("NightBrightness", "get_solar_multiplier", surface.index) or 1
    surface_data.seasonal_multiplier = seasonal_multiplier
  end
  local multiplier = 1
  if Solar.OcclusionEnabled and surface_data.base_effectiveness > 0 then
    multiplier = surface_data.reduced_effectiveness / surface_data.base_effectiveness
    if multiplier < 0 then multiplier = 0 end
  end
  local target = multiplier * seasonal_multiplier
  -- Recover from external writers even when our own calculated value has not changed.
  if surface.solar_power_multiplier ~= target then surface.solar_power_multiplier = target end
  -- Reconciliation times, including an already-correct value. Not simultaneous samples.
  surface_data.pollution_component = multiplier
  surface_data.applied_tick = game.tick
end

-- Read existing aggregates; never synchronise panels, create records or change generation on read.
function Solar.get_surface_status(surface_index)
  local surface = game.surfaces[surface_index]
  if not surface then return { schema_version = 1, availability = "missing_surface", surface_index = surface_index } end
  local entry = storage.solar_surfaces and storage.solar_surfaces[surface_index]
  local pollutant = surface.pollutant_type
  return { schema_version = 1, availability = entry and entry.applied_tick and "ok" or "pending",
    surface_index = surface_index, pollutant = pollutant and pollutant.name, model = "legacy",
    occlusion_enabled = Solar.OcclusionEnabled, pollution_component = entry and entry.pollution_component,
    applied_tick = entry and entry.applied_tick, last_complete_cycle_tick = entry and entry.last_complete_cycle_tick,
    has_tracked_panels = entry and entry.base_effectiveness > 0 or false,
    curve = { min = Pollution.MinPollutionShown, max = Pollution.MaxPollutionShown, exponent = Pollution.Exponent },
    reduction = Solar.MaxEfficiencyReduction }
end

-- Called when a season changes, including surfaces without registered panels.
function Solar.refresh_solar_multiplier(surface_index)
  local surface = game.surfaces[surface_index]
  if surface then
    local entry = get_or_create_surface_data(surface)
    entry.seasonal_multiplier = nil
    update_solar_multiplier(entry)
  end
end

function Solar.on_surface_renamed(index)
  local entry = storage.solar_surfaces and storage.solar_surfaces[index]
  if entry then entry.seasonal_multiplier = nil end -- provider identifies Nauvis by name
end

---@param surface_data SolarSurface
---@param cell_data SolarCell
---@param quality number
local function add_panel_to_surface(surface_data, cell_data, quality)
  storage.solar_cycle_invalidated[surface_data.index] = true
  local base_effectiveness = calculate_base_effectiveness(quality)
  local reduced_effectiveness = base_effectiveness - calculate_effectiveness_reduction(cell_data.pollution)

  surface_data.base_effectiveness = surface_data.base_effectiveness + base_effectiveness
  surface_data.reduced_effectiveness = surface_data.reduced_effectiveness + reduced_effectiveness

  cell_data.base_effectiveness = cell_data.base_effectiveness + base_effectiveness
  cell_data.reduced_effectiveness = cell_data.reduced_effectiveness + reduced_effectiveness
  cell_data.panels = cell_data.panels + 1
  cell_data.panels_by_quality[quality] = (cell_data.panels_by_quality[quality] or 0) + 1
end

---@param surface_data SolarSurface
---@param cell_data SolarCell
---@param quality number
local function remove_panel_from_surface(surface_data, cell_data, quality)
  storage.solar_cycle_invalidated[surface_data.index] = true
  local base_effectiveness = calculate_base_effectiveness(quality)
  local reduced_effectiveness = base_effectiveness - calculate_effectiveness_reduction(cell_data.pollution)

  surface_data.base_effectiveness = surface_data.base_effectiveness - base_effectiveness
  surface_data.reduced_effectiveness = surface_data.reduced_effectiveness - reduced_effectiveness

  cell_data.panels = cell_data.panels - 1
  cell_data.panels_by_quality[quality] = (cell_data.panels_by_quality[quality] or 1) - 1

  if cell_data.panels <= 0 then
    surface_data.cells_by_key[cell_data.key] = nil
    surface_data.queue_keys = nil
    if not next(surface_data.cells_by_key) then
      -- Subtracting quality-weighted panels can leave tiny positive residues.
      -- An empty surface must return to 1, not a ratio of rounding errors.
      surface_data.base_effectiveness = 0
      surface_data.reduced_effectiveness = 0
    end
    storage.solar_queue_dirty = true
  else
    cell_data.base_effectiveness = cell_data.base_effectiveness - base_effectiveness
    cell_data.reduced_effectiveness = cell_data.reduced_effectiveness - reduced_effectiveness
  end
end

---@param panel LuaEntity
function Solar.on_panel_placed(panel, registration)
  registration = registration or script.register_on_object_destroyed(panel)
  if storage.solar_registrations[registration] then return end
  local surface_data = get_or_create_surface_data(panel.surface)
  local cell_data = get_or_create_cell_data(surface_data, panel.position)
  local quality = panel.quality.level
  register_panel(cell_data, quality, panel, registration)
  add_panel_to_surface(surface_data, cell_data, quality)
  update_solar_multiplier(surface_data)
end

---@param panel LuaEntity
function Solar.on_panel_moved(panel)
  local id = script.register_on_object_destroyed(panel)
  local registration = storage.solar_registrations[id]
  if registration then
    if registration.surface_index == panel.surface_index
        and registration.cell_key == Grid.key_from_map_position(panel.position)
        and registration.quality == panel.quality.level then return end
    -- The destruction registration, not the new surface, owns the old count.
    Solar.on_panel_destroyed(id)
  end
  Solar.on_panel_placed(panel, id)
end

---@param registration_key number
function Solar.on_panel_destroyed(registration_key)
  ---@type SolarRegistration | nil
  local registration = storage.solar_registrations[registration_key]
  if not registration then
    return
  end
  storage.solar_registrations[registration_key] = nil

  ---@type SolarSurface | nil
  local surface_data = storage.solar_surfaces[registration.surface_index]
  if not surface_data then return end -- its surface may have been deleted

  ---@type SolarCell | nil
  local cell_data = surface_data.cells_by_key[registration.cell_key]
  if not cell_data then
    log("Registered Object referenced a Cell that we are not tracking: " .. serpent.block(registration))
    return
  end

  remove_panel_from_surface(surface_data, cell_data, registration.quality)
  update_solar_multiplier(surface_data)
end

---@param cell_data SolarCell
local function recompute_cell(cell_data)
  cell_data.base_effectiveness = 0
  cell_data.reduced_effectiveness = 0
  local reduction = calculate_effectiveness_reduction(cell_data.pollution)
  for quality, count in pairs(cell_data.panels_by_quality) do
    local base_effectiveness = calculate_base_effectiveness(quality)
    local reduced_effectiveness = base_effectiveness - reduction
    cell_data.base_effectiveness = cell_data.base_effectiveness + (base_effectiveness * count)
    cell_data.reduced_effectiveness = cell_data.reduced_effectiveness + (reduced_effectiveness * count)
  end
end

---@param surface_data SolarSurface
---@param include_cells boolean
local function recompute_surface(surface_data, include_cells)
  surface_data.base_effectiveness = 0
  surface_data.reduced_effectiveness = 0
  for _, cell_data in pairs(surface_data.cells_by_key) do
    if include_cells then recompute_cell(cell_data) end
    surface_data.base_effectiveness = surface_data.base_effectiveness + cell_data.base_effectiveness
    surface_data.reduced_effectiveness = surface_data.reduced_effectiveness + cell_data.reduced_effectiveness
  end
end

---@param surface LuaSurface
---@param surface_data SolarSurface
---@param cell_data SolarCell
local function update_cell_pollution(surface, surface_data, cell_data)
  local pollution = Pollution.thickness(surface, cell_data.center)
  if cell_data.pollution == pollution then return end
  cell_data.pollution = pollution
  local last_base_effectiveness = cell_data.base_effectiveness
  local last_reduced_effectiveness = cell_data.reduced_effectiveness
  recompute_cell(cell_data)

  local base_effectiveness_delta = cell_data.base_effectiveness - last_base_effectiveness
  local reduced_effectiveness_delta = cell_data.reduced_effectiveness - last_reduced_effectiveness
  surface_data.base_effectiveness = surface_data.base_effectiveness + base_effectiveness_delta
  surface_data.reduced_effectiveness = surface_data.reduced_effectiveness + reduced_effectiveness_delta
end

local function update_queued_chunk(index, key, last_for_surface, updated_surfaces)
  local surface = game.surfaces[index]
  if not surface then return end
  local surface_data = storage.solar_surfaces[index]
  local cell_data = surface_data and surface_data.cells_by_key[key]
  if not cell_data then return end -- removed after this cycle was queued
  update_cell_pollution(surface, surface_data, cell_data)
  updated_surfaces[index] = surface_data

  -- Rebase floating-point totals in queue order, spread over the existing batches.
  -- Build/remove/move/settings events invalidate only the affected surface's cycle.
  if not storage.solar_cycle_invalidated[index] then
    local totals = storage.solar_cycle_totals[index]
    if not totals then
      totals = { base = 0, reduced = 0 }
      storage.solar_cycle_totals[index] = totals
    end
    totals.base = totals.base + cell_data.base_effectiveness
    totals.reduced = totals.reduced + cell_data.reduced_effectiveness
    if last_for_surface then
      surface_data.base_effectiveness = totals.base
      surface_data.reduced_effectiveness = totals.reduced
      surface_data.last_complete_cycle_tick = game.tick
    end
  end
end

-- A cycle is a list of immutable per-surface key arrays, in the same pairs order as
-- the old flat queue. Rebuild only changed memberships at the normal cycle boundary.
function Solar.queue_chunks_for_update()
  if storage.solar_queue_dirty or not storage.solar_segments then
    local segments = {}
    for index, entry in pairs(storage.solar_surfaces) do
      local keys = entry.queue_keys
      if not keys then
        keys = {}
        for key in pairs(entry.cells_by_key) do keys[#keys + 1] = key end
        entry.queue_keys = keys
      end
      if #keys > 0 then segments[#segments + 1] = { surface = index, keys = keys } end
    end
    storage.solar_segments, storage.solar_queue_dirty = segments, false
    storage.solar_pollution_update_queue, storage.solar_pollution_update_queue_index = nil, nil
    storage.solar_pollution_update_queue_surface_index = nil
  end
  storage.solar_segment_index, storage.solar_cell_index = 1, 1
  storage.solar_queue_finished = false
  storage.solar_cycle_totals, storage.solar_cycle_invalidated = {}, {}
end

-- Same-version saves can resume mid-batch without configuration_changed. Drain the actual
-- old snapshot (including stale keys and last markers) before building the first segmented one.
local function service_legacy(updated)
  local queue = storage.solar_pollution_update_queue
  if not queue or #queue == 0 then return true end
  local first = math.min(storage.solar_pollution_update_queue_index, #queue)
  local last = math.min(first + Solar.MaxUpdatesPerTick - 1, #queue)
  for i = first, last do
    local e = queue[i]
    update_queued_chunk(e.surface_index, e.cell_key, e.last_for_surface, updated)
  end
  storage.solar_pollution_update_queue_index = last + 1
  storage.solar_queue_finished = last == #queue
  return false
end

-- True requests a refill, not another batch in the same invocation. Stale keys consume their
-- old slot. Applying only after the batch preserves both status timestamps and the sample order.
function Solar.incrementally_update_chunks_in_queue()
  if storage.solar_queue_finished then return true end
  local segments = storage.solar_segments
  if segments and #segments == 0 then return storage.solar_queue_dirty end
  local updated = {}
  if not segments then
    if service_legacy(updated) then return true end
  else
    local s, i = storage.solar_segment_index, storage.solar_cell_index
    for _ = 1, Solar.MaxUpdatesPerTick do
      local segment = segments[s]
      local last = i == #segment.keys
      update_queued_chunk(segment.surface, segment.keys[i], last, updated)
      if last then
        s, i = s + 1, 1
        if s > #segments then storage.solar_queue_finished = true; break end
      else i = i + 1 end
    end
    storage.solar_segment_index, storage.solar_cell_index = s, i
  end
  for _, entry in pairs(updated) do update_solar_multiplier(entry) end
  return false
end

function Solar.full_recompute()
  for _, surface in pairs(game.surfaces) do
    local surface_data = get_or_create_surface_data(surface)
    recompute_surface(surface_data, true)
    storage.solar_cycle_invalidated[surface.index] = true
    update_solar_multiplier(surface_data)
  end
end

function Solar.full_synchronize(reuse_registrations)
  -- Settings may change more than once at a given map tick. Each invalidation
  -- must rebuild from the currently active settings, not the first event's values.
  local previous = reuse_registrations and storage.solar_registrations
  Solar.init_storage()
  for _, surface in pairs(game.surfaces) do
    local surface_data = get_or_create_surface_data(surface)
    if Solar.OcclusionEnabled then
      local panels = surface.find_entities_filtered({
        type = "solar-panel",
      })
      for _, panel in pairs(panels) do
        local cell_data = get_or_create_cell_data(surface_data, panel.position)
        local quality = panel.quality.level
        register_panel(cell_data, quality, panel, nil, previous)
        add_panel_to_surface(surface_data, cell_data, quality)
      end
    end
    update_solar_multiplier(surface_data)
  end
end

function Solar.on_surface_deleted(surface_index)
  storage.solar_surfaces[surface_index] = nil
  storage.solar_cycle_totals[surface_index] = nil
  storage.solar_cycle_invalidated[surface_index] = true
  storage.solar_queue_dirty = true
  -- Panel registrations are released by on_object_destroyed, including when disabled.
end

---@param setting string
function Solar.on_setting_changed(setting)
  if setting == Settings.SolarEfficiencyReduction then
    Solar.full_recompute()
  elseif setting == Settings.EnableSolarOcclusion
      or setting == Settings.MinConsideredPollution
      or setting == Settings.MaxConsideredPollution
      or setting == Settings.PollutionRangeExponent
  then
    Solar.full_synchronize()
  end
end

return Solar
