local Sprite = {}

Sprite.RenderLayer = "arrow"
Sprite.OutOfBoundsSpriteTTL = 10 * 60 * 60 -- 10 minutes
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
Sprite.OrientationDelta = math.min(
  Sprite.MaxRotationsPerUpdate,
  Sprite.RotationsPerSecond * (Sprite.SpriteUpdateInterval / 60)
)

--- @class SpriteUpdateQueueItem
--- @field key number | nil
--- @field cell GridCell | nil Legacy saved queue entries.
--- @field sprite LuaRenderObject

function Sprite.init_storage()
  rendering.clear(script.mod_name)
  storage.sprites_by_surface_cells = {}
  storage.sprite_update_queue = {}
  storage.sprite_update_queue_index = 1
  storage.sprite_cleanup_queue = {}
  storage.sprite_cleanup_index = 1
  storage.sprite_pollution_samples = nil
end

function Sprite.invalidate_pollution_samples()
  -- Only visuals use these samples; the solar calculation still reads live pollution.
  storage.sprite_pollution_samples = nil
end

function Sprite.on_surface_deleted(surface_index)
  storage.sprites_by_surface_cells[surface_index] = nil
  local samples = storage.sprite_pollution_samples
  if samples then samples[surface_index] = nil end
end

local function uncache(surface_index, key, sprite)
  local cached = storage.sprites_by_surface_cells[surface_index]
  if not cached or cached[key] ~= sprite then return end
  cached[key] = nil
  if not next(cached) then storage.sprites_by_surface_cells[surface_index] = nil end
  local samples = storage.sprite_pollution_samples
  local row = samples and samples[surface_index]
  if row then
    row[key] = nil
    if not next(row) then samples[surface_index] = nil end
  end
end

local function save_sample(surface_index, key, thickness, tick)
  local samples = storage.sprite_pollution_samples
  if not samples then
    samples = {}
    storage.sprite_pollution_samples = samples
  end
  local row = samples[surface_index]
  if not row then
    row = {}
    samples[surface_index] = row
  end
  local sample = row[key]
  if sample then
    sample.thickness, sample.tick = thickness, tick
  else
    sample = { thickness = thickness, tick = tick }
    row[key] = sample
  end
  return sample
end

local function sample_pollution(surface, surface_index, key, sprite, tick)
  local samples = storage.sprite_pollution_samples
  local row = samples and samples[surface_index]
  local sample = row and row[key]
  if sample and tick - sample.tick < Sprite.PollutionSampleInterval then return sample end
  return save_sample(surface_index, key, Pollution.thickness(surface, sprite.target.position), tick)
end

local function sync_appearance(entry)
  if entry.layer ~= Sprite.RenderLayer then
    if entry.sprite.render_layer ~= Sprite.RenderLayer then entry.sprite.render_layer = Sprite.RenderLayer end
    entry.layer = Sprite.RenderLayer
  end
  if entry.ttl_limit ~= Sprite.OutOfBoundsSpriteTTL then
    -- An increased limit applies on renewal, not to the expiry of a cloud left behind.
    if entry.sprite.time_to_live > Sprite.OutOfBoundsSpriteTTL then
      entry.sprite.time_to_live = Sprite.OutOfBoundsSpriteTTL
    end
    entry.ttl_limit = Sprite.OutOfBoundsSpriteTTL
  end
end

