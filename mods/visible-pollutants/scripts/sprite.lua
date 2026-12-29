local Index = require("scripts.cloud-index")
local Sprite = {}

Sprite.RenderLayer = "arrow"
Sprite.OutOfBoundsSpriteTTL = 10 * 60 * 60
Sprite.Opacity = 0.75
Sprite.MaxImportantOpacity = 0.25
Sprite.MaxNearbyOpacity = 0.4
Sprite.SpriteUpdateInterval = 1
Sprite.MaxUpdatesPerTick = 20
Sprite.PollutionSampleInterval = 30
Sprite.BlendIn = 0.15
Sprite.DesiredStateEpsilon = 0.005
Sprite.RotationsPerSecond = 0.04
Sprite.MaxRotationsPerUpdate = 0.0015
Sprite.OrientationDelta = math.min(Sprite.MaxRotationsPerUpdate, Sprite.RotationsPerSecond * Sprite.SpriteUpdateInterval / 60)

-- One record per cloud, shared by the coordinate index, update batch and maintenance list.
local function region_changed(row)
  local version = storage.cloud_region_generation + 1
  storage.cloud_region_generation = version
  if row then row.version = version end
end

function Sprite.has_indexed_cell(index, key)
  local row = storage.cloud_surfaces[index]
  return row and row.cells[key]
end

local point = {} -- synchronous get_pollution input only; never saved or used as a render target
local function index_record(record, surface)
  local surfaces = storage.cloud_surfaces
  local row = surfaces[record.surface]
  if not row then
    local pollutant = surface.pollutant_type
    row = { cells = {}, pollutant = pollutant and pollutant.name }
    Index.clear(row)
    surfaces[record.surface] = row
  end
  Index.add(row, record)
  row.cells[record.key] = record
  region_changed(row)
end

local function uncache(record)
  local row = storage.cloud_surfaces[record.surface]
  if not row or row.cells[record.key] ~= record then return end -- a replacement already owns the key
  row.cells[record.key] = nil
  Index.remove(row, record)
  region_changed(row)
  if row.bucket_count == 0 then storage.cloud_surfaces[record.surface] = nil end
end

local function initialize_index()
  storage.cloud_surfaces = {}
  storage.cloud_exact_index = true
  storage.cloud_region_generation = 1
  storage.cloud_sample_generation = 1
  storage.cloud_sweep_index, storage.cloud_sweep_due = 0, 0
  storage.cloud_style_pending = nil
end

function Sprite.init_storage()
  rendering.clear(script.mod_name)
  initialize_index()
  storage.sprite_update_queue, storage.sprite_update_queue_index = {}, 1
  storage.sprite_cleanup_queue = {}
  storage.sprites_by_surface_cells, storage.sprite_pollution_samples, storage.sprite_cleanup_index = nil, nil, nil
end

-- Same-version loads need not get a configuration event. Adopt the old maintenance records in a
-- writable event, without restarting an in-flight batch, destroying objects or rerolling positions.
function Sprite.ensure_storage()
  if storage.cloud_exact_index then return end
  if storage.cloud_surfaces then
    for _, row in pairs(storage.cloud_surfaces) do
      Index.clear(row)
      for _, record in pairs(row.cells) do Index.add(row, record) end
      region_changed(row)
    end
    storage.cloud_exact_index = true
    return
  end
  local old, samples = storage.sprites_by_surface_cells or {}, storage.sprite_pollution_samples or {}
  initialize_index()
  for _, e in ipairs(storage.sprite_cleanup_queue) do
    if e.sprite.valid and old[e.surface] and old[e.surface][e.key] == e.sprite then
      local pos = e.sprite.target.position
      e.cx, e.cy = math.floor(pos.x / 32), math.floor(pos.y / 32)
      local sample = samples[e.surface] and samples[e.surface][e.key]
      if sample then e.thickness, e.sample_tick, e.generation = sample.thickness, sample.tick, 1 end
      index_record(e, e.sprite.surface)
    end
    e.layer, e.ttl_limit = nil, nil
  end
  storage.sprites_by_surface_cells, storage.sprite_pollution_samples, storage.sprite_cleanup_index = nil, nil, nil
  storage.cloud_style_pending = true -- finish any layer/TTL change interrupted by the save
end

function Sprite.invalidate_pollution_samples()
  Sprite.ensure_storage()
  storage.cloud_sample_generation = storage.cloud_sample_generation + 1
