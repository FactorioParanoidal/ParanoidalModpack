-- Only a paid radar scan may move items. Inspecting the chest is read-only
-- apart from its status; no cached display value ever controls a pickup.
local allowance = require("requests")
local CHEST = defines.inventory.chest
local MAX_ITEMS, MAX_BOXES = 1000, 16
local M = {}

local diode, status = defines.entity_status_diode, defines.entity_status
local states = {}
for key, color in pairs{
  auto = diode.green, filtered = diode.green, exact = diode.green,
  waiting = diode.yellow, stocked = diode.yellow, full = diode.yellow,
  power = diode.red, paused = diode.yellow, repair = diode.red,
} do
  states[key] = {diode = color, label = {"pickup-tower.status-" .. key}}
end

local function report(rec, state)
  local current = rec.chest.custom_status
  if current then
    local label = current.label
    local key = type(label) == "table" and label[1]
    if key == states[state].label[1] then return end
    if type(key) ~= "string" or not key:find("^pickup%-tower%.status%-") then return end
  end
  rec.chest.custom_status = states[state]
end

local function prepare(chest)
  local inv = chest.get_inventory(CHEST)
  if not inv or inv.is_full() then return "full" end
  local allow, pending, exact = allowance(chest, inv)
  if pending == 0 then return allow and "stocked" or "waiting" end
  return exact and "exact" or allow and "filtered" or "auto", inv, allow, pending
end

function M.inspect(rec)
  local radar = rec.radar
  if not (radar and radar.valid) then report(rec, "repair"); return end
  local code = radar.status
  if code == status.no_power or code == status.not_plugged_in_electric_network then
    report(rec, "power")
  elseif not radar.active then
    report(rec, "paused")
  else
    report(rec, prepare(rec.chest))
  end
end

