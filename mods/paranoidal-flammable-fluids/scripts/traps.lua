-- Ruin traps for the "paranoidal" ruin set (AbandonedRuins-paranoidal, ruins "pd-flo-trap-*").
-- When a player comes close, the far end of the oil pipeline starts smoking, then ignites:
-- the fire crawls along the pipes to the tank, which overheats and blows up - a time bomb.
local FO = require("scripts.registry")
local C = require("scripts.config")

local M = {}
FO.traps = M

local CORE = "AbandonedRuins"

function M.on_ruin_spawned(event)
  local name = event.ruin_name
  if type(name) ~= "string" or name:sub(1, #C.TRAP_PREFIX) ~= C.TRAP_PREFIX then return end
  local surface = event.surface
  if not (surface and surface.valid and event.center) then return end
  storage.traps = storage.traps or {}
  table.insert(storage.traps, { surface = surface, x = event.center.x, y = event.center.y, half = event.half_size or 8 })
  M.sync()
end

---Ruin events are not saved by the core: subscribe in on_init and on_load.
function M.subscribe()
  local interface = remote.interfaces[CORE]
  if interface and interface["get_on_ruin_spawned_event"] then
    local event = remote.call(CORE, "get_on_ruin_spawned_event")
    if event then script.on_event(event, M.on_ruin_spawned) end
  end
end

local function distance2(a, b)
  local dx, dy = a.x - b.x, a.y - b.y
  return dx * dx + dy * dy
end

local function trigger(trap, player)
  local surface = trap.surface
  local area = { { trap.x - trap.half, trap.y - trap.half }, { trap.x + trap.half, trap.y + trap.half } }

  local tanks, first_tank = {}, nil
  for _, tank in pairs(surface.find_entities_filtered { area = area, type = "storage-tank" }) do
    local content = FO.fluids.measure(tank)
    if content and content.energy >= C.TANK_MIN_ENERGY and FO.tanks.is_tank(tank) then
      first_tank = first_tank or tank
      tanks[#tanks + 1] = tank.position
    end
  end
  if #tanks == 0 then return end -- already drained or destroyed: the trap is disarmed

  -- the fuse starts at the oil pipe farthest from every tank
  local start, start_distance, fuel
  for _, pipe in pairs(surface.find_entities_filtered { area = area, type = { "pipe", "pipe-to-ground" } }) do
    local content = FO.fluids.measure(pipe)
    if content and content.energy >= C.FUSE_MIN_ENERGY then
      local nearest, p = math.huge, pipe.position
      for _, tank in ipairs(tanks) do
        nearest = math.min(nearest, distance2(p, tank))
        if start_distance and nearest <= start_distance then break end
      end
      if not start_distance or nearest > start_distance then start, start_distance, fuel = pipe, nearest, content.fluid end
    end
  end

  FO.ach.player("flo-trap", player)
  if not start then
    FO.tanks.ignite(first_tank, { "flo-cause.trap" })
    return
  end
  -- smouldering before it catches fire
  local pos = start.position
  for _ = 1, 6 do
    surface.create_trivial_smoke { name = "flo-black-smoke", position = { pos.x + math.random() - 0.5, pos.y + math.random() - 0.5 } }
  end
  FO.sched.schedule(C.TRAP_DELAY, { kind = "trap", entity = start,
    edge = { index = 1, fluid = fuel, surface = surface.index, position = pos } })
end

FO.sched.register("trap", function(task)
  local entity = task.entity
  if not (entity and entity.valid) then return end
  local run = {}
  if entity.unit_number then run[entity.unit_number] = true end
  FO.sched.schedule(1, { kind = "fuse", entity = entity, chain = 0, cause = { "flo-cause.trap" },
    alert = true, run = run, edge = task.edge })
end)

local function visitors()
  local by_surface = {}
  for _, player in pairs(game.connected_players) do
    local character = player.character
    if character and character.valid then
      local index = character.surface_index
      local list = by_surface[index]
      if not list then list = {}; by_surface[index] = list end
      local p = character.position
      list[#list + 1] = { x = p.x, y = p.y, player = player }
    end
  end
  return by_surface
end

-- Remove tombstones in one stable pass, including traps appended during a trigger.
local function compact(traps)
  local n = 0
  for i = 1, #traps do
    if traps[i] then n = n + 1; traps[n] = traps[i] end
  end
  for i = n + 1, #traps do traps[i] = nil end
  if n == 0 then storage.traps = nil; M.sync() end
end

local function check()
  local traps = storage.traps
  if not traps then M.sync(); return end
  local players, changed = visitors(), false
  -- Preserve reverse trigger order and the first player on overlapping approaches.
  -- Tombstones keep the array dense even if a trigger causes another trap to be appended.
  for i = #traps, 1, -1 do
    local trap = traps[i]
    if not trap.surface.valid then
      traps[i], changed = false, true
    else
      local list = players[trap.surface.index]
      if list then
        local reach = trap.half + C.TRAP_MARGIN
        for _, p in ipairs(list) do
          if math.abs(p.x - trap.x) <= reach and math.abs(p.y - trap.y) <= reach then
            traps[i], changed = false, true
            trigger(trap, p.player)
            break
          end
        end
      end
    end
  end
  if changed then compact(traps) end
end

-- Match paranoidal-ruins' footprint, not just its centre. Regeneration must not
-- arm a new factory with a trap belonging to the deleted ruin.
local function overlaps(trap, chunks)
  local h = trap.half
  for x = math.floor((trap.x - h) / 32), math.floor((trap.x + h) / 32) do
    local column = chunks[x]
    if column then
      for y = math.floor((trap.y - h) / 32), math.floor((trap.y + h) / 32) do
        if column[y] then return true end
      end
    end
  end
  return false
end

function M.forget_surface(index, chunks)
  local traps = storage.traps
  if not traps then return end
  local changed = false
  for i, trap in ipairs(traps) do
    if trap and (not trap.surface.valid or (trap.surface.index == index and (not chunks or overlaps(trap, chunks)))) then
      traps[i], changed = false, true
    end
  end
  if changed then compact(traps) end
end

local function on_chunk_deleted(event)
  local chunks = {}
  for _, p in ipairs(event.positions) do
    local column = chunks[p.x]
    if not column then column = {}; chunks[p.x] = column end
    column[p.y] = true
  end
  M.forget_surface(event.surface_index, chunks)
end

local subscribed = false
function M.sync()
  local want = storage.traps ~= nil and next(storage.traps) ~= nil
  if want == subscribed then return end
  subscribed = want
  script.on_nth_tick(C.TRAP_INTERVAL, want and check or nil)
  script.on_event(defines.events.on_chunk_deleted, want and on_chunk_deleted or nil)
end

return M