end

function Sprite.on_appearance_changed()
  Sprite.ensure_storage()
  storage.cloud_style_pending = true
  storage.cloud_sweep_index, storage.cloud_sweep_due = 0, 0
end

-- A changed surface pollutant needs a different tint (or no clouds), not a global clear.
-- Old batch/maintenance references become invalid in place; other surfaces keep their IDs.
function Sprite.refresh_surface_types()
  for index, row in pairs(storage.cloud_surfaces) do
    local s = game.surfaces[index]
    local pollutant = s and s.pollutant_type
    if not pollutant or pollutant.name ~= row.pollutant then
      for _, e in pairs(row.cells) do if e.sprite.valid then e.sprite.destroy() end end
      Sprite.on_surface_deleted(index)
    end
  end
end

function Sprite.on_surface_cleared(index)
  Sprite.ensure_storage()
  local row = storage.cloud_surfaces[index]
  if not row then return end
  -- Position-targeted render objects are not owned by a destroyed entity.
  for _, e in pairs(row.cells) do if e.sprite.valid then e.sprite.destroy() end end
  Sprite.on_surface_deleted(index)
end

function Sprite.on_surface_deleted(index)
  Sprite.ensure_storage()
  storage.cloud_surfaces[index] = nil
  region_changed()
end

-- Consumers invalidate the cached answer on movement and bucket transitions. Huge views use the
-- bounded slot scanner instead of paying an unbounded rectangle query for an emptiness test.
function Sprite.view_has_candidates(view)
  local row = storage.cloud_surfaces[view.surface]
  if not row or row.bucket_count == 0 then return false end
  if view.region_version == row.version then return view.region_occupied end
  local occupied = Index.view_has_candidates(row, view)
  view.region_version, view.region_occupied = row.version, occupied
  return occupied
end

