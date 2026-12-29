local Solar = {}

Solar.OcclusionEnabled = false
Solar.ChunkUpdateInterval = 5
Solar.MaxUpdatesPerTick = 10
Solar.QualityEfficiencyIncrease = 0.3
Solar.MaxEfficiencyReduction = 0.5

local model = "rated-power"
local nominal_by_name = {} -- prototype-derived, cleared by configuration synchronization

local function reduction(pollution)
  return math.max(0, math.min(Solar.MaxEfficiencyReduction, pollution * Solar.MaxEfficiencyReduction))
end

local function nominal_power(panel)
  local name = panel.name
  local weight = nominal_by_name[name]
  if weight == nil then
    weight = panel.prototype.get_max_energy_production() -- nominal, before quality and surface modifiers
    nominal_by_name[name] = weight
  end
  return weight
end

local function effectiveness(weight, quality)
  return weight * (1 + quality * Solar.QualityEfficiencyIncrease)
end

local function get_or_create_surface(surface)
  local index = surface.index
  local entry = storage.solar_surfaces[index]
  if entry and entry.surface == surface then return entry end
  local serial = storage.solar_surface_serial + 1
  storage.solar_surface_serial = serial
  entry = { index = index, surface = surface, serial = serial, cells_by_key = {},
    base_effectiveness = 0, reduced_effectiveness = 0 }
  storage.solar_surfaces[index] = entry
  return entry
end

local function update_solar_multiplier(entry)
  local surface = entry.surface
  if not surface.valid then return end
  local seasonal = entry.seasonal_multiplier
  if seasonal == nil then
    local night = remote.interfaces["NightBrightness"]
    seasonal = night and night.get_solar_multiplier
      and remote.call("NightBrightness", "get_solar_multiplier", entry.index) or 1
    entry.seasonal_multiplier = seasonal
  end
  local component = 1
  if Solar.OcclusionEnabled and entry.base_effectiveness > 0 then
    component = math.max(0, math.min(1, entry.reduced_effectiveness / entry.base_effectiveness))
  end
  local target = component * seasonal
  if surface.solar_power_multiplier ~= target then surface.solar_power_multiplier = target end
  entry.pollution_component, entry.applied_tick = component, game.tick
end

-- Read-only. A census is not a completed queue cycle and the old unweighted totals
-- are not a current observation under the new model.
function Solar.get_surface_status(surface_index)
  local surface = game.surfaces[surface_index]
  if not surface then return { schema_version = 1, availability = "missing_surface", surface_index = surface_index } end
  local entry = storage.solar_model == model and storage.solar_surfaces[surface_index] or nil
  if entry and entry.surface ~= surface then entry = nil end
  local pollutant = surface.pollutant_type
  return { schema_version = 1, availability = entry and entry.applied_tick and "ok" or "pending",
    surface_index = surface_index, pollutant = pollutant and pollutant.name, model = model,
    occlusion_enabled = Solar.OcclusionEnabled, pollution_component = entry and entry.pollution_component,
    applied_tick = entry and entry.applied_tick, last_complete_cycle_tick = entry and entry.last_complete_cycle_tick,
    has_tracked_panels = entry and entry.base_effectiveness > 0 or false,
    curve = { min = Pollution.MinPollutionShown, max = Pollution.MaxPollutionShown, exponent = Pollution.Exponent,
      configured_max = Pollution.ConfiguredMaxPollution }, reduction = Solar.MaxEfficiencyReduction }
end

local function topology_changed(entry)
  entry.queue_keys = nil -- the active cycle may still own the old immutable array
  storage.solar_queue_dirty = true
end

local function get_or_create_cell(entry, position)
  local key = Grid.key_from_map_position(position)
  local cell = entry.cells_by_key[key]
  if not cell then
    cell = { key = key, center = position, panels = 0, nominal = 0,
      base_effectiveness = 0, reduced_effectiveness = 0,
      pollution = Pollution.thickness(entry.surface, position), sample_tick = game.tick }
    entry.cells_by_key[key] = cell
    topology_changed(entry)
  end
  return cell
end

local function reprice(entry, cell)
  local old = cell.reduced_effectiveness
  cell.reduced_effectiveness = cell.base_effectiveness - cell.nominal * reduction(cell.pollution)
  entry.reduced_effectiveness = entry.reduced_effectiveness + (cell.reduced_effectiveness - old)
end

-- Only event bursts coalesce same-tick reads. The scheduled update always samples live.
local function sample_cell(entry, cell, tick, live)
  if not live and cell.sample_tick == tick then return end
  local p = Pollution.thickness(entry.surface, cell.center)
  cell.sample_tick = tick
  if cell.pollution == p then return end
  cell.pollution = p
  reprice(entry, cell)
end

local function add_panel(entry, cell, weight, quality)
  storage.solar_cycle_invalidated[entry.index] = true
  local base = effectiveness(weight, quality)
  entry.base_effectiveness = entry.base_effectiveness + base
  cell.nominal, cell.panels = cell.nominal + weight, cell.panels + 1
  cell.base_effectiveness = cell.base_effectiveness + base
  reprice(entry, cell)
