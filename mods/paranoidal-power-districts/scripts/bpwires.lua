-- Blueprint wires of the bushings (0.2.0). The bushing poles are hidden and not blueprintable, so a blueprint or a
-- copy-paste keeps their copper wires in the transformer's tags: the offset and name of every pole (or other
-- transformer) of the same blueprint that a bushing was wired to. When the transformer is built from it, the wires
-- come back to the poles standing there; poles still to be built get theirs when they are built. A rotated or flipped
-- blueprint is recognised from the matching poles/ghosts. Different equally supported transforms are not guessed.
local S = require("shared")

local M = {}
local copper = defines.wire_connector_id.pole_copper
local left = defines.wire_connector_id.power_switch_left_copper
local right = defines.wire_connector_id.power_switch_right_copper
local PLAYER = defines.wire_origin.player
local KEEP = 36000 -- a pending wire waits 10 min for its pole

local function key(x, y)
  return string.format("%d:%d", math.floor(x * 4 + 0.5), math.floor(y * 4 + 0.5))
end

-- variant 1 is the blueprint as it was made; 2-4 rotate by 90 degrees, 5-8 are the same flipped
local function transform(v, x, y)
  if v > 4 then x = -x end
  for _ = 1, (v - 1) % 4 do x, y = -y, x end
  return x, y
end

local function owner_of_bushing(pole)
  local b = storage.bush and storage.bush[pole.unit_number]
  return b and storage.tr[b.u], b and b.s
end