-- Descending means swap-removal never skips an unchecked original entry. Dereferences on actual
-- use still test validity immediately. A quiet finished sweep need not revalidate every frame.
function Sprite.cleanup_expired()
  local queue = storage.sprite_cleanup_queue
  local index = storage.cloud_sweep_index
  if index == 0 then
    if game.tick < storage.cloud_sweep_due then return end
    index = #queue
  end
  local style = storage.cloud_style_pending
  for i = index, math.max(1, index - 7), -1 do
    local e = queue[i]
    if not e.sprite.valid then
      if e.bucket then uncache(e) end
      queue[i] = queue[#queue]; queue[#queue] = nil
    elseif style then
      local obj = e.sprite
      if obj.render_layer ~= Sprite.RenderLayer then obj.render_layer = Sprite.RenderLayer end
      if obj.time_to_live > Sprite.OutOfBoundsSpriteTTL then obj.time_to_live = Sprite.OutOfBoundsSpriteTTL end
    end
  end
  storage.cloud_sweep_index = math.max(0, index - 8)
  if index <= 8 then storage.cloud_style_pending, storage.cloud_sweep_due = nil, game.tick + 60 end
end

function Sprite.lookup(surface_index, key)
  local row = storage.cloud_surfaces[surface_index]
  local e = row and row.cells[key]
  if e then
    if e.sprite.valid then return e end
    uncache(e)
  end
end

function Sprite.get_by_key(surface_index, key)
  Sprite.ensure_storage()
  local e = Sprite.lookup(surface_index, key)
  return e and e.sprite
end

function Sprite.get(surface, cell) return Sprite.get_by_key(surface.index, cell.key) end

local function thickness_at(surface, cx, cy)
  point.x, point.y = cx * 32 + 16, cy * 32 + 16
  return Pollution.thickness(surface, point)
end

local function opacity_cap(cells, key)
  if cells then
    if cells.important[key] then return Sprite.MaxImportantOpacity end
    if cells.nearby[key] then return Sprite.MaxNearbyOpacity end
  end
  return 1
end

-- Caller already checked this coordinate in the same discovery turn.
function Sprite.create_if_polluted(surface, index, x, y, key, tick)
  local thickness = thickness_at(surface, x, y)
  local alpha = Sprite.Opacity * thickness
  if alpha <= 0 then return nil, false end
  alpha = math.min(alpha, opacity_cap(Proximity.get_important_cells()[index], key))
  local obj = rendering.draw_sprite {
    sprite = "visible-pollutants-pollution", render_layer = Sprite.RenderLayer, surface = surface,
    target = { x = x * 32 + 16 + math.random(-2, 2), y = y * 32 + 16 + math.random(-2, 2) },
    orientation = math.random(), time_to_live = Sprite.OutOfBoundsSpriteTTL, tint = Pollution.color(surface, alpha),
  }
  local e = { key = key, cx = x, cy = y, surface = index, sprite = obj,
    generation = storage.cloud_sample_generation, sample_tick = tick, thickness = thickness }
  index_record(e, surface)
  local queue = storage.sprite_cleanup_queue
  queue[#queue + 1] = e
  return obj, true
end

function Sprite.ensure_existence_if_polluted(surface, cell)
  local obj = Sprite.get_by_key(surface.index, cell.key)
  if obj then obj.time_to_live = Sprite.OutOfBoundsSpriteTTL; return obj, false end
  return Sprite.create_if_polluted(surface, surface.index, cell.x, cell.y, cell.key, game.tick)
end

function Sprite.queue_sprites_for_update()
  if next(storage.cloud_surfaces) then Proximity.get_sprites_near_players(storage.sprite_update_queue) end
  storage.sprite_update_queue_index = 1
end

function Sprite.incrementally_update_sprites_in_queue()
  local queue = storage.sprite_update_queue
  if #queue == 0 then return true end
  local important, winds, tick = Proximity.get_important_cells(), {}, game.tick
  local first = math.min(storage.sprite_update_queue_index, #queue)
  local last = math.min(first + Sprite.MaxUpdatesPerTick - 1, #queue)
  for i = first, last do Sprite.update_sprite(queue[i], important, winds, tick) end
  if last == #queue then
    storage.sprite_update_queue, storage.sprite_update_queue_index = {}, 1
  else storage.sprite_update_queue_index = last + 1 end
  return false -- retain the refill-only invocation at the cycle boundary
end

function Sprite.update_sprite(e, important, winds, tick)
  local obj = e.sprite
  if not obj or not obj.valid then return end
  -- Resolve lazily: a settled cloud with cached wind may need no surface read at all.
  local surface
  if not e.cx then -- legacy saved update batch, possibly predating flat numeric keys
    surface = obj.surface
    e = Sprite.lookup(surface.index, e.key or e.cell.key)
    if not e or e.sprite ~= obj then return end
  end
  local index = e.surface
  local direction = winds and winds[index]
  if direction == nil then
    surface = surface or obj.surface
    local d = (surface.wind_orientation + 0.5) % 1 - 0.5
    direction = d > 0 and 1 or d < 0 and -1 or 0
    if winds then winds[index] = direction end
  end
  local rotation = Sprite.OrientationDelta * math.random() * direction
  if rotation ~= 0 then obj.orientation = (obj.orientation + rotation) % 1 end

  local cap = opacity_cap(important[index], e.key)
  tick = tick or game.tick
  local generation = storage.cloud_sample_generation
  local fresh = e.generation ~= generation or tick - e.sample_tick >= Sprite.PollutionSampleInterval
  if fresh then
    surface = surface or obj.surface
    e.thickness, e.sample_tick, e.generation = thickness_at(surface, e.cx, e.cy), tick, generation
  end
  local target = math.min(Sprite.Opacity * e.thickness, cap)
  -- Only memoize a deadband actually observed on the native tint. Fresh samples reconcile even
  -- if another script changed the render; a new interaction cap takes effect on the next service.
  if not fresh and e.thickness > 0 and e.settled == target then return end
  local alpha = obj.color.a
  if e.thickness == 0 and alpha * (1 - Sprite.BlendIn) <= Sprite.DesiredStateEpsilon then
    if e.sample_tick ~= tick then
      surface = surface or obj.surface
      e.thickness, e.sample_tick = thickness_at(surface, e.cx, e.cy), tick
      target = math.min(Sprite.Opacity * e.thickness, cap)
    end
    if e.thickness == 0 then uncache(e); obj.destroy(); return end
  end
  local delta = target - alpha
  if math.abs(delta) > Sprite.DesiredStateEpsilon then
    obj.color = Pollution.color(surface or obj.surface, alpha * (1 - Sprite.BlendIn) + target * Sprite.BlendIn)
    e.settled = nil
  else e.settled = target end
end

return Sprite
