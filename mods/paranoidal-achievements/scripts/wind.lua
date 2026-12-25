-- The owner reports the underlying wind, including intermittent dips between
-- observations. A turbine's buffer also covers seasonal output and cannot date a storm.
local M = {}
local PERIOD = 600
local OWNER = 'Wind-Turbines-Reforged'

function M.prepare(entry)
  local names = {}
  for _, name in ipairs(entry.params.names) do
    if prototypes.entity[name] then names[#names + 1] = name end
  end
  entry.turbines = names
  return #names > 0
end

local function weather()
  local api = remote.interfaces[OWNER]
  if not (api and api.get_wind) then return end
  local ok, wind = pcall(remote.call, OWNER, 'get_wind')
  if ok and type(wind) == 'table' and type(wind.share) == 'number' then return wind end
end

-- Compatibility with owners lacking get_wind: a zero-output turbine can still
-- demonstrate calm. Never use a lab or a different force's turbine as evidence.
local function still(world, force, names, core)
  local turbine = world.turbine
  if not (turbine and turbine.valid and turbine.force == force and not core.is_sandbox_surface(turbine.surface)) then
    turbine = nil
    for _, surface in pairs(game.surfaces) do
      if not core.is_sandbox_surface(surface) then
        turbine = surface.find_entities_filtered{name = names, force = force, limit = 1}[1]
        if turbine then break end
      end
    end
    world.turbine = turbine
  end
  if not turbine then return false end
  local buffer = turbine.electric_buffer_size
  return buffer and buffer > 0 and turbine.power_production / buffer <= 0.001
end

function M.calm(entries, core)
  local wind = weather()
  if wind and wind.share > 0.001 then return end
  local world = core.world()
  if wind then world.turbine, world.turbine_search = nil, nil end
  for _, force in ipairs(core.player_forces()) do
    for _, entry in ipairs(entries) do
      if not core.is_done(force, entry) and core.count_entities(force, entry.turbines) >= entry.amounts[1]
        and (wind or still(world, force, entry.turbines, core)) then core.unlock(force, entry) end
    end
  end
end

function M.storm(entries, core)
  local world, now = core.world(), game.tick
  local wind = weather()
  if not (wind and wind.share >= 0.999 and type(wind.full_since) == 'number') then
    world.storm_first, world.storm_last, world.storms = nil, nil, nil
    return
  end
  local forces = core.player_forces()
  -- Wind is global; ownership is not. Legacy global windows don't identify an owner.
  local previous, current = world.storms or {}, {}
  world.storm_first, world.storm_last = nil, nil
  for _, entry in ipairs(entries) do
    local old, active = previous[entry.id] or {}, {}
    for _, force in ipairs(forces) do
      if not core.is_done(force, entry) and core.count_entities(force, entry.turbines) > 0 then
        local window = old[force.index]
        local first = window and window.last == now - PERIOD and window.first or now
        first = math.max(first, wind.full_since)
        if now - first >= entry.amounts[1] * 60 then
          core.unlock(force, entry)
        else
          active[force.index] = {first = first, last = now}
        end
      end
    end
    if next(active) then current[entry.id] = active end
  end
  world.storms = next(current) and current or nil
end

M.period = PERIOD
return M