-- Bounded sweep: expired render objects must not leave an ever-growing map cache.
function Sprite.cleanup_expired()
  local queue = storage.sprite_cleanup_queue
  local index = storage.sprite_cleanup_index
  for _ = 1, math.min(8, #queue) do
    if index > #queue then index = 1 end
    local entry = queue[index]
    if entry.sprite.valid then
      sync_appearance(entry)
      index = index + 1
    else
      uncache(entry.surface, entry.key, entry.sprite)
      queue[index] = queue[#queue]
      queue[#queue] = nil
    end
  end
  storage.sprite_cleanup_index = index
end

--- @param surface LuaSurface
--- @param key number
--- @param sprite LuaRenderObject
local function add_to_cache(surface, key, sprite)
  if not storage.sprites_by_surface_cells[surface.index] then
    storage.sprites_by_surface_cells[surface.index] = {}
  end
  storage.sprites_by_surface_cells[surface.index][key] = sprite
  local queue = storage.sprite_cleanup_queue
  queue[#queue + 1] = { surface = surface.index, key = key, sprite = sprite,
    layer = Sprite.RenderLayer, ttl_limit = Sprite.OutOfBoundsSpriteTTL }
end

--- @param surface_index uint
--- @param key number
--- @return LuaRenderObject | nil
function Sprite.get_by_key(surface_index, key)
  local cells = storage.sprites_by_surface_cells[surface_index]
  if not cells then return nil end
  local cached = cells[key]
  if cached and cached.valid then
    return cached
  elseif cached then
    uncache(surface_index, key, cached)
  end
  return nil
end

--- @param surface LuaSurface
--- @param cell GridCell
--- @return LuaRenderObject | nil
function Sprite.get(surface, cell)
  return Sprite.get_by_key(surface.index, cell.key)
end

--- @param surface LuaSurface
--- @param cell GridCell
--- @param known_missing boolean | nil Only from the same discovery turn after get_by_key missed.
--- @return LuaRenderObject | nil, boolean created
function Sprite.ensure_existence_if_polluted(surface, cell, known_missing)
  if not known_missing then
    local cached = Sprite.get_by_key(surface.index, cell.key)
    if cached then
      cached.time_to_live = Sprite.OutOfBoundsSpriteTTL
      return cached, false
    end
  end

  local thickness = Pollution.thickness(surface, cell.center)
  local pollution = Sprite.Opacity * thickness
  if pollution <= 0 then
    return nil, false
  end

  local created = rendering.draw_sprite {
    sprite = "visible-pollutants-pollution",
    render_layer = Sprite.RenderLayer,
    surface = surface,
    target = {
      x = cell.center.x + math.random(-2, 2),
      y = cell.center.y + math.random(-2, 2),
    },
    orientation = math.random(),
    time_to_live = Sprite.OutOfBoundsSpriteTTL,
    tint = Pollution.color(surface, pollution),
  }

  add_to_cache(surface, cell.key, created)
  -- The ±2 tile jitter stays in the same 32-tile pollution chunk.
  save_sample(surface.index, cell.key, thickness, game.tick)
  return created, true
end

function Sprite.queue_sprites_for_update()
  -- Discovery runs before this refill and adds every new cloud to the cleanup queue.
  -- A completely empty cleanup queue guarantees there are no renders to service.
  if #storage.sprite_cleanup_queue > 0 then
    storage.sprite_update_queue = Proximity.get_sprites_near_players()
  end
  storage.sprite_update_queue_index = 1
end

---@return boolean finished if all sprites have been updated
function Sprite.incrementally_update_sprites_in_queue()
  local queue_length = #storage.sprite_update_queue
  if queue_length <= 0 then
    storage.sprite_update_queue_index = 1
    return true
  end
  local important_cells = Proximity.get_important_cells()
  local wind_directions = {}
  local tick = game.tick
  local next_index = math.min(storage.sprite_update_queue_index, queue_length)
  local end_index = math.min(next_index + Sprite.MaxUpdatesPerTick - 1, queue_length)
  for i = next_index, end_index do
    Sprite.update_sprite(storage.sprite_update_queue[i], important_cells, wind_directions, tick)
  end
  if end_index >= queue_length then
    storage.sprite_update_queue = {}
    storage.sprite_update_queue_index = 1
    return false -- finish on the next run
  else
    storage.sprite_update_queue_index = end_index + 1
    return false
  end
end

---@param queued SpriteUpdateQueueItem
---@param important_cells table<number, ImportantCells>
---@param tick uint | nil
function Sprite.update_sprite(queued, important_cells, wind_directions, tick)
  local sprite = queued.sprite
  if not sprite or not sprite.valid then return end
  local surface = sprite.surface
  local surface_index = surface.index
  local direction = wind_directions and wind_directions[surface_index]
  if direction == nil then
    direction = (surface.wind_orientation + 0.5) % 1 - 0.5
    if direction > 0 then direction = 1
    elseif direction < 0 then direction = -1
    else direction = 0 end
    if wind_directions then wind_directions[surface_index] = direction end
  end

  -- Keep the legacy RNG draw even in calm wind; skip the redundant render write.
  local rotation = Sprite.OrientationDelta * math.random() * direction
  if rotation ~= 0 then sprite.orientation = (sprite.orientation + rotation) % 1 end

  local max_opacity = 1
  local cells = important_cells[surface_index]
  local key = queued.key or queued.cell.key -- Read old saved queues without resetting renders.
  if cells then
    if cells.important[key] then
      max_opacity = Sprite.MaxImportantOpacity
    elseif cells.nearby[key] then
      max_opacity = Sprite.MaxNearbyOpacity
    end
  end

  tick = tick or game.tick
  local sample = sample_pollution(surface, surface_index, key, sprite, tick)
  local last_thickness = sprite.color.a
  if sample.thickness == 0 and last_thickness * (1 - Sprite.BlendIn) <= Sprite.DesiredStateEpsilon then
    if sample.tick ~= tick then
      -- Pollution may have returned during the fade. Do not retire a still-needed render.
      sample = save_sample(surface_index, key, Pollution.thickness(surface, sprite.target.position), tick)
    end
    if sample.thickness == 0 then
      uncache(surface_index, key, sprite)
      sprite.destroy()
      return
    end
  end

  local desired_thickness = math.min(Sprite.Opacity * sample.thickness, max_opacity)
  local thickness_difference = desired_thickness - last_thickness
  if thickness_difference > Sprite.DesiredStateEpsilon or thickness_difference < -Sprite.DesiredStateEpsilon then
    local blended = last_thickness * (1 - Sprite.BlendIn) + desired_thickness * Sprite.BlendIn
    sprite.color = Pollution.color(surface, blended)
  end
end

return Sprite
