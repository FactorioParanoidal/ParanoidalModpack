-- Backups are per dead character and per physical corpse. Never identify a
-- corpse by position, tick or cause: several players can die on the same tile.
local corpses = {}
local inventory_id = defines.inventory.character_corpse

function corpses.make_corpse_list()
  local known = {}
  for name, prototype in pairs(prototypes.get_entity_filtered({{filter = "type", type = "character-corpse"}})) do
    known[name] = {time_to_live = prototype.time_to_live}
  end
  mod.minime_corpse_prototypes = known
end

local function find(entity)
  if not (entity and entity.valid) then return end
  local owner, slot
  for id, entries in pairs(mod.minime_corpses or minime.EMPTY_TAB) do
    for index, record in pairs(entries) do
      if type(record) == "table" and record.entity == entity then
        if owner then return end -- an ambiguous backup is not safe to retire
        owner, slot = id, index
      end
    end
  end
  return owner, slot
end

local function retire(id, slot, entity)
  local entries = mod.minime_corpses and mod.minime_corpses[id]
  local record = entries and entries[slot]
  if not record or (entity and record.entity ~= entity) then return end
  if record.inventory and record.inventory.valid then record.inventory.destroy() end
  entries[slot] = nil
  if not next(entries) then mod.minime_corpses[id] = nil end
end

function corpses.remove_corpse_data(event)
  local entity = event.corpse or event.entity
  local id, slot = event.dead_character_id, event.corpse_index
  if not id then id, slot = find(entity) end
  if id and slot then retire(id, slot, entity) end
end

