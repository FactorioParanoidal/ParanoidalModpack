-- Ordinary fire is sized five seconds after the first flame in an 8x8 cell, then quenched
-- in waves from the outside. Acid has a separate short timer. Lightning and burning fluids
-- are exempt. A new wet period must never inherit a timer from a previous one.
local R = require("scripts.registry")
local M = {}
R.fire = M

local random, floor, ceil, min, max = math.random, math.floor, math.ceil, math.min, math.max
local CELL, BIG_FIRE, LOOK = 8, 20, 300
local WAVE_MIN, WAVE_MAX, WAVE_MEAN = 300, 600, 450
local MAX_STEAM = 14

local classes
local function class_of(name)
  if not classes then
    classes = {}
    local proto = prototypes.mod_data["paranoidal-rain"]
    local data = proto and proto.data or {}
    for _, n in ipairs(data.fire_acid or {}) do classes[n] = "acid" end
    for _, n in ipairs(data.fire_exempt or {}) do classes[n] = "exempt" end
  end
  return classes[name]
end

local function st()
  local s = storage.fire
  if not s then s = {cells = {}}; storage.fire = s end
  s.washes = s.washes or {}
  s.active = s.active or {}
  return s
end

function M.can_quench(index)
  if not storage.cfg.enabled or not R.surfaces.is_rain(index) then return false end
  local option = R.weather.option(index, "fire_quench")
  if option ~= nil then return option end
  return storage.cfg.fire_quench
end

local function wet(index)
  return M.can_quench(index) and R.weather.is_raining(index)
end