end

local function register(entry, cell, id, weight, quality, previous)
  local record = previous and previous[id] or {}
  record.surface_index, record.serial, record.cell_key = entry.index, entry.serial, cell.key
  record.weight, record.quality = weight, quality
  storage.solar_registrations[id] = record
end

-- Same-version adoption also admits panels previously created with no built event.
-- Never run this in on_load, preserve only entities the engine census confirms.
function Solar.full_synchronize(reuse_registrations)
  local previous = reuse_registrations and storage.solar_model == model and storage.solar_registrations
  storage.solar_model = nil
  storage.solar_surfaces, storage.solar_registrations = {}, {}
  storage.solar_surface_serial = 0
  storage.solar_segments = {}
  storage.solar_segment_index, storage.solar_cell_index = 1, 1
  storage.solar_queue_dirty, storage.solar_queue_finished = false, false
  storage.solar_cycle_totals, storage.solar_cycle_invalidated = {}, {}
  storage.solar_pollution_update_queue, storage.solar_pollution_update_queue_index = nil, nil
  storage.solar_pollution_update_queue_surface_index, storage.solar_full_synchronize_tick = nil, nil
  nominal_by_name = {}
  local entries = {}
  for _, surface in pairs(game.surfaces) do
    local entry = get_or_create_surface(surface)
    entries[#entries + 1] = entry
    if Solar.OcclusionEnabled then
      for _, panel in pairs(surface.find_entities_filtered { type = "solar-panel" }) do
        local weight = nominal_power(panel)
        if weight > 0 then
          local cell = get_or_create_cell(entry, panel.position)
          local quality = panel.quality.level
          register(entry, cell, script.register_on_object_destroyed(panel), weight, quality, previous)
          add_panel(entry, cell, weight, quality)
        end
      end
    end
  end
  storage.solar_model = model
  for _, entry in ipairs(entries) do update_solar_multiplier(entry) end
end

local function ensure_index()
  if storage.solar_model == model then return false end
  Solar.full_synchronize()
  return true
end

function Solar.refresh_solar_multiplier(surface_index)
  local surface = game.surfaces[surface_index]
  if not surface or ensure_index() then return end
  local entry = get_or_create_surface(surface)
  entry.seasonal_multiplier = nil
  update_solar_multiplier(entry)
end

function Solar.on_surface_renamed(index)
  -- There may be no panel queue at all (occlusion off, or the last panel gone).
  -- Waiting for its next service would leave the old season applied indefinitely.
  Solar.refresh_solar_multiplier(index)
end

function Solar.on_panel_placed(panel, registration)
  if not panel or not panel.valid or ensure_index() then return end -- the census already sees this build
  local weight = nominal_power(panel)
  if weight <= 0 then return end
  registration = registration or script.register_on_object_destroyed(panel)
  if storage.solar_registrations[registration] then return end
  local entry = get_or_create_surface(panel.surface)
  local cell = get_or_create_cell(entry, panel.position)
  sample_cell(entry, cell, game.tick)
  local quality = panel.quality.level
  register(entry, cell, registration, weight, quality)
  add_panel(entry, cell, weight, quality)
  update_solar_multiplier(entry)
end

function Solar.on_panel_destroyed(id)
  if storage.solar_model ~= model then return end -- first ordinary solar service repairs the legacy index
  local r = storage.solar_registrations[id]
  if not r then return end
  storage.solar_registrations[id] = nil
  local entry = storage.solar_surfaces[r.surface_index]
  -- Native object destruction may arrive after a new surface has reused the numeric index.
  if not entry or entry.serial ~= r.serial or not entry.surface.valid then return end
  local cell = entry.cells_by_key[r.cell_key]
  if not cell then return end
  storage.solar_cycle_invalidated[entry.index] = true
  cell.panels = cell.panels - 1
  if cell.panels == 0 then
    entry.cells_by_key[cell.key] = nil
    topology_changed(entry)
    if next(entry.cells_by_key) then
      entry.base_effectiveness = entry.base_effectiveness - cell.base_effectiveness
      entry.reduced_effectiveness = entry.reduced_effectiveness - cell.reduced_effectiveness
    else entry.base_effectiveness, entry.reduced_effectiveness = 0, 0 end
  else
    -- Preserve the exact inverse contribution; no per-quality iteration when air changes.
    local base = effectiveness(r.weight, r.quality)
    entry.base_effectiveness = entry.base_effectiveness - base
    cell.nominal, cell.base_effectiveness = cell.nominal - r.weight, cell.base_effectiveness - base
    local tick = game.tick
    if cell.sample_tick ~= tick then
      cell.pollution, cell.sample_tick = Pollution.thickness(entry.surface, cell.center), tick
    end
    reprice(entry, cell)
  end
  update_solar_multiplier(entry)
end

function Solar.on_panel_moved(panel)
  if not panel or not panel.valid or ensure_index() then return end
  local id = script.register_on_object_destroyed(panel)
  local r = storage.solar_registrations[id]
  if r then
    local entry = storage.solar_surfaces[panel.surface_index]
    if entry and entry.serial == r.serial and r.cell_key == Grid.key_from_map_position(panel.position)
        and r.quality == panel.quality.level then return end
    Solar.on_panel_destroyed(id)
  end
  Solar.on_panel_placed(panel, id)
end

function Solar.on_surface_clearing(index)
  if storage.solar_model ~= model then return end
  -- A clear reuses the same LuaSurface. A new serial keeps delayed object
  -- removals from debiting new cells without walking the global panel registry.
  storage.solar_surfaces[index], storage.solar_cycle_totals[index] = nil, nil
  storage.solar_cycle_invalidated[index] = true
  storage.solar_queue_dirty = true
end

function Solar.on_surface_deleted(index)
  if storage.solar_model ~= model then return end
  local entry = storage.solar_surfaces[index]
  if entry and entry.surface.valid and game.surfaces[index] == entry.surface then return end
  Solar.on_surface_clearing(index)
end

local function service_cell(entry, key, last, tick)
  local cell = entry.cells_by_key[key]
  if not cell then return false end -- stale entries still consume their original slots
  sample_cell(entry, cell, tick, true)
  local index = entry.index
  if not storage.solar_cycle_invalidated[index] then
    local totals = storage.solar_cycle_totals[index]
    if not totals then totals = { base = 0, reduced = 0 }; storage.solar_cycle_totals[index] = totals end
    totals.base = totals.base + cell.base_effectiveness
    totals.reduced = totals.reduced + cell.reduced_effectiveness
    if last then
      entry.base_effectiveness, entry.reduced_effectiveness = totals.base, totals.reduced
      entry.last_complete_cycle_tick = tick
    end
  end
  return true
end

local function queue_chunks_for_update()
  if storage.solar_queue_dirty then
    local segments = {}
    for index, entry in pairs(storage.solar_surfaces) do
      local keys = entry.queue_keys
      if not keys then
        keys = {}
        for key in pairs(entry.cells_by_key) do keys[#keys + 1] = key end
        entry.queue_keys = keys
      end
      if #keys > 0 then segments[#segments + 1] = { surface = index, serial = entry.serial, keys = keys } end
    end
    storage.solar_segments, storage.solar_queue_dirty = segments, false
  end
  storage.solar_segment_index, storage.solar_cell_index = 1, 1
  storage.solar_queue_finished = false
  storage.solar_cycle_totals, storage.solar_cycle_invalidated = {}, {}
end

-- Preserve the refill-only invocation, batch limit, stale slots and cycle timestamps within this model.
function Solar.step()
  ensure_index()
  if not Solar.OcclusionEnabled then return end
  local segments = storage.solar_segments
  if storage.solar_queue_finished or #segments == 0 then
    if storage.solar_queue_finished or storage.solar_queue_dirty then queue_chunks_for_update() end
    return
  end
  local s, i = storage.solar_segment_index, storage.solar_cell_index
  local segment, entry, first, updated
  local tick = game.tick
  for _ = 1, Solar.MaxUpdatesPerTick do
    if not segment then
      segment = segments[s]
      entry = storage.solar_surfaces[segment.surface]
      if entry and (entry.serial ~= segment.serial or not entry.surface.valid) then entry = nil end
    end
    local last = i == #segment.keys
    if entry and service_cell(entry, segment.keys[i], last, tick) then
      -- Most batches never cross a surface boundary. Defer the map until they do.
      if not first then first = entry
      elseif entry ~= first then
        if not updated then updated = {}; updated[first.index] = first end
        updated[segment.surface] = entry
      end
    end
    if last then
      s, i, segment = s + 1, 1, nil
      if s > #segments then storage.solar_queue_finished = true; break end
    else i = i + 1 end
  end
  storage.solar_segment_index, storage.solar_cell_index = s, i
  if updated then
    for _, applied in pairs(updated) do update_solar_multiplier(applied) end
  elseif first then update_solar_multiplier(first) end
end

local function recompute()
  for _, surface in pairs(game.surfaces) do
    local entry = get_or_create_surface(surface)
    local base, reduced = 0, 0
    for _, cell in pairs(entry.cells_by_key) do
      cell.reduced_effectiveness = cell.base_effectiveness - cell.nominal * reduction(cell.pollution)
      base, reduced = base + cell.base_effectiveness, reduced + cell.reduced_effectiveness
    end
    entry.base_effectiveness, entry.reduced_effectiveness = base, reduced
    storage.solar_cycle_invalidated[entry.index] = true
    update_solar_multiplier(entry)
  end
end

function Solar.on_setting_changed(setting)
  if setting == Settings.SolarEfficiencyReduction then
    if not ensure_index() then recompute() end
  elseif setting == Settings.EnableSolarOcclusion or setting == Settings.MinConsideredPollution
      or setting == Settings.MaxConsideredPollution or setting == Settings.PollutionRangeExponent then
    Solar.full_synchronize(true)
  end
end

return Solar
