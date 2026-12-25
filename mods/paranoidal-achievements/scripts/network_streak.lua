-- Each uninterrupted run belongs to one force, one goal and one live network.
-- Skip the remote query and the (potentially large) network list after completion.
local OWNER = 'paranoidal-robot-attrition'
local SAMPLE, MINUTE = 600, 3600

local function sample(force, entries, core)
  local data = core.force_data(force.index)
  local pending, minimum = {}, math.huge
  for _, entry in ipairs(entries) do
    if not core.is_done(force, entry) then
      pending[#pending + 1] = entry
      minimum = math.min(minimum, entry.params.busy)
    end
  end
  data.quiet_ticks, data.quiet_crashes = nil, nil
  if #pending == 0 then data.quiet_sky = nil; return end
  local crashes = remote.call(OWNER, 'get_crash_count', force.index)
  if type(crashes) ~= 'number' then data.quiet_sky = nil; return end
  local previous, tick = data.quiet_sky, game.tick
  if previous and (previous.crashes ~= crashes or tick - previous.tick ~= SAMPLE) then previous = nil end
  local current, longest = {}, {}
  for surface, networks in pairs(force.logistic_networks) do
    if not core.is_sandbox_surface(game.get_surface(surface)) then
      for _, network in ipairs(networks) do
        if network.valid then
          local busy = network.all_logistic_robots - network.available_logistic_robots
          if busy >= minimum then
            local id = network.network_id
            for _, entry in ipairs(pending) do
              if busy >= entry.params.busy then
                local key = entry.id
                local old = previous and previous.entries[key]
                local run = old and old[id]
                local ticks = run and run.network.valid and run.network == network and run.ticks + SAMPLE or 0
                local runs = current[key]
                if not runs then runs = {}; current[key] = runs end
                runs[id] = {network = network, ticks = ticks}
                longest[key] = math.max(longest[key] or 0, ticks)
              end
            end
          end
        end
      end
    end
  end
  for _, entry in ipairs(pending) do
    if (longest[entry.id] or 0) >= entry.amounts[1] * MINUTE then
      current[entry.id] = nil
      core.unlock(force, entry)
    end
  end
  data.quiet_sky = next(current) and {tick = tick, crashes = crashes, entries = current} or nil
end

return {every = SAMPLE, run = function(entries, core)
  local api = remote.interfaces[OWNER]
  if not (api and api.get_crash_count) then return end
  for _, force in ipairs(core.player_forces()) do sample(force, entries, core) end
end}
