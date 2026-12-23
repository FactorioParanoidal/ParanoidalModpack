-- Fuse: fire crawls pipe by pipe through connected fluid boxes while they hold flammable fluid.
-- Every step lights a flame on the pipe, scorches it and passes on after C.FUSE_DELAY ticks.
-- Empty pipes, pumps and valves stop it; a storage tank on the way starts overheating.
local FO = require("scripts.registry")
local C = require("scripts.config")

local M = {}
FO.fuse = M

---Light the fuse on an entity (each entity burns once per fire).
function M.ignite(entity, chain, cause, run, edge)
  if not (entity and entity.valid) or C.FUSE_STOP_TYPES[entity.type] then return end
  run = run or {}
  local id = entity.unit_number
  local pending = id and run[id]
  if pending == true then return end -- already handled, direct ignition or a legacy reservation
  if pending and (not edge or (edge.source == pending.source and edge.from == pending.from and
      edge.index == pending.index and edge.fluid == pending.fluid and edge.surface == pending.surface and
      edge.position.x == pending.position.x and edge.position.y == pending.position.y)) then return end
  local delay = C.FUSE_DELAY * FO.weather.slowdown(entity.surface)
  if pending then
    -- Keep one scheduled task, not one per incoming pipe. An alternative can
    -- take over only if the original route fails, and never before it is due.
    local other = pending.alternatives or {}
    pending.alternatives = other
    edge.due, edge.chain, edge.cause = game.tick + math.max(1, math.floor(delay)), chain or 0, cause
    local i = #other + 1
    while i > 1 and other[i - 1].due > edge.due do i = i - 1 end
    table.insert(other, i, edge)
    return
  end
  if id then run[id] = edge or true end
  FO.sched.schedule(delay,
    { kind = "fuse", entity = entity, chain = chain or 0, cause = cause, run = run, edge = edge })
end

-- Snapshot the receiving storage before damage can disconnect the source. Only
-- the incoming box may forward a spark; a new explosion can reach every box.
local NO_PORTS = {}
function M.contacts(entity, only_box, ports, run)
  local out
  for k = only_box or 1, only_box or entity.fluids_count do
    local connections = ports or entity.get_fluid_box_pipe_connections(k)
    for _, port in pairs(connections or NO_PORTS) do
      local target, index = port.target, port.target_fluidbox_index
      if target and target.valid and not (run and run[target.unit_number] == true) and not C.FUSE_STOP_TYPES[target.type] then
        local fluid = FO.fluids.fuse_fuel(target, index)
        if fluid then
          out = out or {}
          out[#out + 1] = { entity = target, index = index, fluid = fluid.name,
            surface = target.surface_index, position = target.position, source = entity, from = k }
        end
      end
    end
  end
  return out
end

function M.spread(contacts, depth, cause, run)
  if not contacts then return end
  for _, edge in ipairs(contacts) do M.ignite(edge.entity, depth, cause, run, edge) end
end

local function received_fuel(entity, edge)
  local index = edge.index
  if entity.surface_index ~= edge.surface then return end
  local p = entity.position
  if p.x ~= edge.position.x or p.y ~= edge.position.y then return end
  local fluid = FO.fluids.fuse_fuel(entity, index)
  if not fluid or fluid.name ~= edge.fluid then return end
  -- A destroyed source leaves a launched spark; a still-live, disconnected pipe does not.
  local source = edge.source
  if source and source.valid then
    if not edge.from then return end
    local ports = entity.get_fluid_box_pipe_connections(index)
    for _, back in pairs(ports or NO_PORTS) do
      if back.target == source and back.target_fluidbox_index == edge.from then return fluid, ports end
    end
    return
  end
  return fluid
end

local function scorch(entity, damage, damage_type)
  entity.damage(damage, "neutral", damage_type)
end

local function step(task)
  local entity = task.entity
  if not (entity and entity.valid) then return end
  local entity_type = entity.type
  if C.FUSE_STOP_TYPES[entity_type] then return end
  local run, id = task.run or {}, entity.unit_number
  if FO.protection.entity(entity) then
    if id then run[id] = true end
    return
  end
  local tank = entity_type == "storage-tank" and FO.tanks.is_tank(entity)
  local edge, fluid, ports, content = task.edge
  while edge do
    fluid, ports = received_fuel(entity, edge)
    if fluid then
      if tank then break end
      content = FO.fluids.measure(entity, edge.index, fluid)
      if content and content.energy >= C.FUSE_MIN_ENERGY then break end
    end
    local other = edge.alternatives
    if not other then
      if id and run[id] == edge then run[id] = nil end
      return
    end
    edge = table.remove(other, 1)
    if other[1] then edge.alternatives = other end
    run[id] = edge
    task.edge, task.chain, task.cause = edge, edge.chain, edge.cause
    if edge.due > game.tick then
      FO.sched.schedule(edge.due - game.tick, task)
      return
    end
  end
  if id then run[id] = true end
  local chain = task.chain or 0
  if tank then
    FO.tanks.ignite(entity, task.cause or { "flo-cause.fuse" }, run, chain)
    return
  end

  if not edge then content = FO.fluids.measure(entity) end
  if not content or content.energy < C.FUSE_MIN_ENERGY then return end

  local surface, pos = entity.surface, entity.position
  local flame = surface.create_entity { name = "oil-fire-flame", position = pos, force = "neutral" }
  if chain % 4 == 0 then surface.create_entity { name = "explosion", position = pos } end
  if task.alert and flame then FO.alerts.trap(flame) end

  local contacts = M.contacts(entity, edge and edge.index, ports, run)
  local damage = FO.core.damage(content.energy)
  if damage > 0 then FO.core.guarded_fuse(run, chain, scorch, entity, damage, "fire") end

  M.spread(contacts, chain + 1, task.cause, run)
  if chain + 1 == C.FUSE_ACHIEVEMENT then FO.ach.near("flo-fuse", surface, pos, 150) end
end

FO.sched.register("fuse", step)

return M
