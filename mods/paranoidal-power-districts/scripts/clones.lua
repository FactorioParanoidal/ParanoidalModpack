-- Entity cloning can copy the body and its private helpers in any order.
-- The regular build path owns the new helpers. Retire only engine-created
-- duplicates, after collecting the copper wires the area clone actually made.
local S = require("shared")
local build = require("scripts.build")
local M = {}
local copper, player_wire = defines.wire_connector_id.pole_copper, defines.wire_origin.player
local parts = {[S.POLE_IN] = true, [S.POLE_OUT] = true, [S.POLE_ALT] = true,
  [S.LOAD_BANK_EEI] = true, [S.METER_EEI] = true}
for _, tier in ipairs(S.TIERS) do
  parts[tier.eei_in], parts[tier.eei_out] = true, true
end

function M.filters(bodies)
  local filters = {}
  for i, filter in ipairs(bodies) do filters[i] = filter end
  for name in pairs(parts) do filters[#filters + 1] = {filter = "name", name = name} end
  return filters
end

function M.on_clone(event, built)
  local src, dst = event.source, event.destination
  if not (dst and dst.valid) then return end
  if parts[dst.name] then
    local entry = {entity = dst}
    if src and src.valid and (dst.name == S.POLE_IN or dst.name == S.POLE_OUT) then
      local owner = storage.bush and storage.bush[src.unit_number]
      local m = owner and storage.tr[owner.u]
      if m and m.e.valid then
        local from, to, p = src.position, dst.position, m.e.position
        entry.name = m.e.name
        entry.x, entry.y = p.x + to.x - from.x, p.y + to.y - from.y
        entry.side = owner.s == "i" and "pin" or "pout"
      end
    end
    local pending = storage.cloned_parts or {}
    pending[#pending + 1] = entry
    storage.cloned_parts = pending
    return
  end
  local unit = src and src.valid and src.unit_number
  local m, lb = storage.tr[unit], storage.lb[unit]
  local tags = m and build.tags_of(m) or (lb and {ppd = {mode = lb.mode, w = lb.w}})
  built({entity = dst, tags = tags})
end

local function replacement(entry)
  local clone = entry.entity
  if not (entry.side and clone.valid) then return end
  for _, e in ipairs(clone.surface.find_entities_filtered{
    name = entry.name, position = {entry.x, entry.y}, radius = 0.1, force = clone.force,
  }) do
    local m = storage.tr[e.unit_number]
    local p = m and m[entry.side]
    if p and p.valid and p ~= clone and math.abs(p.position.x - clone.position.x) < 0.01
      and math.abs(p.position.y - clone.position.y) < 0.01 then return p.get_wire_connector(copper, true) end
  end
end

function M.finish()
  local pending = storage.cloned_parts
  if not pending then return end
  storage.cloned_parts = nil
  local endpoints, wires = {}, {}
  for _, entry in ipairs(pending) do
    local e = entry.entity
    if e.valid and e.unit_number then
      local target = replacement(entry)
      endpoints[e.unit_number] = target or false
      local con = target and e.get_wire_connector(copper, false)
      if con then
        for _, connection in ipairs(con.real_connections) do
          if connection.origin == player_wire then
            wires[#wires + 1] = {from = target, to = connection.target, unit = connection.target.owner.unit_number}
          end
        end
      end
    end
  end
  for _, entry in ipairs(pending) do
    if entry.entity.valid then entry.entity.destroy() end
  end
  for _, wire in ipairs(wires) do
    local to = endpoints[wire.unit]
    if to == nil then to = wire.to end
    local from = wire.from
    if from.valid and to and to.valid and from ~= to and from.owner.force == to.owner.force
      and from.owner.surface == to.owner.surface and not from.is_connected_to(to, player_wire) then
      from.connect_to(to, false, player_wire)
    end
  end
end

return M
