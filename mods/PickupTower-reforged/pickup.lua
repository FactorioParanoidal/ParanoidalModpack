-- One pass of a powered radar. Only persistent sweep coordinates and unvisited
-- ground handles belong to the tower. A wire, an inventory and a bar are live.
local MAX_ITEMS = 1000
local CHEST = defines.inventory.chest
local RED, GREEN = defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green

local function wired(chest, id)
  local connector = chest.get_wire_connector(id, false)
  return connector and connector.real_connection_count > 0
end

-- The pack's circuit contract is a net request per item, across ALL qualities.
-- An empty wired network requests nothing. It is not an unrestricted pickup.
local function allowance(chest)
  local signals = chest.get_signals(RED, GREEN)
  if not signals or not signals[1] then
    if wired(chest, RED) or wired(chest, GREEN) then return {}, 0 end
    return nil
  end
  local allow = {}
  for i = 1, #signals do
    local s = signals[i]
    local id = s.signal
    if (not id.type or id.type == 'item') and id.name then
      allow[id.name] = (allow[id.name] or 0) - s.count
    end
  end
  local positive = 0
  for _, n in pairs(allow) do if n > 0 then positive = positive + 1 end end
  return allow, positive
end

-- The area query has no offset. If the returned prefix cannot be cleared,
-- descend into four smaller boxes. Only a saturated <=4x4 box may need an
-- unlimited result (many coincident entities); consume it in bounded slices.
local function subdivide(todo, b)
  local l,t,h,k = b[1],b[2],b[3],b[4]
  if h-l <= 4 and k-t <= 4 then b[5] = true; todo[#todo+1] = b; return end
  local mx,my = (l+h)/2,(t+k)/2
  todo[#todo+1] = {mx,my,h,k}; todo[#todo+1] = {l,my,mx,k}
  todo[#todo+1] = {mx,t,h,my}; todo[#todo+1] = {l,t,mx,my}
end

local function in_range(ent, surface, x, y, r)
  if not ent.valid or ent.surface ~= surface then return false end
  local box = ent.bounding_box
  return box.right_bottom.x >= x-r and box.left_top.x <= x+r
     and box.right_bottom.y >= y-r and box.left_top.y <= y+r
end

local function page(rec, surface, x, y, r)
  local sweep = rec.pickup_sweep
  if sweep and (sweep.x ~= x or sweep.y ~= y or sweep.surface ~= surface.index) then
    rec.pickup_sweep, sweep = nil, nil
  end
  if sweep and sweep.page then return sweep.page, sweep.first, nil, sweep end
  local box = sweep and table.remove(sweep.todo) or {x-r,y-r,x+r,y+r}
  local items = surface.find_entities_filtered{
    area={{box[1],box[2]},{box[3],box[4]}}, type='item-entity',
    limit=not box[5] and MAX_ITEMS or nil,
  }
  return items, 1, box, sweep
end

-- Advance only past the entities actually inspected. Keeping a dense prefix
-- of false values preserves #page and releases consumed LuaEntity references.
local function advance(rec, surface, sweep, box, items, first, cursor, retired)
  if box and not box[5] and #items == MAX_ITEMS and retired < MAX_ITEMS then
    sweep = sweep or {x=rec.x, y=rec.y, surface=surface.index, todo={}}
    subdivide(sweep.todo, box)
  end
  if not sweep then return end
  if cursor <= #items then
    for i = first, cursor - 1 do items[i] = false end
    sweep.page, sweep.first = items, cursor
  else
    sweep.page, sweep.first = nil, nil
    if #sweep.todo == 0 then sweep = nil end
  end
  rec.pickup_sweep = sweep
end

-- Native movement owns metadata (including partially used magazines and tools).
-- For a circuit cap the source retains at least one item, so it remains valid
-- while we measure the actual debit even if a slot accepted only part of it.
local function take_limited(inv, bar, stack, name, quality, count, limit)
  local keep = count - limit
  for i = 1, bar - 1 do
    local slot = inv[i]
    if slot.valid_for_read and slot.name == name and slot.quality.name == quality then
      slot.transfer_stack(stack, stack.count - keep)
      if stack.count <= keep then return count - stack.count end
    end
  end
  while stack.count > keep do
    local slot, i = inv.find_empty_stack(stack)
    if not slot or i >= bar then break end
    local before = stack.count
    slot.transfer_stack(stack, before - keep)
    if stack.count == before then break end
  end
  return count - stack.count
end

local function take(inv, bar, stack, name, quality, count, want, carries_data)
  if carries_data[name] then
    -- Keep packed entities, grids, books and tags together in their own slot.
    if want < count then return 0 end
    local slot, i = inv.find_empty_stack(stack)
    if not slot or i >= bar then return 0 end
    if slot.transfer_stack(stack) then return count end
    return count - (stack.valid and stack.valid_for_read and stack.count or 0)
  end
  if want == count then return inv.transfer_from_stack(stack) end
  return take_limited(inv, bar, stack, name, quality, count, want)
end

return function(rec, carries_data, text_kinds, announce)
  local chest = rec.chest
  local inv = chest.get_inventory(CHEST)
  if not inv or inv.is_full() then return end
  local allow, pending = allowance(chest)
  if pending == 0 then rec.pickup_sweep = nil; return end
  local x, y, r, surface = rec.x, rec.y, rec.radius, chest.surface
  local items, first, box, sweep = page(rec, surface, x, y, r)
  local cursor, last = first, math.min(first + MAX_ITEMS - 1, #items)
  local bar = inv.supports_bar() and inv.get_bar() or #inv + 1
  local index, got = {}, {}
  local kinds, more, retired = 0, false, 0
  while cursor <= last do
    local ent = items[cursor]
    cursor = cursor + 1
    if not box and (not ent or not in_range(ent, surface, x, y, r)) then goto skip end
    local stack = ent.stack
    if not stack.valid_for_read then goto skip end
    local name = stack.name
    local left = allow and allow[name]
    if allow and (not left or left <= 0) then goto skip end
    local count, quality = stack.count, stack.quality.name
    local want = left and math.min(count, left) or count
    local moved = take(inv, bar, stack, name, quality, count, want, carries_data)
    if moved > 0 then
      if moved >= count then
        retired = retired + 1
        if ent.valid and not ent.stack.valid_for_read then ent.destroy() end
      end
      if allow then
        allow[name] = left - moved
        if moved == left then pending = pending - 1 end
      end
      local key = name .. '|' .. quality
      local entry = index[key]
      if entry then
        entry.count = entry.count + moved
      elseif kinds < text_kinds then
        kinds = kinds + 1
        entry = {name=name, quality=quality, count=moved}
        got[kinds], index[key] = entry, entry
      else
        more = true
      end
      if pending == 0 then break end
    end
    -- A rejected instance does not rule out a compatible stack of the same kind.
    if moved < want and inv.is_full() then break end
    ::skip::
  end
  if pending == 0 then rec.pickup_sweep = nil
  else advance(rec, surface, sweep, box, items, first, cursor, retired) end
  if kinds > 0 then announce(rec, {x=x, y=y}, got, kinds, more) end
end