-- tags for one transformer: list of { s = "i"|"o", x, y, n = pole name } and for a wire to another transformer's bushing
-- { s, x, y, n = transformer name, t = "i"|"o" }; only targets that are in the same blueprint (index_of) are kept
function M.record(m, index_of)
  local out = {}
  local e = m.e
  if not (e and e.valid) then return out end
  local pos = e.position
  for side, pole in pairs({ i = m.pin, o = m.pout }) do
    local c = pole and pole.valid and pole.get_wire_connector(copper, false)
    if c then
      for _, w in ipairs(c.real_connections) do
        local o = w.target.owner
        if o.valid and o ~= m.ain and o ~= m.aout then
          if o.name == S.POLE_IN or o.name == S.POLE_OUT then
            local other, oside = owner_of_bushing(o)
            if other and other.e.valid and index_of[other.e.unit_number] then
              local op = other.e.position
              out[#out + 1] = { s = side, x = op.x - pos.x, y = op.y - pos.y, n = other.e.name, t = oside, q = other.e.quality.name }
            end
          elseif o.unit_number and index_of[o.unit_number] and (o.type == "electric-pole" or o.type == "power-switch") then
            local op = o.position
            out[#out + 1] = { s = side, x = op.x - pos.x, y = op.y - pos.y, n = o.name, q = o.quality.name, kind = o.type, port = w.target.wire_connector_id }
          end
        end
      end
    end
  end
  return out
end

local function matches(entity, x, y, w, force, ghost)
  if not entity.valid or entity.force ~= force or w.q and entity.quality.name ~= w.q then return false end
  local name = ghost and entity.ghost_name or entity.name
  local p = entity.position
  -- Upgrading a blueprint changes the entity name, not a neighbouring transformer's stored wire tag.
  local compatible = name == w.n or (w.t and S.TIER_BY_NAME[w.n] and S.TIER_BY_NAME[name])
  return compatible and (w.t or (ghost and entity.ghost_type or entity.type) == (w.kind or "electric-pole"))
    and math.abs(p.x - x) < 0.001 and math.abs(p.y - y) < 0.001
end

local function endpoint(e, x, y, w, ghost)
  local filter = { position = { x, y }, radius = 0.1, force = e.force }
  if ghost then filter.type = "entity-ghost" end
  if not w.t then
    if ghost then filter.ghost_name = w.n else filter.name = w.n end
  elseif not ghost then
    filter.type = "constant-combinator"
  end
  local found
  for _, part in ipairs(e.surface.find_entities_filtered(filter)) do
    if matches(part, x, y, w, e.force, ghost) then
      if found then return nil end
      found = part
    end
  end
  return found
end

-- The copper connector of a built pole, or the selected bushing of a built transformer.
local function connector(entity, w)
  if w.t then
    local m = storage.tr[entity.unit_number]
    local pole = m and m.e == entity and m[w.t == "i" and "pin" or "pout"]
    return pole and pole.valid and pole.get_wire_connector(copper, true)
  end
  return entity.get_wire_connector(w.port or copper, true)
end

local function connect(m, side, con)
  local pole = m[side == "i" and "pin" or "pout"]
  if not (pole and pole.valid and con and con.valid) then return false end
  local source = pole.get_wire_connector(copper, true)
  if not (source and source.valid) or source == con then return false end
  return source.is_connected_to(con, PLAYER) or source.connect_to(con, false, PLAYER)
end

local function add_pending(surface, x, y, entry)
  local s = storage.pending[surface.index]
  if not s then
    s = {}
    storage.pending[surface.index] = s
  end
  local k = key(x, y)
  local l = s[k]
  if not l then
    l = {}
    s[k] = l
  end
  entry.tick = game.tick
  l[#l + 1] = entry
end

local function valid_wire(w)
  return type(w) == "table" and type(w.x) == "number" and type(w.y) == "number"
    and math.abs(w.x) < math.huge and math.abs(w.y) < math.huge and type(w.n) == "string"
    and (w.s == "i" or w.s == "o") and (w.t == nil or w.t == "i" or w.t == "o")
    and (w.q == nil or type(w.q) == "string")
    and ((w.kind == nil and w.port == nil) or (not w.t and
      ((w.kind == "electric-pole" and w.port == copper) or (w.kind == "power-switch" and (w.port == left or w.port == right)))))
end

local function resolve(m, wires)
  local e = m.e
  local surface, pos = e.surface, e.position
  local best, best_n, best_signature, tied = nil, 0, nil, false
  local usable = {}
  for _, w in ipairs(wires) do
    if valid_wire(w) and prototypes.entity[w.n] and (not w.q or prototypes.quality[w.q]) then
      usable[#usable + 1] = w
    end
  end
  if #usable == 0 then return true end
  local observations = {}
  for v = 1, 8 do
    local n, signature = 0, {}
    for i, w in ipairs(usable) do
      local cache = observations[i]
      if not cache then cache = {}; observations[i] = cache end
      do
        local x, y = transform(v, w.x, w.y)
        x, y = pos.x + x, pos.y + y
        signature[#signature + 1] = ("%.6f:%.6f:%s:%s:%s:%s:%s:%s"):format(x, y, w.s, w.t or "", w.n, w.q or "", w.kind or "", w.port or "")
        -- Reflections of an axis-aligned wire often probe the same point.
        local k = signature[#signature]
        if cache[k] == nil then cache[k] = (endpoint(e, x, y, w) or endpoint(e, x, y, w, true)) ~= nil end
        if cache[k] then n = n + 1 end
      end
    end
    if n >= best_n and n > 0 then
      table.sort(signature)
      local id = table.concat(signature, "\n")
      if n > best_n then best, best_n, best_signature, tied = v, n, id, false
      elseif id ~= best_signature then tied = true end
    end
  end
  if tied or not best then return false end
  for _, w in ipairs(usable) do
    local x, y = transform(best, w.x, w.y)
    x, y = pos.x + x, pos.y + y
    local part = endpoint(e, x, y, w)
    local con = part and connector(part, w)
    if not con or not connect(m, w.s, con) then
      add_pending(surface, x, y, { u = m.unit, s = w.s, n = w.n, t = w.t, q = w.q, kind = w.kind, port = w.port, x = x, y = y })
    end
  end
  return true
end

function M.restore(m, wires)
  local e = m.e
  if not (e and e.valid and type(wires) == "table" and #wires > 0) then return end
  if not resolve(m, wires) then
    storage.bp_ambiguous = storage.bp_ambiguous or {}
    local pending = storage.bp_ambiguous[e.surface.index] or {}
    storage.bp_ambiguous[e.surface.index] = pending
    pending[m.unit] = { wires = wires, tick = game.tick }
  end
end

-- an entity was built where a recorded wire waits for it (a pole, or a transformer for bushing-to-bushing wires)
function M.on_built(entity)
  local si = entity.surface.index
  local unknown = storage.bp_ambiguous and storage.bp_ambiguous[si]
  if unknown then
    for u, row in pairs(unknown) do
      local m = storage.tr[u]
      if not m or not m.e.valid or m.e.surface ~= entity.surface or game.tick - row.tick >= KEEP
        or (m.e.force == entity.force and resolve(m, row.wires)) then unknown[u] = nil end
    end
    if not next(unknown) then storage.bp_ambiguous[si] = nil end
    if not next(storage.bp_ambiguous) then storage.bp_ambiguous = nil end
  end
  local s = storage.pending[si]
  if not s then return end
  local p = entity.position
  local k = key(p.x, p.y)
  local l = s[k]
  if not l then return end
  local keep = {}
  for _, w in ipairs(l) do
    local m = storage.tr[w.u]
    if m and m.e.valid and m.e.surface == entity.surface and game.tick - (w.tick or 0) < KEEP then
      if matches(entity, w.x or p.x, w.y or p.y, w, m.e.force) then
        local con = connector(entity, w)
        if not con or not connect(m, w.s, con) then keep[#keep + 1] = w end -- never substitute the other port
      else keep[#keep + 1] = w end
    end
  end
  s[k] = (#keep > 0) and keep or nil
  if not next(s) then storage.pending[si] = nil end
end

-- A moved body is no longer an anchor for its old blueprint coordinates.
function M.forget(unit, si)
  for k, entries in pairs(storage.pending[si] or {}) do
    for i = #entries, 1, -1 do if entries[i].u == unit then table.remove(entries, i) end end
    if #entries == 0 then storage.pending[si][k] = nil end
  end
  if storage.pending[si] and not next(storage.pending[si]) then storage.pending[si] = nil end
  local unknown = storage.bp_ambiguous and storage.bp_ambiguous[si]
  if unknown then
    unknown[unit] = nil
    if not next(unknown) then storage.bp_ambiguous[si] = nil end
    if not next(storage.bp_ambiguous) then storage.bp_ambiguous = nil end
  end
end

-- drop wires whose pole never came, and ambiguous restores that never gained a witness
function M.cleanup(t)
  for si, unknown in pairs(storage.bp_ambiguous or {}) do
    for u, row in pairs(unknown) do if not storage.tr[u] or t - row.tick >= KEEP then unknown[u] = nil end end
    if not next(unknown) then storage.bp_ambiguous[si] = nil end
  end
  if storage.bp_ambiguous and not next(storage.bp_ambiguous) then storage.bp_ambiguous = nil end
  for si, s in pairs(storage.pending) do
    for k, l in pairs(s) do
      local keep = {}
      for _, w in ipairs(l) do
        if t - (w.tick or 0) < KEEP and storage.tr[w.u] then keep[#keep + 1] = w end
      end
      s[k] = (#keep > 0) and keep or nil
    end
    if next(s) == nil then storage.pending[si] = nil end
  end
end

return M
