-- Ordinary ruins: a working part of the factory, not a second quest system.
-- Commission once, point it out on discovery, then leave it to the player.
local W = {}
local function msg(key, ...) return { "pd-worksite." .. key, ... } end
local function valid(e) return e and e.valid end
local function original(e) return valid(e) and e.force == game.forces.neutral end

-- Only plain, stackable belt parts from the newly filled stock box. No item
-- is generated here. A missing belt or rejected insertion leaves it in place.
local BELT, UNDER = "bob-basic-transport-belt", "bob-basic-underground-belt"
local function load_one(inv, belt, preferred)
  if not (original(belt) and belt.type == "transport-belt") then return end
  local line = belt.get_transport_line(defines.transport_line.left_line)
  if not line.can_insert_at_back() then return end
  local choice
  for i = 1, #inv do
    local stack = inv[i]
    if stack.valid_for_read then
      if stack.name == preferred then choice = stack; break end
      if stack.name == BELT then choice = stack end
    end
  end
  if choice and line.insert_at_back({ name = choice.name, quality = choice.quality.name, count = 1 }, 1) then
    if choice.count == 1 then choice.clear() else choice.count = choice.count - 1 end
  end
end

local function link(a, b)
  if not (original(a) and original(b) and a.type == "electric-pole" and b.type == "electric-pole") then return end
  local copper = defines.wire_connector_id.pole_copper
  local from, to = a.get_wire_connector(copper, true), b.get_wire_connector(copper, true)
  if from and to then from.connect_to(to, true) end
end

function W.prepare(name, parts)
  local work = { cache = parts.cache, survey = parts.survey }
  if original(parts.stock) then
    local inv = parts.stock.get_inventory(defines.inventory.chest)
    if inv then
      load_one(inv, parts.top, UNDER)
      load_one(inv, parts.bottom, UNDER)
      load_one(inv, parts.left, BELT)
      load_one(inv, parts.right, BELT)
    end
    if name == "pd-transfer-point" and valid(parts.feed) and valid(parts.spur) and valid(parts.unload) and valid(parts.cache) then
      work.turn = parts.right
    end
  elseif original(parts.mill) and valid(parts.input) and valid(parts.feed) and valid(parts.unload) and valid(parts.output) then
    local recipe = parts.mill.get_recipe()
    if recipe and recipe.name == "iron-gear-wheel" then work.mill = parts.mill end
  elseif original(parts.generator) then
    local town = name == "pd-ghost-town"
    if town then
      -- North/south trunk and three pairs of branches. No forced long wires.
      local parents = { 1, 2, 3, 1, 1, 3, 3, 4, 4 }
      for i, parent in ipairs(parents) do link(parts["pole" .. parent], parts["pole" .. (i+1)]) end
    end
    for i = 1, town and 8 or 1 do
      local lamp = parts["lamp" .. i]
      if original(lamp) and lamp.type == "lamp" then lamp.always_on = true end
    end
    if valid(parts.grid or parts.pole3) then work.generator = parts.generator end
  end
  if next(work) then return work end
end

local INK = { 1, 0.87, 0.48 }
local function label(force, entity, text, dy)
  rendering.draw_text({ surface = entity.surface, forces = {force}, target = {entity = entity, offset = {0, dy}},
    text = text, color = INK, scale = 1, alignment = "center", time_to_live = 1800 })
end

local function gps(surface, x, y)
  return string.format("[gps=%d,%d,%s]", math.floor(x), math.floor(y), surface.name)
end

