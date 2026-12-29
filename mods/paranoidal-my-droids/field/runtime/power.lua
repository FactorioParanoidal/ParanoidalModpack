local C = require("field.shared")
local U = require("field.runtime.common")
local M = {}

function M.set_terminal(e, fresh)
  if not U.valid(e) or e.name ~= C.terminal then return end
  e.electric_interface_mode = defines.electric_interface_mode.secondary_output
  e.input_flow_limit, e.output_flow_limit = 0, 60000/60
  e.power_usage, e.power_production = 0, 0
  if fresh then e.energy = 0 end
end

function M.charge(r, elapsed)
  local traction = math.max(0, C.traction - r.energy)
  -- With no terminal, an enabled RESERVE is a standby roadside service.
  local extra = r.role == "power" and r.enabled and r.freight < C.freight-C.epsilon
  if elapsed <= 0 or (traction <= C.epsilon and not extra) then return false end
  local e = r.input
  if not U.scope(r,e) then return false end
  local network = e.electric_network_id
  if not network or network == 0 then return false end
  extra = extra and (not r.ports[1] or U.scope(r,r.ports[1].entity))
  local wanted = traction + (extra and (C.freight - r.freight) or 0)
  local before = e.energy
  local requested = math.min(before, wanted, elapsed * (r.role == "power" and C.power_rate or C.charge_rate))
  if requested <= C.epsilon then return false end
  e.energy = math.max(0, before - requested)
  local received = math.min(requested, math.max(0,before - e.energy))
  local motor = math.min(traction, received)
  r.energy = r.energy + motor
  if extra then r.freight = math.min(C.freight, r.freight + received - motor) end
  return received > C.epsilon
end

-- A stalled chassis only needs the return reserve (45 s at 8 kW plus margin).
-- Even a self-start debits the separate, previously charged freight battery.
function M.jump_cost(target)
  return math.max(0,C.reserve-target.energy)/C.efficiency
end

function M.jump(source,target)
  if source.role~="power" or target.phase~="stranded" then return 0 end
  local cost=M.jump_cost(target)
  if cost<=C.epsilon or source.freight<cost then return 0 end
  local previous=target.energy
  source.freight=source.freight-cost
  target.energy=C.reserve
  return target.energy-previous
end

function M.networks(r, endpoint)
  if not U.scope(r,endpoint) or endpoint.name ~= C.terminal then return false, "target-lost" end
  if not U.scope(r,r.input) then return false, "unpowered" end
  local a,b = r.input.electric_network_id, endpoint.electric_network_id
  if not a or not b or a == 0 or b == 0 then return false, "no-net" end
  if a == b then return false, "same-net" end
  return true
end

function M.deliver(r, endpoint)
  local ok, why = M.networks(r,endpoint)
  if not ok then return 0, why end
  local cap = math.min(C.terminal_cap, endpoint.electric_buffer_size or 0)
  local before = endpoint.energy
  local x = math.min(r.freight, math.max(0, cap - before) / C.efficiency)
  if x <= C.epsilon then return 0, "terminal-ready" end
  endpoint.energy = math.min(cap, before + C.efficiency * x)
  local credited = math.max(0,endpoint.energy - before)
  r.freight = math.max(0, r.freight - credited / C.efficiency)
  if credited <= C.epsilon then return 0, "transfer-blocked" end
  return credited
end

return M
