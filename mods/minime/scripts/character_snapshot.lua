-- The dummy owns the inventory overflow, not the live player's controller.
-- Keep player-only properties in the existing save record, independent of
-- whether the physical dummy needs to be replaced.
local snapshot = {}
local compare = require("util").table.compare
local writing = {}
local inventory = defines.inventory
local function valid(object) return object and object.valid end

local function permitted(force, spec)
  return not spec.need_techs or minime_forces.is_tech_researched(force, spec.need_techs)
end

local function opened(body)
  local target = body.opened
  if target then return target end
  if body.player and body.player.opened_self then return body.player end
  local kind = body.opened_gui_type
  if kind and kind ~= defines.gui_type.none then return kind end
end

function snapshot.initialize(player, data)
  if data.char_properties and next(data.char_properties) then return end
  local target, body = {}, player.character
  for key, spec in pairs(minime.copyable_character_properties) do
    if permitted(player.force, spec) then
      if body then target[key] = body[key]
      elseif spec.init_from_player then target[key] = player[key]
      elseif type(spec.default) == "table" then target[key] = table.deepcopy(spec.default)
      else target[key] = spec.default end
    end
  end
  target.last_user = player
  data.char_properties = target
end

local function save_properties(body, dummy, data, keep_opened)
  local target = data.char_properties or {}
  data.char_properties = target
  data.character_quality = body.quality.name
  local force = body.force
  for key, spec in pairs(minime.copyable_character_properties) do
    if key == "opened" then
      if not keep_opened then target.opened = opened(body) end
    elseif permitted(force, spec) then
      -- LuaObject getters return values, not mutable backing tables.
      target[key] = body[key]
    end
  end
  target.active = nil
  if dummy.force ~= force then dummy.force = force end
  -- align_main keeps the larger capacity until the armor is in place.
  dummy.character_trash_slot_count_bonus = math.max(body.character_trash_slot_count_bonus,
    minime.character_trash_slot_count_bonus or 0)
end

function snapshot.restore_properties(data, body, keep_opened)
  local source = data.char_properties
  if not source then return end
  if source.disabled_by_script == nil then source.disabled_by_script = source.active == false end
  source.active = nil
  local force = body.force
  for key, spec in pairs(minime.copyable_character_properties) do
    local value = source[key]
    if value ~= nil and permitted(force, spec) then
      if key == "opened" then
        if not keep_opened and not body.opened and
            ((type(value) == "number" and value ~= defines.gui_type.none) or
              (type(value) ~= "number" and value.valid)) then body.opened = value end
      elseif key == "selected" then
        if value.valid and not valid(body.selected) and value.surface == body.surface then body.selected = value end
      elseif key == "selected_gun_index" then
        local guns = body.get_inventory(inventory.character_guns)
        if guns and value >= 1 and value <= #guns then body.selected_gun_index = value end
      elseif key == "color" then
        if not minime.compare_colors(value, body.color) then body.color = value end
      elseif key == "force" then
        -- A force merge or the end of sandbox mode supersedes stored ownership.
        if body.player and body.force ~= body.player.force then body.force = body.player.force end
      elseif key == "health" then
        if value > 0 then body.health = value end
      elseif key == "last_user" then
        if type(value) ~= "number" and value.valid then body.last_user = value end
      elseif key ~= "driving" or body.driving ~= value then
        body[key] = value
      end
    end
  end
end

local function migrate_properties(source, dummy, mode)
  if mode == "replace" then
    dummy.force, dummy.color = source.force, source.color
    for key, spec in pairs(minime.copyable_character_properties) do
      if not spec.init_from_player and key ~= "selected" and key ~= "health" and key ~= "selected_gun_index" then
        local value = source[key]
        if value ~= nil then dummy[key] = value end
      end
    end
    if source.health and source.health > 0 then dummy.health = source.health end
  else
    dummy.character_inventory_slots_bonus = source.character_inventory_slots_bonus
    dummy.character_trash_slot_count_bonus = math.max(source.character_trash_slot_count_bonus,
      minime.character_trash_slot_count_bonus or 0)
  end
end