-- Dense ground. Keep a depth-first stack of boxes, not one search per tick.
local function split(todo, l, t, h, k)
  local mx, my = (l+h)/2, (t+k)/2
  todo[#todo+1] = {mx,my,h,k}; todo[#todo+1] = {l,my,mx,k}
  todo[#todo+1] = {mx,t,h,my}; todo[#todo+1] = {l,t,mx,my}
end

local function in_range(ent, surface, left, top, right, bottom)
  if not ent.valid or ent.surface ~= surface then return false end
  local box = ent.bounding_box
  return box.right_bottom.x >= left and box.left_top.x <= right
     and box.right_bottom.y >= top and box.left_top.y <= bottom
end

local function next_page(pass, sweep)
  if sweep.page then return sweep.page, sweep.first, true end
  local todo = sweep.todo
  while #todo > 0 and pass.boxes > 0 do
    pass.boxes = pass.boxes - 1
    local b = table.remove(todo)
    local filter = {area={{b[1],b[2]},{b[3],b[4]}}, type="item-entity", limit=MAX_ITEMS+1}
    -- Count natively instead of creating the same 1000 LuaEntity handles at
    -- each level. Only a saturated <=1 tile box needs an uncapped snapshot:
    -- coincident entities cannot be separated and the API has no offset.
    local count = pass.surface.count_entities_filtered(filter)
    if count > MAX_ITEMS and b[3]-b[1] > 1 then
      split(todo, b[1],b[2],b[3],b[4])
    elseif count > 0 then
      if count > MAX_ITEMS then filter.limit = nil end
      return pass.surface.find_entities_filtered(filter), 1, false
    end
  end
end

-- Native movement owns metadata (including partially used magazines and tools).
-- For a circuit cap the source retains at least one item, so it remains valid
-- while we measure the actual debit even if a slot accepted only part of it.
local function take_limited(inv, bar, stack, name, quality, count, limit)
  if not inv.can_insert(stack) then return 0 end
  local keep, remaining = count - limit, count
  local _, first = inv.find_item_stack(stack)
  for i = first or bar, bar - 1 do
    local slot = inv[i]
    if slot.valid_for_read and slot.name == name and slot.quality.name == quality then
      slot.transfer_stack(stack, remaining - keep)
      remaining = stack.count
      if remaining <= keep then return count - remaining end
    end
  end
  while remaining > keep do
    local slot, i = inv.find_empty_stack(stack)
    if not slot or i >= bar then break end
    local before = remaining
    slot.transfer_stack(stack, before - keep)
    remaining = stack.count
    if remaining == before then break end
  end
  return count - remaining
end

local function take(pass, stack, name, quality, count, want)
  local inv = pass.inv
  local data = pass.carries_data[name]
  if not data and want == count then return inv.transfer_from_stack(stack) end
  if not pass.bar then pass.bar = inv.supports_bar() and inv.get_bar() or #inv + 1 end
  if not data then return take_limited(inv, pass.bar, stack, name, quality, count, want) end
  -- Keep packed entities, grids, books and tags together in their own slot.
  if want < count then return 0 end
  local slot, i = inv.find_empty_stack(stack)
  if not slot or i >= pass.bar then return 0 end
  if slot.transfer_stack(stack) then return count end
  return count - (stack.valid and stack.valid_for_read and stack.count or 0)
end

-- The notification has at most six entries. Do not construct string keys or
-- allocate a summary for empty squares or unmatched stacks.
local function record(pass, name, quality, count)
  local got = pass.got
  if not got then got = {}; pass.got = got end
  for i = 1, #got do
    local entry = got[i]
    if entry.name == name and entry.quality == quality then
      entry.count = entry.count + count
      return
    end
  end
  if #got < pass.text_kinds then got[#got+1] = {name=name, quality=quality, count=count}
  else pass.more = true end
end

local function consume(pass, items, first, cached)
  local allow, exact = pass.allow, pass.exact
  local cursor, last = first, math.min(first + pass.remaining - 1, #items)
  -- Fresh results are already bounded. Only a resumed page needs a live
  -- overlap check, using the same square for every remaining handle.
  local left, top, right, bottom
  if cached then
    local x, y, r = pass.x, pass.y, pass.r
    left, top, right, bottom = x-r, y-r, x+r, y+r
  end
  local retired = 0
  while cursor <= last do
    local ent = items[cursor]
    cursor = cursor + 1
    if cached and not in_range(ent, pass.surface, left, top, right, bottom) then goto skip end
    local stack = ent.stack
    if not stack.valid_for_read then goto skip end
    local name = stack.name
    local budget, key = allow, name
    if exact then
      budget = allow[name]
      if not budget then goto skip end
      key = stack.quality.name
    end
    local left = budget and budget[key]
    if budget and (not left or left <= 0) then goto skip end
    local count, quality = stack.count, exact and key or stack.quality.name
    local want = left and math.min(count, left) or count
    local moved = take(pass, stack, name, quality, count, want)
    if moved > 0 then
      if moved >= count then
        retired = retired + 1
        if ent.valid and not ent.stack.valid_for_read then ent.destroy() end
      end
      record(pass, name, quality, moved)
      pass.changed = true
      if budget then
        budget[key] = left - moved
        if moved == left then pass.pending = pass.pending - 1 end
        if pass.pending == 0 then break end
      end
    end
    -- An incompatible instance says nothing about the next one. Recheck
    -- fullness only after an actual change, not once per rejected stack.
    if moved < want and pass.changed then
      pass.changed = false
      pass.full = pass.inv.is_full()
      if pass.full then break end
    end
    ::skip::
  end
  pass.remaining = pass.remaining - (cursor - first)
  return cursor, retired
end

local function scan(pass, sweep, items)
  repeat
    local first, cached = 1, false
    if sweep then
      items, first, cached = next_page(pass, sweep)
      if not items then break end
    end
    local cursor, retired = consume(pass, items, first, cached)
    if pass.pending == 0 then return nil end
    if not sweep then
      if #items < MAX_ITEMS or retired == MAX_ITEMS then return nil end
      local x, y, r = pass.x, pass.y, pass.r
      sweep = {x=x, y=y, radius=r, surface=pass.surface.index, wired=pass.allow ~= nil, todo={}}
      split(sweep.todo, x-r,y-r,x+r,y+r)
    end
    if cursor <= #items then
      -- Release consumed handles but keep the dense sequence length stable.
      for i = first, cursor - 1 do items[i] = false end
      sweep.page, sweep.first = items, cursor
      return sweep
    end
    sweep.page, sweep.first = nil, nil
  until pass.remaining == 0 or pass.full or #sweep.todo == 0
  if #sweep.todo > 0 then return sweep end
end

function M.collect(rec, carries_data, text_kinds, announce)
  local state, inv, allow, pending = prepare(rec.chest)
  if not inv then report(rec, state); return end
  local surface, sweep = rec.chest.surface, rec.pickup_sweep
  -- A real disconnect must search the whole square immediately. Changing
  -- requests or pausing a wire must not starve the tail of a dense sweep.
  if sweep and (sweep.wired ~= (allow ~= nil) or sweep.x ~= rec.x or sweep.y ~= rec.y
      or sweep.radius ~= rec.radius or sweep.surface ~= surface.index) then sweep = nil end
  local x, y, r = rec.x, rec.y, rec.radius
  local items
  if not sweep then
    rec.pickup_sweep = nil
    items = surface.find_entities_filtered{
      area={{x-r,y-r},{x+r,y+r}}, type="item-entity", limit=MAX_ITEMS,
    }
    if not items[1] then report(rec, state); return end
  end
  local pass = {
    inv=inv, allow=allow, pending=pending, exact=state == "exact", carries_data=carries_data,
    surface=surface, x=x, y=y, r=r, text_kinds=text_kinds,
    remaining=MAX_ITEMS, boxes=MAX_BOXES,
  }
  rec.pickup_sweep = scan(pass, sweep, items)
  if pass.full or (pass.changed and inv.is_full()) then state = "full"
  elseif pass.pending == 0 then state = "stocked" end
  report(rec, state)
  if pass.got then announce(rec, {x=rec.x, y=rec.y}, pass.got, #pass.got, pass.more) end
end

return M
