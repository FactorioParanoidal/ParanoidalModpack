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
  local size = #src
  local limit = math.min(size, #dst)
  local check_overflow = flags and flags.check_overflow
  local empty = src.is_empty()
  if (check_overflow or strict) and (not empty or from_filtered) then
    -- Validate before touching any shared slot. A snapshot refusal is handled
    -- by its caller; a standalone strict transfer reports its own error.
    for i = limit + 1, size do
      if (not empty and src[i].valid_for_read) or (from_filtered and src.get_filter(i)) then
        if check_overflow then return 0, false end
        error("Replacement inventory is too small")
      end
    end
  end
  local to_filtered = filters and dst.supports_filters() and dst.is_filtered()
  local count, complete = 0, true
  local function failed(message, i)
    if strict then error(message..i) end
    complete = false
  end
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

local function armor_slots(body)
  local armor = body.get_inventory(defines.inventory.character_armor)
  local item = armor and #armor > 0 and armor[1]
  if not (item and item.valid_for_read) then return 0 end
  return item.prototype.get_inventory_size_bonus(item.quality) or 0
end

-- The first N slots mirror the live inventory. Everything after N belongs
-- to the dummy, not to the next armor, gun or RPG event taking a snapshot.
-- Move the boundary once per actual size change, before copying armor.
function inventories.align_main(body, dummy, data, requested_delta)
  local main, inv = body.get_main_inventory(), dummy.get_main_inventory()
  if not (main and inv) then return false end
  local size = #main
  local bonus, previous_bonus = body.character_inventory_slots_bonus, dummy.character_inventory_slots_bonus
  local force_delta = body.force.character_inventory_slots_bonus - dummy.force.character_inventory_slots_bonus
  local previous = data.mirrored_main_size
  if not previous then
    -- Older saves knew the bonuses but did not record the shared boundary.
    local change = requested_delta or (bonus - previous_bonus + force_delta + armor_slots(body) - armor_slots(dummy))
    previous = math.max(0, size - change)
  end
  local delta = size - previous
  local last, filtered
  if delta ~= 0 then
    last, filtered = #inv, inv.supports_filters() and inv.is_filtered()
    while last > previous and not inv[last].valid_for_read and not (filtered and inv.get_filter(last)) do
      last = last - 1
    end
    -- Do not let a temporary combination of the new personal bonus and the
    -- old armor evict the tail. Release the extra slots only after both fit.
    if last > previous then
      local final_size = #inv + bonus - previous_bonus + force_delta + armor_slots(body) - armor_slots(dummy)
      if last + delta > final_size then return false end
    end
  end
  local hold = math.max(bonus, previous_bonus + math.max(delta, 0) + math.max(-force_delta, 0))
  if hold ~= previous_bonus then dummy.character_inventory_slots_bonus = hold end
  if delta > 0 then
    if last > previous and last + delta > #inv then
      dummy.character_inventory_slots_bonus = previous_bonus
      return false
    end
    for i = last, previous + 1, -1 do swap_slots(inv, i, i + delta, filtered) end
  elseif delta < 0 then
    -- Only discard obsolete copies, never the items stored past the boundary.
    for i = size + 1, math.min(previous, #inv) do
      if inv[i].valid_for_read then inv[i].clear() end
      if filtered and inv.get_filter(i) then assert(inv.set_filter(i, nil), "Cannot clear old mirror filter") end
    end
    for i = previous + 1, last do swap_slots(inv, i, i + delta, filtered) end
  end
  data.mirrored_main_size = size
  return true
end

local function resize(player, delta)
  player = minime.ascertain_player(player)
  if not player then return false end
  local record = mod.player_data and mod.player_data[player.index]
  local char, dummy = player.character, record and record.dummy
  if not (char and char.valid and dummy and dummy.valid) or record.suspended then return false end
  return minime_character.copy_character(char, dummy, {resize_delta = delta})
end

function inventories.main_inventory_resized(value)
  local player = minime.ascertain_player(value)
  if not (player and player.character and player.character.valid) then return end
  local record = mod.player_data and mod.player_data[player.index]
  local dummy = record and record.dummy
  if not (dummy and dummy.valid) then return end
  local body = player.character
  local main = body.get_main_inventory()
  if main and (record.mirrored_main_size ~= #main or body.character_inventory_slots_bonus ~= dummy.character_inventory_slots_bonus) then
    return resize(player)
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
          while source.valid_for_read do
            if free > #target then return false end
            if not target[free].valid_for_read then target[free].transfer_stack(source) end
            free = free + 1
          end
        end
      end
    end
  end
  target.sort_and_merge()
  return true
end

return inventories