local function manual_sections(point)
  local result = {}
  for i = 1, point.sections_count do
    local section = point.get_section(i)
    if valid(section) and section.is_manual then result[#result + 1] = section end
  end
  return result
end

local function copy_section(source, target)
  if not (valid(target) and target.is_manual) then return false end
  local group = source.group
  if target.group ~= group then target.group = group end
  -- A named group is shared by the force. Writing its filters here would
  -- edit the source as well, including other players' requests.
  if group == "" then
    local filters = source.filters
    if not compare(filters, target.filters) then target.filters = filters end
  end
  if target.active ~= source.active then target.active = source.active end
  if target.multiplier ~= source.multiplier then target.multiplier = source.multiplier end
  return true
end

local function copy_logistics(src, dst, changed)
  local from, to = src.get_requester_point(), dst.get_requester_point()
  if not valid(from) then return true end
  if not valid(to) then return false end
  if from.trash_not_requested ~= to.trash_not_requested then to.trash_not_requested = from.trash_not_requested end
  if from.enabled ~= to.enabled then to.enabled = from.enabled end
  local source, target = manual_sections(from), manual_sections(to)
  local partial = changed and #source == #target
  for i, section in ipairs(source) do
    if not partial or changed == section then
      local other = target[i] or to.add_section(section.group)
      if not copy_section(section, other) then return false end
    end
  end
  for i = #target, #source + 1, -1 do
    if not to.remove_section(target[i].index) then return false end
  end
  return true
end

function snapshot.logistic_slot_changed(event)
  local body, section = event.entity, event.section
  if not (valid(body) and body.type == "character" and valid(section) and section.is_manual) then return end
  local player = body.player
  if not player or writing[body.unit_number] then return end
  local data = mod.player_data and mod.player_data[player.index]
  if data and valid(data.dummy) then copy_logistics(body, data.dummy, section) end
end

-- Only the common ammo slots may block changing weapons. The rest can be
-- actual overflow from a different character. Never clear those slots.
local function prepare_weapons(src, dst)
  local from, to = src.get_inventory(inventory.character_ammo), dst.get_inventory(inventory.character_ammo)
  if not (from and to) or to.is_empty() then return end
  local weapons, old = src.get_inventory(inventory.character_guns), dst.get_inventory(inventory.character_guns)
  for i = 1, math.min(#from, #to) do
    local a = weapons and i <= #weapons and weapons[i]
    local b = old and i <= #old and old[i]
    if to[i].valid_for_read and not (a and a.valid_for_read and b and b.valid_for_read and a.name == b.name) then
      to[i].clear()
    end
  end
end

-- A snapshot must fit; when restoring from a larger backup the unused tail
-- stays with the dummy. Migrations additionally require every write to succeed.
local snapshot_options = {check_overflow = true}
local function copy_inventories(src, dst, flags, mirroring)
  local options = not flags.backup_to_player and snapshot_options or nil
  if flags.dummy_migration then
    options = {require_all = true, check_overflow = not flags.backup_to_player}
  end
  prepare_weapons(src, dst)
  for _, name in ipairs(minime.inventory_list) do
    local kind = inventory["character_"..name]
    local from, to = src.get_inventory(kind), dst.get_inventory(kind)
    if from and to then
      local _, complete = minime_inventories.transfer_inventory(from, to, options)
      if complete == false then return false end
    elseif from and not flags.backup_to_player and
        (not from.is_empty() or (from.supports_filters() and from.is_filtered())) then
      return false
    end
    if mirroring and name == "armor" and dst.character_inventory_slots_bonus ~= src.character_inventory_slots_bonus then
      dst.character_inventory_slots_bonus = src.character_inventory_slots_bonus
    end
  end
  return copy_logistics(src, dst)
end

function snapshot.copy_character(src, dst, options)
  if not (valid(src) and src.type == "character" and valid(dst) and dst.type == "character") then return false end
  if src == dst then return true end
  local flags = options or minime.EMPTY_TAB
  local player = src.player or dst.player
  local data = player and mod.player_data[player.index]
  local mirroring = not flags.dummy_migration and src.player and data and dst == data.dummy
  if flags.dummy_migration then
    migrate_properties(src, dst, flags.dummy_migration)
  elseif src.player and data then
    if mirroring then
      if not minime_inventories.align_main(src, dst, data, flags.resize_delta) then return false end
    else
      dst.character_inventory_slots_bonus = src.character_inventory_slots_bonus
    end
    save_properties(src, dst, data, flags.keep_opened)
  elseif dst.player and data then
    snapshot.restore_properties(data, dst, flags.keep_opened)
  else
    migrate_properties(src, dst, "snapshot")
  end
  local id = dst.unit_number
  if id then writing[id] = true end
  local ok, complete = pcall(copy_inventories, src, dst, flags, mirroring)
  if id then writing[id] = nil end
  if not ok then error(complete, 0) end
  if flags.dummy_migration then assert(complete, "Cannot retain complete character backup") end
  return complete
end

function snapshot.is_writing(body)
  return body and body.valid and writing[body.unit_number]
end

-- set_stack copies contents, but does not transfer identity. Exchange numbered
-- originals only at the commit point, once the new body has accepted all its
-- copies. The dummy becomes the owner for slots outside the new body's range.
function snapshot.exchange_numbered(old, replacement, backup)
  local moved = {}
  local function rollback()
    for i = #moved, 1, -1 do
      local pair = moved[i]
      assert(pair[1].swap_stack(pair[2]), "Cannot restore numbered character item")
    end
    return false
  end
  for _, name in ipairs(minime.inventory_list) do
    local kind = inventory["character_"..name]
    local left = old and old.get_inventory(kind)
    local right = replacement.get_inventory(kind)
    local spare = backup.get_inventory(kind)
    local before, after = left and #left or 0, right and #right or 0
    for i = 1, math.max(before, after) do
      local from = i <= before and left or spare
      local to = i <= after and right or spare
      local stack = from and i <= #from and from[i]
      if stack and stack.valid_for_read and stack.item_number then
        local copy = to and i <= #to and to[i]
        if not (copy and copy.valid_for_read and copy.name == stack.name and copy.quality == stack.quality
            and copy.count == stack.count and stack.swap_stack(copy)) then return rollback() end
        moved[#moved + 1] = {stack, copy}
      end
    end
  end
  return true
end

return snapshot