-- One bounded sample at first physical discovery. Rank aligned 4x4 squares
-- by a *single* finite solid resource, never add up unlike ores. Only read
-- generated, charted chunks; do not generate, chart or place any resources.
local function survey(player, box, announce)
  local force, surface, at = player.force, box.surface, box.position
  local x0, y0 = math.floor(at.x/4)*4 - 24, math.floor(at.y/4)*4 - 24
  local best
  for cx = math.floor(x0/32), math.floor((x0+47)/32) do
    for cy = math.floor(y0/32), math.floor((y0+47)/32) do
      local chunk = {cx, cy}
      if surface.is_chunk_generated(chunk) and force.is_chunk_charted(surface, chunk) then
        local x1, y1 = math.max(x0, cx*32), math.max(y0, cy*32)
        local x2, y2 = math.min(x0+48, cx*32+32), math.min(y0+48, cy*32+32)
        local cells = {}
        for _, ore in pairs(surface.find_entities_filtered({ area = {{x1,y1},{x2,y2}}, type = "resource" })) do
          local p, proto = ore.position, ore.prototype
          if p.x >= x1 and p.x < x2 and p.y >= y1 and p.y < y2
            and proto.resource_category == "basic-solid" and not proto.infinite_resource then
            local x, y = math.floor(p.x/4)*4, math.floor(p.y/4)*4
            local key = ore.name .. ":" .. x .. ":" .. y
            local c = cells[key] or { x = x, y = y, ore = proto, amount = 0 }
            cells[key], c.amount = c, c.amount + ore.amount
            if not best or c.amount > best.amount then best = c end
          end
        end
      end
    end
  end
  if not best then return end
  local x, y = best.x, best.y
  rendering.draw_rectangle({ surface = surface, forces = {force}, left_top = {x,y}, right_bottom = {x+4,y+4},
    color = INK, width = 4, filled = false, time_to_live = 1800 })
  rendering.draw_line({ surface = surface, forces = {force}, from = at, to = {x+2,y+2}, color = INK,
    width = 3, dash_length = 0.7, gap_length = 0.5, time_to_live = 1800 })
  local result = msg("sample", best.ore.localised_name, best.amount)
  label(force, box, result, -1.6)
  if announce then player.print({ "", result, " ", gps(surface, x+2, y+2) }) end
end

function W.discover(player, ruin, announce)
  local w, force = ruin.work, player.force
  if valid(w.turn) then label(force, w.turn, msg("turn"), -1.6) end
  if valid(w.mill) then label(force, w.mill, msg("mill"), -2.6) end
  if valid(w.generator) then label(force, w.generator, msg("power"), 2.4) end
  if valid(w.survey) then survey(player, w.survey, announce) end
  local box = w.cache
  if not (valid(box) and box.type == "container") then return end
  -- Store only the original object, never its contents. Replacement chests
  -- cannot inherit a registration; claim, force merges and moves need no sync.
  local reg = script.register_on_object_destroyed(box)
  storage.ruin_caches = storage.ruin_caches or {}
  storage.ruin_caches[reg] = { box = box, name = ruin.name }
  label(force, box, msg("cache"), 1.8)
end

-- No background polling. Keep the three closest stocked depots, with a
-- stable tie-break; materialise inventory contents only for displayed rows.
local function nearby(player, limit)
  local here, rows = player.physical_position, {}
  for id, entry in pairs(storage.ruin_caches or {}) do
    local box = entry.box
    if valid(box) and box.force == player.force and box.surface_index == player.physical_surface_index then
      local at = box.position
      local distance = (at.x-here.x)^2 + (at.y-here.y)^2
      local i = #rows+1
      while i > 1 and (rows[i-1].distance > distance or rows[i-1].distance == distance and rows[i-1].id > id) do i = i-1 end
      if i <= limit then
        local inv = box.get_inventory(defines.inventory.chest)
        if inv and not inv.is_empty() then
          table.insert(rows, i, { id = id, distance = distance, inv = inv, name = entry.name, gps = gps(box.surface, at.x, at.y) })
          rows[limit+1] = nil
        end
      end
    end
  end
  return rows
end

function W.nearest(player)
  local row = nearby(player, 1)[1]
  if row then player.print(msg("nearest", { "pd-ruin-name." .. row.name }, row.gps)) end
end

function W.report(player)
  local rows = nearby(player, 3)
  if #rows == 0 then player.print(msg("empty")); return end
  for _, row in ipairs(rows) do
    local contents = row.inv.get_contents()
    table.sort(contents, function(a,b)
      if a.count ~= b.count then return a.count > b.count end
      if a.name ~= b.name then return a.name < b.name end
      return a.quality < b.quality
    end)
    local line = { "", { "pd-ruin-name." .. row.name }, " ", row.gps }
    for i = 1, math.min(3, #contents) do
      local item = contents[i]
      line[#line+1] = { "", "  [item=" .. item.name .. "] ×", item.count, " (", prototypes.quality[item.quality].localised_name, ")" }
    end
    if #contents > 3 then line[#line+1] = msg("more", #contents - 3) end
    player.print(line)
  end
end

return W
