local inventories = {}

-- Only plain stacks can be identified completely without inspecting their
-- contents. Holders, armor and numbered items need a native full-stack copy.
local function identical(source, target)
  if not target.valid_for_read or source.name ~= target.name or source.count ~= target.count then return false end
  if source.item_number or target.item_number or source.is_item_with_entity_data or
      source.is_item_with_inventory or source.is_item_with_tags or source.is_item_with_label or source.is_armor then
    return false
  end
  return source.quality.name == target.quality.name and source.health == target.health and
    source.spoil_tick == target.spoil_tick and (not source.is_tool or source.durability == target.durability) and
    (not source.is_ammo or source.ammo == target.ammo)
end

-- Copy (not move) the shared range. Extra slots in a larger dummy hold the
-- player's overflow from other character classes, even when the source is empty.
function inventories.transfer_inventory(src, dst, flags)
  if not (src and src.valid and dst and dst.valid) then error("Недопустимый инвентарь персонажа!") end
  if src == dst then return 0, true end
  local clear = not (flags and flags.dont_clear_target)
  local strict = flags and flags.require_all
  local filters = not (flags and flags.ignore_slot_filters)
  local from_filtered = filters and src.supports_filters() and src.is_filtered()
  local to_filtered = filters and dst.supports_filters() and dst.is_filtered()
  local limit = math.min(#src, #dst)
  local count, complete = 0, true
  if strict then
    for i = limit + 1, #src do
      assert(not src[i].valid_for_read and not (from_filtered and src.get_filter(i)), "Replacement inventory is too small")
    end
  end
  local function failed(message, i)
    if strict then error(message..i) end
    complete = false
  end
  local empty = src.is_empty()
  if empty and (not clear or dst.is_empty()) and not from_filtered and not to_filtered then return 0, true end
  for i = 1, limit do
    local source, target = src[i], dst[i]
    local filter = from_filtered and src.get_filter(i) or nil
    local old = to_filtered and dst.get_filter(i) or nil
    local change_filter = filter ~= old and not (filter and old and table.compare(filter, old))
    if change_filter and old and not dst.set_filter(i, nil) then failed("Cannot clear slot filter ", i) end
    if not empty and source.valid_for_read then
      if not identical(source, target) then
        if target.can_set_stack(source) and target.set_stack(source) then
          count = count + 1
        else
          if old and change_filter then dst.set_filter(i, old) end
          failed("Cannot copy stack in slot ", i)
        end
      end
    elseif clear and target.valid_for_read then
      target.clear()
      count = count + 1
    end
    if change_filter and filter and not (dst.supports_filters() and dst.set_filter(i, filter)) then
      failed("Cannot retain slot filter ", i)
    end
  end
  return count, complete
end

-- Move the overflow as a block, including slot filters. Work from the far
-- end when growing so an overlapping range never overwrites an unread slot.
local function swap_slots(inv, a, b, filtered)
  local left, right = inv[a], inv[b]
  local first = filtered and inv.get_filter(a) or nil
  local second = filtered and inv.get_filter(b) or nil
  if first then assert(inv.set_filter(a, nil), "Cannot clear source filter") end
  if second then assert(inv.set_filter(b, nil), "Cannot clear destination filter") end
  if (left.valid_for_read or right.valid_for_read) and not left.swap_stack(right) then
    if first then inv.set_filter(a, first) end
    if second then inv.set_filter(b, second) end
    error("Cannot shift a character inventory slot")
  end
  if first then assert(inv.set_filter(b, first), "Cannot move source filter") end
  if second then assert(inv.set_filter(a, second), "Cannot move destination filter") end
end

local function resize(player, delta)
  player = minime.ascertain_player(player)
  if not player then return false end
  local record = mod.player_data and mod.player_data[player.index]
  local char, dummy = player.character, record and record.dummy
  if not (char and char.valid and dummy and dummy.valid) then return false end
  local main = char.get_main_inventory()
  if not main then return false end
  local bonus = char.character_inventory_slots_bonus
  if delta > 0 then dummy.character_inventory_slots_bonus = bonus end
  local inv = dummy.get_main_inventory()
  if not inv then return false end
  local filtered = inv.supports_filters() and inv.is_filtered()
  if delta > 0 then
    local first = math.max(1, #main - delta + 1)
    for i = #inv - delta, first, -1 do swap_slots(inv, i, i + delta, filtered) end
  elseif delta < 0 then
    for i = #main + 1, #inv + delta do swap_slots(inv, i - delta, i, filtered) end
    -- These are the displaced old mirror slots, never the preserved tail.
    for i = math.max(#main + 1, #inv + delta + 1), #inv do
      if inv[i].valid_for_read then inv[i].clear() end
      if filtered and inv.get_filter(i) then inv.set_filter(i, nil) end
    end
    dummy.character_inventory_slots_bonus = bonus
  end
  minime_character.copy_character(char, dummy)
  return true
end

local function positive_count(value)
  if type(value) ~= "number" or value <= 0 or value % 1 ~= 0 then minime.arg_err(value, "положительное целое число") end
  return value
end

function inventories.shift_slots_up(player, count) return resize(player, positive_count(count)) end
function inventories.shift_slots_down(player, count) return resize(player, -positive_count(count)) end

function inventories.main_inventory_resized(value)
  local player = minime.ascertain_player(value)
  if not (player and player.character and player.character.valid) then return end
  local record = mod.player_data and mod.player_data[player.index]
  local dummy = record and record.dummy
  if not (dummy and dummy.valid) then return end
  local old = record.char_properties and record.char_properties.character_inventory_slots_bonus or 0
  local current = player.character.character_inventory_slots_bonus
  if old ~= current then
    if dummy.character_inventory_slots_bonus < old then dummy.character_inventory_slots_bonus = old end
    return resize(player, current - old)
  end
end

-- Callers must retain the character if the corpse cannot accept the entire
-- inventory. A partial transfer leaves the remainder with its original owner.
function inventories.move_char_to_corpse(value, corpse)
  local player = minime.ascertain_player(value)
  local char = player and player.character or value
  if not (type(char) == "userdata" and char.valid and char.object_name == "LuaEntity" and char.type == "character"
    and corpse and corpse.valid and corpse.type == "character-corpse") then return false end
  local target = corpse.get_inventory(defines.inventory.character_corpse)
  if not (target and target.valid) then return false end
  local free = 1
  for _, name in ipairs(minime.inventory_list_move_to_corpse) do
    local inventory = char.get_inventory(defines.inventory["character_"..name])
    if inventory and inventory.valid then
      for i = 1, #inventory do
        local source = inventory[i]
        if source.valid_for_read then
          while free <= #target and target[free].valid_for_read do free = free + 1 end
          if free > #target or not target[free].transfer_stack(source) then return false end
          free = free + 1
        end
      end
    end
  end
  target.sort_and_merge()
  return true
end

return inventories