-- FireFlame has no unit_number. Use small tile buckets and actual entity equality,
-- not a position as identity: several different flames can occupy the same tile.
local function schedule_wash(s, index, fire, p)
  local washes = s.washes[index]
  if not washes then washes = {}; s.washes[index] = washes end
  local key = floor(p.x) .. ":" .. floor(p.y)
  local bucket = washes[key]
  if bucket then
    for _, job in ipairs(bucket) do if job.entity == fire then return end end
  else
    bucket = {}
    washes[key] = bucket
  end
  local job = {kind = "wash", entity = fire, surface_index = index, key = key}
  bucket[#bucket + 1] = job
  R.jobs.after(random(30, 120), job)
end

R.jobs.handler("wash", function(job)
  local index, fire = job.surface_index, job.entity
  if job.key then
    local washes = st().washes[index]
    local bucket = washes and washes[job.key]
    if not bucket then return end
    local slot
    for i, current in ipairs(bucket) do if current == job then slot = i; break end end
    if not slot then return end
    bucket[slot] = bucket[#bucket]
    bucket[#bucket] = nil
    if not bucket[1] then washes[job.key] = nil end
  end
  if fire and fire.valid and fire.surface_index == index and wet(index) then fire.destroy{raise_destroy = true} end
end)

-- Keep insertion order in fires for equal-distance waves. at/previous contain only
-- numeric indices and are rebuilt with the array, including for a pre-index save.
local function append(cell, fire, p)
  local tile = floor(p.x) % CELL + CELL * (floor(p.y) % CELL)
  local head = cell.at[tile]
  local i = head
  while i do
    if cell.fires[i] == fire then return false end
    i = cell.previous[i]
  end
  local n = #cell.fires + 1
  cell.fires[n], cell.at[tile], cell.previous[n] = fire, n, head
  return true
end

local function reset_members(cell)
  cell.fires, cell.at, cell.previous = {}, {}, {}
end

local function adopt(cell, index)
  if cell.at then return end
  local old = cell.fires
  reset_members(cell)
  for _, fire in ipairs(old) do
    if fire.valid and fire.surface_index == index and not append(cell, fire, fire.position) then
      cell.total = cell.total - 1
    end
  end
end

local function register(s, index, fire)
  local class = class_of(fire.name)
  if class == "exempt" then return end
  local p = fire.position
  if class == "acid" then return schedule_wash(s, index, fire, p) end
  local key = floor(p.x / CELL) .. ":" .. floor(p.y / CELL)
  local cells = s.cells[index]
  if not cells then cells = {}; s.cells[index] = cells end
  local cell = cells[key]
  if not cell then
    cell = {total = 0}
    reset_members(cell)
    cells[key] = cell
    R.jobs.after(LOOK, {kind = "quench", surface_index = index, key = key, cell = cell})
  else
    adopt(cell, index)
  end
  if append(cell, fire, p) then cell.total = cell.total + 1 end
end

function M.register(fire)
  if not (fire and fire.valid and fire.type == "fire") then return end
  local index = fire.surface_index
  if wet(index) then register(st(), index, fire) end
end

local function steam(surface, position, count, name)
  for _ = 1, count do
    surface.create_trivial_smoke{name = name,
      position = {position.x + random() * 1.2 - 0.6, position.y + random() * 1.2 - 0.6}}
  end
end

local function drop_cell(index, key, cell)
  local cells = st().cells[index]
  if not cells or cells[key] ~= cell then return end
  cells[key] = nil
  if next(cells) == nil then storage.fire.cells[index] = nil end
end

local function size_up(cell, job)
  local index = job.surface_index
  local old = cell.fires
  reset_members(cell)
  for _, fire in ipairs(old) do
    if fire.valid and fire.surface_index == index then append(cell, fire, fire.position) end
  end
  if not cell.fires[1] then return drop_cell(index, job.key, cell) end
  local duration = max(LOOK + WAVE_MIN, storage.cfg.fire_quench_ticks * min(1, cell.total / BIG_FIRE))
  cell.waves = max(1, floor((duration - LOOK) / WAVE_MEAN + 0.5))
  cell.interval = max(WAVE_MIN, min(WAVE_MAX, floor((duration - LOOK) / cell.waves)))
  R.jobs.after(cell.interval, job)
end

local function wave(surface, cell, job)
  local index, key = job.surface_index, job.key
  local fires, order, positions = cell.fires, {}, {}
  local sx, sy = 0, 0
  for i, fire in ipairs(fires) do
    if fire.valid and fire.surface_index == index then
      local p = fire.position
      order[#order + 1], positions[i] = i, p
      sx, sy = sx + p.x, sy + p.y
    end
  end
  local n = #order
  if n == 0 then return drop_cell(index, key, cell) end
  local centre = {x = sx / n, y = sy / n}
  local distances = {}
  for _, i in ipairs(order) do
    local p = positions[i]
    local dx, dy = p.x - centre.x, p.y - centre.y
    distances[i] = dx * dx + dy * dy
  end
  table.sort(order, function(a, b) return distances[a] > distances[b] end)

  -- A raised destroy event can remove another flame or add a new one immediately.
  -- Publish the survivors first and never overwrite additions made by callbacks.
  local k = ceil(n / cell.waves)
  reset_members(cell)
  for rank = k + 1, n do
    local i = order[rank]
    append(cell, fires[i], positions[i])
  end
  local quenched = 0
  for rank = 1, k do
    local i = order[rank]
    local fire = fires[i]
    if fire.valid and fire.surface_index == index then
      if quenched * 2 < MAX_STEAM then steam(surface, positions[i], 2, "prain-steam-small") end
      if fire.destroy{raise_destroy = true} then quenched = quenched + 1
      elseif fire.valid then append(cell, fire, fire.position) end
    end
    local cells = storage.fire.cells[index]
    if not cells or cells[key] ~= cell then return end
  end
  if quenched > 0 then
    R.lightning.stat("fires_quenched", quenched)
    surface.play_sound{path = "prain-hiss", position = centre, volume_modifier = 0.45}
  end
  if not cell.fires[1] then
    steam(surface, centre, min(MAX_STEAM, 2 + floor(cell.total / 3)), "prain-steam")
    return drop_cell(index, key, cell)
  end
  cell.waves = max(1, cell.waves - 1)
  R.jobs.after(cell.interval, job)
end

R.jobs.handler("quench", function(job)
  local index, key = job.surface_index, job.key
  local cells = st().cells[index]
  local cell = cells and cells[key]
  if not cell or job.cell and job.cell ~= cell then return end
  local surface = R.surfaces.get(index)
  if not surface or not wet(index) then return drop_cell(index, key, cell) end
  job.cell = cell
  adopt(cell, index)
  if not cell.waves then return size_up(cell, job) end
  wave(surface, cell, job)
end)

function M.forget(index)
  local s = storage.fire
  if not s then return end
  s.cells[index] = nil
  if s.washes then s.washes[index] = nil end
  if s.active then s.active[index] = nil end
end

-- One scan per transition into active quenching, including an option turned on mid-rain.
function M.reconcile(index)
  if not wet(index) then return M.forget(index) end
  local s = st()
  if s.active[index] then return end
  local surface = R.surfaces.get(index)
  if not surface then return end
  s.active[index] = true
  for _, fire in ipairs(surface.find_entities_filtered{type = "fire"}) do register(s, index, fire) end
end

local function register_at(index, source, target, position)
  if not wet(index) then return end
  local fire = source
  if not (fire and fire.valid and fire.type == "fire") then fire = target end
  if not (fire and fire.valid and fire.type == "fire") then
    local surface = R.surfaces.get(index)
    if not (surface and position) then return end
    fire = surface.find_entities_filtered{position = position, radius = 0.5, type = "fire", limit = 1}[1]
  end
  if fire and fire.surface_index == index then register(st(), index, fire) end
end

function M.on_created(event)
  register_at(event.surface_index, event.source_entity, event.target_entity, event.source_position or event.target_position)
end

-- Compatibility with prototypes that create the legacy marker explicitly.
function M.on_marker(event)
  local marker = event.entity
  if not (marker and marker.valid and marker.name == "prain-fire-marker") then return end
  register_at(marker.surface_index, event.source, nil, marker.position)
  marker.destroy()
end

return M
