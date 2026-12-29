local cursor = {}
local registry = prototypes.mod_data["flow-control-cursor"].data
-- Family slot 1 is the real pipe. The native rotate action supplies directions.
local shape_at_step = {[0] = 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4}
local first_step = {[0] = 0, 1, 5, 9}

local function states()
  storage.flow_control_cursor = storage.flow_control_cursor or {}
  return storage.flow_control_cursor
end

local function held(player)
  local stack = player.cursor_stack
  if stack and stack.valid_for_read then return stack.name, stack end
  local ghost = player.cursor_ghost
  if ghost then return ghost.name.name, nil, ghost end
end

local function grade(stack, ghost)
  local source = stack or ghost
  if source then return source.quality.name end
end

-- All participating prototypes are simple, non-spoiling items. Never clear a
-- physical stack to make room and never reconstruct one from the last input.
-- Call only on a just-read stack, never across pipette or another write.
local function replace_readable(stack, name, quality)
  if stack.name == name then return true end
  local prototype = prototypes.item[name]
  if not prototype then return false end
  local count = stack.count
  if count > prototype.stack_size then return false end
  local replacement = {name = name, count = count, quality = quality or stack.quality.name, health = stack.health}
  return stack.can_set_stack(replacement) and stack.set_stack(replacement)
end

local function change_held(player, stack, name, quality)
  if stack then return replace_readable(stack, name, quality) end
  player.cursor_ghost = {name = name, quality = quality}
  local actual, current, ghost = held(player)
  return actual == name and grade(current, ghost) == quality
end

local function restore_stack(stack)
  if not (stack and stack.valid and stack.valid_for_read) then return true end
  local info = registry.items[stack.name]
  return not info or info.shape == 0 or replace_readable(stack, info.base)
end

local function restore_inventory(inventory)
  if not (inventory and inventory.valid) then return true end
  for _, item in pairs(inventory.get_contents()) do
    local info = registry.items[item.name]
    if info and info.shape ~= 0 then
      local complete = true
      for i = 1, #inventory do
        if not restore_stack(inventory[i]) then complete = false end
      end
      return complete
    end
  end
  return true
end

local function restore_player(player)
  local main = restore_inventory(player.get_main_inventory())
  local trash = restore_inventory(player.get_inventory(defines.inventory.character_trash))
  return main and trash
end

local function restore_entity(entity)
  if not (entity and entity.valid and entity.object_name == "LuaEntity") then return true end
  local complete = true
  -- Inventory IDs are type-specific. The engine provides this entity's actual
  -- upper bound; unrelated enum values need not be probed on every GUI close.
  for id = 1, entity.get_max_inventory_index() do
    if not restore_inventory(entity.get_inventory(id)) then complete = false end
  end
  return complete
end

local function restore_opened(player)
  if player.opened_gui_type == defines.gui_type.entity then return restore_entity(player.opened) end
  return true
end

local function report(player)
  player.create_local_flying_text{text = {"flow-control-cursor.stack-refused"}, create_at_cursor = true}
end

function cursor.rotate(event, delta)
  if event.in_gui then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  local name, stack, ghost = held(player)
  local info = name and registry.items[name]
  if not info then return end
  local quality = grade(stack, ghost)
  local all = states()
  local state = all[player.index]
  local start = first_step[info.shape]
  if state and state.item == name and state.quality == quality and state.base == info.base
    and shape_at_step[state.step] == info.shape + 1 then start = state.step end
  local step = (start + delta) % 11
  local target = registry.families[info.base][shape_at_step[step]]
  if target ~= name and not change_held(player, stack, target, quality) then
    if state then state.refill_tick = nil end
    report(player)
    return
  end
  -- A new rotation supersedes any deferred refill from a previous shape.
  all[player.index] = {base = info.base, item = target, step = step, quality = quality}
end

function cursor.clear(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  local name, stack, ghost = held(player)
  local info = name and registry.items[name]
  local all = states()
  if info and info.shape ~= 0 and not change_held(player, stack, info.base, grade(stack, ghost)) then
    -- Preserve the identity of the still-held fitting, but never let a cancelled
    -- refill pipette something after the native clear/drop action.
    if all[player.index] then all[player.index].refill_tick = nil end
    if event.input_name then report(player) end
    return
  end
  all[player.index] = nil
end

function cursor.cursor_changed(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  local all = storage.flow_control_cursor
  local state = all and all[player.index]
  local name, stack, ghost = held(player)
  if not state then
    if name and registry.items[name] then restore_opened(player) end
    return
  end
  local quality = grade(stack, ghost)
  -- Consume the deferred request before touching the cursor. A pipette event
  -- must not replay it; another item or even another quality wins over refill.
  local refill = state.refill_tick == event.tick
  state.refill_tick = nil
  if refill and not stack and (not name or (name == state.item and quality == state.quality)) then
    local base = prototypes.item[state.base]
    if base and player.pipette(base, state.quality, false) then
      name, stack, ghost = held(player)
      quality = grade(stack, ghost)
      if stack and name == state.base and quality == state.quality then
        if replace_readable(stack, state.item, quality) then name = state.item else report(player) end
      end
    end
  end
  restore_opened(player)
  if name ~= state.item or quality ~= state.quality then
    all[player.index] = nil
    restore_player(player)
  end
end

function cursor.inventory_changed(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  if event.name == defines.events.on_player_trash_inventory_changed then
    restore_inventory(player.get_inventory(defines.inventory.character_trash))
  else
    restore_inventory(player.get_main_inventory())
  end
end

function cursor.dropped(event)
  if event.entity and event.entity.valid and not restore_stack(event.entity.stack) then
    local player = game.get_player(event.player_index)
    if player then report(player) end
  end
end

function cursor.transferred(event)
  if event.from_player then
    if not restore_entity(event.entity) then
      local player = game.get_player(event.player_index)
      if player then report(player) end
    end
  else
    local player = game.get_player(event.player_index)
    if player then restore_player(player) end
  end
end

function cursor.closed(event)
  local complete = restore_entity(event.entity)
  if not restore_inventory(event.inventory) or not complete then
    local player = game.get_player(event.player_index)
    if player then report(player) end
  end
end

function cursor.built(event)
  local all = storage.flow_control_cursor
  local state = all and all[event.player_index]
  local entity = event.entity
  if not (state and entity and entity.valid and entity.name == state.item and entity.quality.name == state.quality) then return end
  state.refill_tick = event.tick
end

function cursor.removed(event)
  local all = storage.flow_control_cursor
  if all then all[event.player_index] = nil end
end

function cursor.configure()
  for _, player in pairs(game.players) do
    restore_opened(player)
    cursor.clear{player_index = player.index}
    restore_player(player)
  end
end

return cursor
