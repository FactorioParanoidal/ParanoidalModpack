local V = require("runtime.vectors")
local R = require("runtime.research")
local A = {}

local function permitted(player, entity)
  if player.force ~= entity.force or player.controller_type == defines.controllers.spectator then return false end
  local group = player.permission_group or game.permissions.get_group(0)
  local input = defines.input_action
  return group and (not input.rotate_entity or group.allows_action(input.rotate_entity))
    and (not input.gui_checked_state_changed or group.allows_action(input.gui_checked_state_changed))
end
function A.access(player, entity)
  local shape = player and player.valid and V.editable(entity)
  if not shape or not permitted(player, entity) then return end
  if entity.type ~= "entity-ghost" and not entity.operable then return end
  if player.can_reach_entity(entity) then return shape end
end

local function next_range(p, t)
  local r = V.radius(p)
  if r == 1 and t.long then return 2 end
  if r < 3 and t.long2 then return 3 end
  return 1
end
local function toggle_offset(d, o)
  -- Centre, transverse-only, or mixed near/far corners reset to the far side.
  local x, y = d.x * o.x, d.y * o.y
  if (o.x == 0 and o.y == 0) or (d.x ~= 0 and x == 0) or (d.y ~= 0 and y == 0) or x * y < 0 then
    return V.range(d, V.step)
  end
  return {x = d.x ~= 0 and -o.x or o.x, y = d.y ~= 0 and -o.y or o.y}
end
function A.shortcut(player, entity, action)
  local shape = A.access(player, entity)
  if not shape then return end
  local t = R.read(entity.force)
  if action == "pickup-rotate" then
    V.set(entity, shape, V.rotate(V.pickup(entity, shape), t))
  elseif action == "drop-rotate" then
    local d, o = V.drop(entity, shape)
    local next_tile = V.rotate(d, t)
    V.set(entity, shape, nil, V.combine(next_tile, V.redirect(d, o, next_tile)))
  elseif action == "near" then
    if not t.near then return end
    local d, o = V.drop(entity, shape)
    V.set(entity, shape, nil, V.combine(d, toggle_offset(d, o)))
  elseif t.long or t.long2 then
    if action == "drop-range" then
      local d, o = V.drop(entity, shape)
      V.set(entity, shape, nil, V.combine(V.range(d, next_range(d, t)), o))
    else
      local p = V.pickup(entity, shape)
      local range = next_range(p, t)
      local drop
      if action == "long" then
        local d, o = V.drop(entity, shape)
        drop = V.combine(V.range(d, range), o)
      end
      V.set(entity, shape, V.range(p, range), drop)
    end
  else return end
  return true
end

-- A saved, already long arm can still be rotated on its own ring. A stale
-- checkbox must not make a new reach or direction available after a reversal.
function A.cell(player, entity, shape, kind, i)
  local t = R.read(entity.force)
  if kind == "offset" then
    if not t.near or not V.offsets[i] then return false end
    V.set(entity, shape, nil, V.combine(V.drop(entity, shape), V.offsets[i]))
    return true
  end
  local target = V.tiles[i]
  if not target or i == 13 or not R.direction(target.x, target.y, t) then return false end
  local d, o = V.drop(entity, shape)
  if not R.allowed(target.x, target.y, t) then
    local radius = V.radius(target)
    if radius ~= V.radius(d) and radius ~= V.radius(V.pickup(entity, shape)) then return false end
  end
  if kind == "pickup" then V.set(entity, shape, target)
  else V.set(entity, shape, nil, V.combine(target, V.redirect(d, o, target))) end
  return true
end

function A.place(player, entity, preset)
  if not (preset and (preset.enabled or preset.enabled2) and player) then return end
  local shape = V.editable(entity)
  if not shape or not permitted(player, entity) then return end
  if entity.type == "inserter" and not entity.operable then return end
  local t = R.read(entity.force)
  local p, d, o
  if preset.enabled2 then
    if player.is_cursor_blueprint() then return end
    local direction = entity.direction
    p = V.orient(V.tiles[preset.pickup] or V.tiles[18], direction)
    d = V.orient(V.tiles[preset.drop] or V.tiles[8], direction)
    if t.near then o = V.orient(V.offsets[preset.offset] or V.offsets[2], direction)
    else
      local old, offset = V.drop(entity, shape)
      o = V.redirect(old, offset, d)
    end
  elseif t.long or t.near then
    p = V.pickup(entity, shape)
    d, o = V.drop(entity, shape)
    if t.long then
      local long_out = preset.long_in
      if t.more then long_out = preset.long_out end
      p, d = V.range(p, preset.long_in and 2 or 1), V.range(d, long_out and 2 or 1)
    end
    if t.near then o = V.range(d, preset.near and -V.step or V.step) end
  else return end
  -- A player can keep a template when switching forces. Limit the copy before
  -- notifying other mods, without destroying the player's original preference.
  if not shape.skip then
    local dir = entity.direction
    p, d, o = R.limit(p, d, o, t, dir == defines.direction.north or dir == defines.direction.south)
  end
  V.set(entity, shape, p, V.combine(d, o))
end
return A
