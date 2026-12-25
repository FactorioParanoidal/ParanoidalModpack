-- Highlighting a district, finding the bypass wire, the energy map on the game map.
local S = require("shared")
local engine = require("scripts.engine")
local U = require("scripts.util")

local M = {}
local copper = defines.wire_connector_id.pole_copper
local LIMIT_POLES = 2000

-- Walk physical copper connectors of this force and surface. The two sides of
-- an open switch are different vertices, even if its body is reachable twice.
local function walk(start, limit, goal)
  local seen, queue, poles = {}, {}, {}
  local head, truncated = 1, false
  local force, surface = start.force, start.surface
  local function add(e, port, prev)
    if not e.valid or e.force ~= force or e.surface ~= surface then return end
    local kind, u = e.type, e.unit_number
    if kind ~= "electric-pole" and kind ~= "power-switch" then return end
    local ports = seen[u]
    if ports == true or (ports and ports[port]) then return end
    if #queue >= limit then truncated = true; return end
    if kind == "electric-pole" then
      poles[#poles+1], seen[u] = e, true
    else
      ports = ports or {}
      ports[port], seen[u] = true, ports
    end
    queue[#queue+1] = {e=e, port=port, prev=goal and prev}
  end
  add(start, copper)
  local left, right = defines.wire_connector_id.power_switch_left_copper, defines.wire_connector_id.power_switch_right_copper
  while queue[head] do
    local row = queue[head]
    local e = row.e
    if e == goal then
      local path, last = {}, nil
      while row do
        if row.e ~= last then path[#path+1], last = row.e, row.e end
        row = row.prev and queue[row.prev]
      end
      return poles, path -- goal to start
    end
    local con = e.get_wire_connector(row.port, false)
    if con then
      for _, c in ipairs(con.real_connections) do add(c.target.owner, c.target.wire_connector_id, head) end
    end
    if e.type == "power-switch" and e.power_switch_state then
      add(e, row.port == left and right or left, head)
    end
    head = head + 1
  end
  return poles, nil, truncated
end

local function area_of(pole)
  local d = pole.prototype.get_supply_area_distance(pole.quality) or 0
  local p = pole.position
  return { x = p.x - d, y = p.y - d }, { x = p.x + d, y = p.y + d }
end

function M.show_district(player, m)
  if not (m and m.e.valid and player.force == m.e.force and m.pout and m.pout.valid) then return end
  local poles, _, truncated = walk(m.pout, LIMIT_POLES)
  local c = S.COLORS[m.color or 1]
  local fill = { r = c.r * 0.25, g = c.g * 0.25, b = c.b * 0.25, a = 0.25 }
  local n = 0
  for _, p in ipairs(poles) do
    local lt, rb = area_of(p)
    if rb.x > lt.x then
      rendering.draw_rectangle({ color = fill, filled = true, left_top = lt, right_bottom = rb, surface = p.surface,
        time_to_live = 600, players = { player }, forces = {m.e.force}, draw_on_ground = true })
      rendering.draw_rectangle({ color = c, width = 2, filled = false, left_top = lt, right_bottom = rb, surface = p.surface,
        time_to_live = 600, players = { player }, forces = {m.e.force} })
      n = n + 1
    end
  end
  local text = { "ppd-flying.district", engine.name_of(m), n }
  if truncated then text = { "", text, "…" } end
  player.create_local_flying_text({ text = text, position = m.e.position, surface = m.e.surface })
end

-- the copper path from the input bushing to the output bushing
function M.find_wire(player, m)
  if not (m and m.e.valid and player.force == m.e.force and m.pin and m.pin.valid and m.pout and m.pout.valid) then return end
  local _, path, truncated = walk(m.pin, LIMIT_POLES * 5, m.pout)
  if not path then
    player.create_local_flying_text({ text = { truncated and "ppd-flying.path-limit" or "ppd-flying.no-path", LIMIT_POLES * 5 }, position = m.e.position, surface = m.e.surface })
    return
  end
  for i = 1, math.min(5000, #path - 1) do
    local node, prev = path[i], path[i+1]
    rendering.draw_line({ color = { 1, 0.3, 0.2 }, width = 4, from = prev, to = node, surface = node.surface,
      time_to_live = 900, players = { player }, forces = {m.e.force} })
  end
  player.create_local_flying_text({ text = { "ppd-flying.path", #path - 1 }, position = m.e.position, surface = m.e.surface })
end

---------------------------------------------------------------- energy map (chart layer)

local function players_list()
  local list = {}
  for pi in pairs(storage.emap_players) do
    local p = game.get_player(pi)
    if p and p.connected then
      local f = p.force.index
      list[f] = list[f] or {}
      list[f][#list[f] + 1] = p
    end
  end
  return list
end

local function destroy_objs(objs)
  if not objs then return end
  for _, o in pairs(objs) do
    if o and o.valid then o.destroy() end
  end
end

function M.clear_all()
  for did, objs in pairs(storage.emap) do
    destroy_objs(objs)
    storage.emap[did] = nil
  end
end

local function draw_district(ds, plist)
  local lead = storage.tr[ds.lead]
  if not (lead and lead.e.valid and lead.pout and lead.pout.valid) then return nil end
  plist = plist[lead.e.force.index]
  if not plist or #plist == 0 or lead.e.force.index ~= ds.force then return nil end
  local poles = walk(lead.pout, LIMIT_POLES)
  local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
  for _, p in ipairs(poles) do
    local lt, rb = area_of(p)
    if rb.x > lt.x then
      if lt.x < x1 then x1 = lt.x end
      if lt.y < y1 then y1 = lt.y end
      if rb.x > x2 then x2 = rb.x end
      if rb.y > y2 then y2 = rb.y end
    end
  end
  local surface = lead.e.surface
  local objs = {}
  local st = engine.STATUS[ds.status] or engine.STATUS.idle
  local c = S.COLORS[lead.color or 1]
  if x1 < x2 then
    objs[#objs + 1] = rendering.draw_rectangle({ color = { r = c.r * 0.3, g = c.g * 0.3, b = c.b * 0.3, a = 0.3 }, filled = true,
      left_top = { x1, y1 }, right_bottom = { x2, y2 }, surface = surface, players = plist, forces = {lead.e.force}, render_mode = "chart" })
    objs[#objs + 1] = rendering.draw_rectangle({ color = st.color, width = 3, filled = false,
      left_top = { x1, y1 }, right_bottom = { x2, y2 }, surface = surface, players = plist, forces = {lead.e.force}, render_mode = "chart" })
  end
  local b = math.floor((ds.bonus or 0) * 1000 + 0.5)
  local text = { "", engine.name_of(lead), " · ", math.floor((ds.r or 0) * 100 + 0.5), " %" }
  if b > 0 then text[#text + 1] = { "", " · +", U.num(b / 10, 1), " %" } end
  objs[#objs + 1] = rendering.draw_text({ text = text, surface = surface, target = lead.e.position, color = st.color,
    scale = 1.4, alignment = "center", players = plist, forces = {lead.e.force}, render_mode = "chart", scale_with_zoom = true })
  for _, u in ipairs(ds.units or {}) do
    local m = storage.tr[u]
    if m and m.e.valid and m.e.force == lead.e.force then
      objs[#objs + 1] = rendering.draw_sprite({ sprite = "item/" .. m.e.name, target = { type = "entity", entity = m.e, offset = { 0, 1.2 } },
        surface = surface, x_scale = 1, y_scale = 1, players = plist, forces = {lead.e.force}, render_mode = "chart" })
    end
  end
  return objs
end

function M.toggle(player)
  local pi = player.index
  if storage.emap_players[pi] then storage.emap_players[pi] = nil else storage.emap_players[pi] = true end
  M.redraw_all()
  return storage.emap_players[pi] ~= nil
end

function M.redraw_all()
  M.clear_all()
  local plist = players_list()
  if not next(plist) then return end
  for did, ds in pairs(storage.dist) do
    storage.emap[did] = draw_district(ds, plist)
  end
end

-- called every 60 ticks: redraw one district (round robin) while somebody has the map on
function M.tick()
  if not next(storage.emap_players) then
    if next(storage.emap) then M.clear_all() end
    return
  end
  local plist = players_list()
  if not next(plist) then M.clear_all(); return end
  local key = storage.emap_cursor
  if key ~= nil and storage.dist[key] == nil then key = nil end
  key = next(storage.dist, key) or next(storage.dist)
  storage.emap_cursor = key
  for did, objs in pairs(storage.emap) do
    if not storage.dist[did] then
      destroy_objs(objs)
      storage.emap[did] = nil
    end
  end
  if key == nil then return end
  destroy_objs(storage.emap[key])
  storage.emap[key] = draw_district(storage.dist[key], plist)
end

return M
