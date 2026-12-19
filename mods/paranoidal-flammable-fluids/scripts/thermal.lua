-- Material failure, not fuel combustion: hot contents destroy wood/plastic even in a fire safety zone.
-- Only registered vulnerable pipes are sampled; no map scans during ordinary updates.
local FO = require("scripts.registry")
local C = require("scripts.config")
local M = {}
FO.thermal = M

local MATERIALS = C.PIPE_MATERIALS
local REGISTRY_SCHEMA = 2 -- adds plastic to saves whose wood-only registry is already discovered

function M.names()
  local out = {}
  for name in pairs(MATERIALS) do
    if prototypes.entity[name] then out[#out + 1] = name end
  end
  table.sort(out)
  return out
end

local function add(entity)
  if not (entity and entity.valid and MATERIALS[entity.name] and entity.unit_number) then return end
  local s = storage.thermal
  if not s then s = { list = {}, by_id = {}, cursor = 1 }; storage.thermal = s end
  local id = entity.unit_number
  if s.by_id[id] then return end
  local rec = { entity = entity, id = id, last = game.tick, exposure = 0 }
  s.list[#s.list + 1] = rec
  s.by_id[id] = rec
end

function M.on_built(event)
  add(event.entity or event.destination)
end

-- Also discovers old pipes when this code is loaded into a save without a version change.
function M.sync()
  local s = storage.thermal
  if not s then s = { list = {}, by_id = {}, cursor = 1 }; storage.thermal = s end
  s.discovered = true
  s.schema = REGISTRY_SCHEMA
  local names = M.names()
  if #names == 0 then return end
  for _, surface in pairs(game.surfaces) do
    for _, entity in pairs(surface.find_entities_filtered { name = names }) do add(entity) end
  end
end

local function hot_contents(entity)
  for i = 1, entity.fluids_count do
    local fluid = entity.get_fluid(i)
    if fluid and fluid.amount >= C.PIPE_MIN_AMOUNT and fluid.temperature > C.PIPE_SAFE_TEMPERATURE then
      return fluid, i
    end
  end
end

-- Full pipe failure time at constant temperature; trace amounts heat more slowly.
local function duration(fluid)
  local seconds = math.max(20, math.min(120, 120 * (200 / (fluid.temperature - C.PIPE_SAFE_TEMPERATURE)) ^ 1.2))
  return seconds * 60 / math.min(1, fluid.amount / C.PIPE_HEATING_AMOUNT)
end

local function emit(entity, elapsed)
  local pollution = MATERIALS[entity.name].pollution
  if pollution and elapsed > 0 then
    -- Fixed material rate, attributed to the pipe rather than the fluid or individual flames.
    entity.surface.pollute(entity.position, pollution * elapsed / 60, entity.name)
  end
end

local function clear_fire(entity)
  for _, fire in pairs(entity.surface.find_entities_filtered {
    name = "flo-pipe-fire", position = entity.position, radius = 0.4,
  }) do fire.destroy() end
end

local function sample(rec, entity, tick)
  local last = rec.last
  rec.last = tick
  local fluid = hot_contents(entity)
  local before = rec.exposure
  -- A fully cold pipe still advances its sample timestamp, but has nothing to cool or clear.
  if not fluid and before == 0 and rec.hot == nil and rec.warned == nil then return end
  local elapsed = math.max(0, tick - last)
  if not fluid then
    if rec.hot and before > 0 then clear_fire(entity) end
    rec.hot = nil
    rec.exposure = math.max(0, before - elapsed / C.PIPE_COOL_TIME)
    if rec.exposure == 0 then
      rec.warned = nil
      local exposed = storage.thermal.exposed
      if exposed then exposed[rec.id] = nil end
    end
    return
  end
  -- Bound only first detection; sustained backlog must not discard heating time forever.
  if not rec.hot then elapsed = math.min(C.PIPE_MAX_ELAPSED, elapsed) end
  rec.hot = true
  emit(entity, elapsed)
  rec.exposure = math.min(1, before + elapsed / duration(fluid))
  if before == 0 and rec.exposure > 0 then
    local exposed = storage.thermal.exposed
    if exposed then exposed[rec.id] = rec end
  end
  if not rec.warned then
    rec.warned = true
    FO.alerts.pipe(entity, fluid)
  end
  if not rec.fx_tick or tick - rec.fx_tick >= C.PIPE_FX_INTERVAL then
    rec.fx_tick = tick
    local pos, surface = entity.position, entity.surface
    surface.create_trivial_smoke { name = MATERIALS[entity.name].smoke, position = pos }
    if rec.exposure >= 0.25 and tick >= (rec.quenched_until or 0) and not FO.protection.entity(entity) then
      surface.create_entity { name = "flo-pipe-fire", position = pos, force = "neutral" }
    end
  end
  if rec.exposure >= 1 then
    -- Repair bots and water cannot make wood/plastic permanent conduits for molten metal.
    entity.damage(entity.health + entity.max_health, "neutral", "flo-thermal")
  elseif rec.exposure > 0.25 then
    local a = math.max(0.25, before)
    local damage = entity.max_health * (rec.exposure ^ 3 - a ^ 3) / (1 - 0.25 ^ 3)
    if damage > 0 then entity.damage(damage, "neutral", "flo-thermal") end
  end
end

function M.update(event)
  if not storage.thermal or storage.thermal.schema ~= REGISTRY_SCHEMA then M.sync() end
  local s = storage.thermal
  local list = s.list
  local length = #list
  if length == 0 then return end
  local count = math.min(length, C.PIPE_CHECK_BUDGET, math.max(1, math.ceil(length * FO.safety.STEP / C.PIPE_CHECK_PERIOD)))
  for _ = 1, count do
    -- Sampling can cause synchronous damage and death; read the current registry length each turn.
    length = #list
    if length == 0 then break end
    if s.cursor > length then s.cursor = 1 end
    local rec = list[s.cursor]
    local entity = rec.entity
    if entity.valid and MATERIALS[entity.name] then
      sample(rec, entity, event.tick)
      s.cursor = s.cursor + 1
    else
      if s.exposed then s.exposed[rec.id] = nil end
      s.by_id[rec.id] = nil
      list[s.cursor] = list[length]
      list[length] = nil
    end
  end
end

-- Called before the ordinary death handler measures the (now drained) contents.
-- Debit only this pipe's own share, never the entire connected fluid segment.
function M.on_died(entity)
  if not MATERIALS[entity.name] then return end
  local fluid, index = hot_contents(entity)
  if not fluid then return end
  local s = storage.thermal
  local rec = s and s.by_id[entity.unit_number]
  if rec and rec.hot then
    emit(entity, math.max(0, game.tick - rec.last))
    rec.last = game.tick -- sample-triggered death has zero remainder; never pay that interval twice
  end
  local amount = entity.extract_fluid {
    name = fluid.name, temperature = fluid.temperature,
    amount = math.min(fluid.amount, entity.get_fluid_capacity(index)),
  }
  -- get_fluid returned a value, not a live box. Only the extracted share feeds the blast.
  fluid.amount = amount
  if amount >= C.PIPE_MIN_AMOUNT then
    FO.sched.schedule(1, { kind = "hot-spill", surface = entity.surface, position = entity.position,
      temperature = fluid.temperature, amount = amount })
  end
  return FO.fluids.measure(entity, index, fluid), true
end

FO.sched.register("hot-spill", function(task)
  local surface, pos = task.surface, task.position
  if not surface.valid then return end
  -- Small local heat pulse, no oil explosion, fuel charge or pipe fuse for a metal melt.
  local scale = math.min(1, task.amount / 100) * math.min(2, (task.temperature - C.PIPE_SAFE_TEMPERATURE) / 800)
  FO.core.guarded(FO.fx.damage_area, surface, pos, 2, 20 * scale, "neutral", "flo-thermal")
  if not FO.protection.covers(surface, pos) then
    surface.create_entity { name = "flo-hot-spill", position = pos, force = "neutral" }
    surface.create_entity { name = "flo-pipe-fire", position = pos, force = "neutral" }
  end
end)

-- Water puts out the exterior fire; it neither changes the fluid nor erases thermal exposure.
function M.extinguish(entity)
  local s = storage.thermal
  local rec = s and s.by_id[entity.unit_number]
  if not rec or rec.exposure <= 0 then return false end
  rec.quenched_until = game.tick + C.PIPE_QUENCH_TIME
  clear_fire(entity)
  return true
end

function M.extinguish_area(surface_index, position, radius)
  local s = storage.thermal
  if not s then return 0 end
  -- Build only on first area use, including saves made before this index existed.
  if not s.exposed then
    s.exposed = {}
    for _, rec in ipairs(s.list) do
      if rec.exposure > 0 then s.exposed[rec.id] = rec end
    end
  end
  local count = 0
  for _, rec in pairs(s.exposed) do
    local entity = rec.entity
    if FO.fx.in_reach(entity, surface_index, position, radius) and M.extinguish(entity) then
      count = count + 1
    end
  end
  return count
end

return M