local function copy_stacks(source, target)
  if not (source and source.valid and target and target.valid and #target >= #source) then return false end
  for i = 1, #source do
    local stack = source[i]
    if stack.valid_for_read and not target[i].set_stack(stack) then return false end
  end
  return true
end

-- A failed copy must not replace the only complete script inventory. This is
-- run at death, after partial collection and on configuration change, not per tick.
function corpses.update_corpse_inventory(record, entity)
  if not (entity and entity.valid and entity.type == "character-corpse") then return false end
  local inventory = entity.get_inventory(inventory_id)
  if not (inventory and inventory.valid) then return false end
  local snapshot = game.create_inventory(#inventory)
  if not copy_stacks(inventory, snapshot) then
    if snapshot and snapshot.valid then snapshot.destroy() end
    return false
  end
  local old = record.inventory
  record.inventory = snapshot
  record.surface, record.position = entity.surface, entity.position
  record.orientation, record.direction = entity.orientation, entity.direction
  record.quality, record.color, record.force = entity.quality.name, entity.color, entity.force
  record.character_corpse_player_index = entity.character_corpse_player_index or record.character_corpse_player_index
  record.character_corpse_tick_of_death = entity.character_corpse_tick_of_death
  local cause = entity.character_corpse_death_cause
  if cause and cause ~= "" then record.character_corpse_death_cause = cause end
  if old and old.valid then old.destroy() end
  return true
end

-- Pre-mining is raised even if collection fails. Reconcile only the very same
-- entity after the engine has either removed it or left a partial inventory.
function corpses.finish_mining()
  script.on_event(defines.events.on_tick, nil)
  local pending = mod.minime_pending_mines
  mod.minime_pending_mines = nil
  for _, check in ipairs(pending or minime.EMPTY_TAB) do
    local id, slot = check.dead_character_id, check.corpse_index
    local entries = mod.minime_corpses[id]
    local record = entries and entries[slot]
    if record and record.entity == check.entity then
      if check.entity and check.entity.valid then
        corpses.update_corpse_inventory(record, check.entity)
      else
        retire(id, slot, check.entity)
      end
    end
  end
end

function corpses.on_pre_mined(event)
  local id, slot = find(event.entity)
  if not id then return end
  local pending = mod.minime_pending_mines
  if not pending then
    pending = {}
    mod.minime_pending_mines = pending
    script.on_event(defines.events.on_tick, corpses.finish_mining)
  else
    for _, check in ipairs(pending) do if check.entity == event.entity then return end end
  end
  pending[#pending + 1] = {dead_character_id = id, corpse_index = slot, entity = event.entity}
end

local function restore_entity(record, name, surface)
  local inventory = record.inventory
  local owner = record.character_corpse_player_index
  if owner and not game.get_player(owner) then owner = nil end
  local force = record.force
  if force and not force.valid then force = nil end
  local quality = record.quality and prototypes.quality[record.quality]
  local entity = surface.create_entity{
    name = name, position = record.position, direction = record.direction,
    inventory_size = #inventory, player_index = owner, color = record.color,
    quality = quality, force = force,
    create_build_effect_smoke = false, spawn_decorations = true, move_stuck_players = true,
  }
  if not (entity and entity.valid) then return end
  local target = entity.get_inventory(inventory_id)
  if not copy_stacks(inventory, target) then
    entity.destroy()
    return
  end
  entity.character_corpse_tick_of_death = record.character_corpse_tick_of_death
  entity.character_corpse_death_cause = record.character_corpse_death_cause or ""
  if record.orientation then entity.orientation = record.orientation end
  return entity, target
end

-- Install a complete replacement before notifying other mods. The old entity
-- remains authoritative until the new inventory has accepted every stack.
function corpses.replace_corpse(record, name, old)
  local prototype = prototypes.entity[name]
  if not (prototype and prototype.type == "character-corpse") then return false end
  old = old or record.entity
  if old and old.valid then
    if old ~= record.entity or not corpses.update_corpse_inventory(record, old) then return false end
  end
  local surface = minime.ascertain_surface(record.surface)
  if not (surface and record.inventory and record.inventory.valid) then return false end
  local entity, target = restore_entity(record, name, surface)
  if not entity then return false end
  if old and old.valid then
    local source, moved = old.get_inventory(inventory_id), {}
    local function rollback()
      for i = #moved, 1, -1 do
        local slot = moved[i]
        assert(source[slot].swap_stack(target[slot]), "Cannot restore numbered corpse item")
      end
      entity.destroy()
      return false
    end
    -- Preserve item numbers on live swaps, not just the data of copied stacks.
    for i = 1, #source do
      local stack = source[i]
      if stack.valid_for_read and stack.item_number then
        if not stack.swap_stack(target[i]) then return rollback() end
        moved[#moved + 1] = i
      end
    end
    if not old.destroy({raise_destroy = true}) and old.valid then return rollback() end
  end
  if not entity.valid then return false end
  record.entity = entity
  script.raise_script_built{entity = entity}
  return entity.valid and record.entity == entity
end

function corpses.check_corpses()
  if mod.minime_pending_mines then corpses.finish_mining() end
  for id, entries in pairs(mod.minime_corpses or minime.EMPTY_TAB) do
    for slot, record in pairs(entries) do
      if type(record) == "table" and record.name then
        -- Legacy records may lack or disagree with the actual table key.
        record.dead_character_id, record.corpse_index = id, slot
        if id == "migrated corpses" and record.corpse_expires_on_tick == record.character_corpse_tick_of_death then
          record.corpse_expires_on_tick = nil
        end
        local current = record.entity
        local exists = mod.minime_corpse_prototypes[record.name]
        if record.corpse_expires_on_tick and record.corpse_expires_on_tick <= game.tick then
          retire(id, slot)
        elseif not exists and not record.use_generic then
          if corpses.replace_corpse(record, minime.generic_corpse_name) then record.use_generic = true end
        elseif current and current.valid then
          if exists and current.name ~= record.name then
            if corpses.replace_corpse(record, record.name, current) then record.use_generic = nil end
          else
            corpses.update_corpse_inventory(record, current)
          end
        end
      end
    end
  end
end

local function death(entity, player, cause)
  if not (entity and entity.valid and entity.type == "character" and entity.unit_number) then return end
  local id = entity.unit_number
  if mod.minime_corpses[id] then return end
  local reason
  if cause and cause.valid then
    local killer = cause.type == "character" and (cause.player or cause.associated_player)
    reason = killer and killer.valid and killer.name or minime.loc_name(cause)
  end
  mod.minime_corpses[id] = {
    character_corpse_player_index = player and player.valid and player.index or nil,
    character_corpse_death_cause = reason,
  }
end

function corpses.on_player_died(event)
  local player = game.get_player(event.player_index)
  if player and mod.minime_corpses then death(player.character, player, event.cause) end
end

function corpses.on_entity_died(event)
  local entity = event.entity
  if not (entity and entity.valid and entity.type == "character") then return end
  if mod.minime_character_properties and mod.minime_character_properties[entity.name] then
    death(entity, entity.player or entity.associated_player, event.cause)
  end
end

function corpses.on_post_entity_died(event)
  local id = event.unit_number
  local entries = id and mod.minime_corpses[id]
  if not entries then return end
  for slot, entity in pairs(event.corpses) do
    if entity.valid and entity.type == "character-corpse" and entries[slot] == nil then
      local ttl = entity.prototype.time_to_live
      local record = {
        entity = entity, name = entity.name, dead_character_id = id, corpse_index = slot,
        character_corpse_player_index = entries.character_corpse_player_index,
        character_corpse_death_cause = entries.character_corpse_death_cause,
        corpse_expires_on_tick = ttl > 0 and (event.tick + ttl) or nil,
      }
      if corpses.update_corpse_inventory(record, entity) then entries[slot] = record end
    end
  end
  entries.character_corpse_player_index, entries.character_corpse_death_cause = nil, nil
  if not next(entries) then mod.minime_corpses[id] = nil end
end

return corpses
