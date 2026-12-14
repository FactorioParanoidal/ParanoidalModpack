minime.entered_file()

-- If a character mod has been removed and players still were using a character
-- provided by that mod, chances are this character came with its own character-
-- corpse, and the corpses will have been removed as well.
-- In order to protect players from losing expensive equipment due to removal
-- of modded corpses, we backup the corpses and create a generic fallback corpse
-- in on_configuration_changed, if necessary.
local minime_corpse = {}


------------------------------------------------------------------------------------
--                   Compile list of character-corpse prototypes                  --
------------------------------------------------------------------------------------
minime_corpse.make_corpse_list = function()
  minime.entered_function()

  -- Find all character prototypes
  local corpses = prototypes.get_entity_filtered({
    {filter = "type", type = "character-corpse"},
  })

  -- Get prototype of our own generic corpse
  local corpse = corpses[minime.generic_corpse_name]

  -- Initialize lookup list with data of generic corpse.
  mod.minime_corpse_prototypes = {
    [minime.generic_corpse_name] = corpse and {time_to_live = corpse.time_to_live}
  }

  -- Add data for the corpses of our characters
  -- (mod.minime_character_properties may be nil if called from migration script)
  for char_name, char_data in pairs(mod.minime_character_properties or {}) do
    corpse = char_data.corpse and corpses[char_data.corpse]
    if corpse and not mod.minime_corpse_prototypes[corpse.name] then
      mod.minime_corpse_prototypes[corpse.name] = {time_to_live = corpse.time_to_live}
    end
  end
minime.show("mod.minime_corpse_prototypes", mod.minime_corpse_prototypes)

  minime.entered_function("leave")
end


------------------------------------------------------------------------------------
--                         Remove corpse from player data                         --
------------------------------------------------------------------------------------
-- Only the actual entity identifies a backup. Two deaths can share position,
-- cause and tick; unrelated invalid handles may still need a generic corpse.
local function find_corpse(entity)
  if not (entity and entity.valid) then return end
  local owner, slot
  for id, entries in pairs(mod.minime_corpses) do
    for index, data in pairs(entries) do
      -- A death in progress also has temporary player and cause fields.
      if type(data) == "table" and data.entity == entity then
        if owner then return end -- ambiguous ownership
        owner, slot = id, index
      end
    end
  end
  return owner, slot
end

minime_corpse.remove_corpse_data = function(event)
  minime.entered_function({event})

  local char_id = event.dead_character_id
  local corpse_index = event.corpse_index

  local corpse = event.corpse or event.entity
  if not char_id then char_id, corpse_index = find_corpse(corpse) end

minime.show("corpse", corpse)
minime.show("not corpse.valid", corpse and not corpse.valid)
minime.show("type(corpse)", type(corpse))

minime.show("mod.minime_corpses", mod.minime_corpses)
  local data

  -- Event data contains a pointer to a specific corpse
  if char_id and corpse_index then
minime.writeDebug("Ищем труп по данным события!")
    data = mod.minime_corpses[char_id] and mod.minime_corpses[char_id][corpse_index]
minime.show("data", data)
    if data then
      minime.writeDebug("mod.minime_corpses[%s][%s]", {char_id, corpse_index})

      -- Destroy inventory
      if data.inventory and data.inventory.valid then
        data.inventory.destroy()
        minime.writeDebug("Инвентарь трупа %s, созданного на тике %s, удалён!",
                          {minime.argprint(data.entity), data.character_corpse_tick_of_death})
      end

      -- Only retire the backup. Collecting items and removing the entity belong to the game.
      -- Remove all data of this corpse
      mod.minime_corpses[char_id][corpse_index] = nil
      minime.writeDebug("Удалены данные mod.minime_corpses[%s][%s]!",
                        {char_id, corpse_index})
      if not next(mod.minime_corpses[char_id]) then
        mod.minime_corpses[char_id] = nil
        minime.writeDebug("Удалён mod.minime_corpses[%s]!", {char_id})
      end
    end
  end

  minime.entered_function("leave")
end


------------------------------------------------------------------------------------
--                         Update inventory in corpse data                        --
------------------------------------------------------------------------------------
minime_corpse.update_corpse_inventory = function(corpse_data, entity)
  minime.entered_function({corpse_data, entity and entity.name or "nil"})

  if type(corpse_data) ~= "table" or not (corpse_data.dead_character_id and corpse_data.corpse_index) then
    minime.arg_err(corpse_data, "corpse_data")
  end
  minime.check_args(entity, "LuaEntity", "character-corpse entity")

  local inventory = corpse_data.inventory
  local entity_inventory = entity.get_inventory(defines.inventory.character_corpse)

  -- Sync inventory of old entity with stored data
  if inventory and entity_inventory then

    -- Resize inventory
    if #inventory ~= #entity_inventory then
      minime.writeDebug("Меняем размер сохранённого инвентаря с %s на %s",
                        {#inventory, #entity_inventory})
      inventory.resize(#entity_inventory)
    end

    -- Backup items
    minime.writeDebug("Создаём резервную копию инвентаря")
    for slot = 1, #entity_inventory do
      inventory[slot].set_stack(entity_inventory[slot])
      minime.writeDebug("Сохранена копия ячейки %s: %s (%s)", {
        slot,
        inventory[slot].valid_for_read and inventory[slot].name or "empty",
        inventory[slot].valid_for_read and inventory[slot].count or "nil"
      })
    end
  end

  minime.entered_function("leave")
end


-- Pre-mining is also raised when collection fails. Defer confirmation until
-- the next tick; a surviving corpse may now have fewer items than its backup.
function minime_corpse.finish_mining()
  script.on_event(defines.events.on_tick, nil)
  local pending = mod.minime_pending_mines
  mod.minime_pending_mines = nil
  for _, check in ipairs(pending) do
    local entries = mod.minime_corpses[check.dead_character_id]
    local data = entries and entries[check.corpse_index]
    if data and data.entity == check.entity then
      if check.entity.valid then
        if data.inventory and data.inventory.valid then
          -- Legacy entries can lack their redundant owner and slot fields.
          check.inventory = data.inventory
          minime_corpse.update_corpse_inventory(check, check.entity)
        end
      else
        minime_corpse.remove_corpse_data(check)
      end
    end
  end
end

function minime_corpse.on_pre_mined(event)
  local owner, slot = find_corpse(event.entity)
  if not owner then return end
  local pending = mod.minime_pending_mines
  if not pending then
    pending = {}
    mod.minime_pending_mines = pending
    script.on_event(defines.events.on_tick, minime_corpse.finish_mining)
  end
  pending[#pending + 1] = {dead_character_id = owner, corpse_index = slot, entity = mod.minime_corpses[owner][slot].entity}
end

------------------------------------------------------------------------------------
--                                 Replace corpse                                 --
------------------------------------------------------------------------------------
minime_corpse.replace_corpse = function(corpse_data, new_name, old_entity)
  minime.entered_function({corpse_data, new_name, old_entity and old_entity.name or "nil"})

  if type(corpse_data) ~= "table" or
      not (corpse_data.dead_character_id and corpse_data.corpse_index) then
    minime.arg_err(corpse_data, "corpse_data")
  end
  minime.check_args(new_name, "string", "имя трупа")

  old_entity = old_entity or corpse_data.entity
minime.show("old_entity", old_entity)

  local char_id = corpse_data.dead_character_id
  local corpse_index = corpse_data.corpse_index
  local old_data = mod.minime_corpses[char_id] and
                    mod.minime_corpses[char_id][corpse_index]

  -- Only create the corpse if the surface it was on still exists. It makes no sense to
  -- fall back to player.surface because the player may be on another surface that is
  -- smaller. If the surface has been removed, the corpse will be lost, but that's not
  -- our fault! :-D
  --~ local surface = (type(old_data.surface) == "string" and game.surfaces[old_data.surface]) or
                    --~ (type(old_data.surface) == "table" and
                      --~ old_data.surface.object_name == "LuaSurface" and old_data.surface)
  local surface = minime.ascertain_surface(old_data.surface)

  local inventory = old_data.inventory

  minime.writeDebug("Найдены данные удалённого трупа \"%s\" (%s из %s) для умершего персонажа \"%s\": %s",
                    {corpse_data.name, corpse_index, table_size(mod.minime_corpses[char_id]), char_id, corpse_data})

  if surface and surface.valid and inventory and inventory.valid then
    if old_entity and old_entity.valid then
      -- Sync inventory of old entity with stored data
      minime.writeDebug("Обновляем сохранённый инвентарь!")
      minime_corpse.update_corpse_inventory(old_data, old_entity)

      -- Remove old corpse entity
      minime.writeDebug("Удаляем старый труп %s!", old_entity.name)
      old_entity.destroy({raise_destroy = true})
    end

    -- Create new corpse
    local new = surface.create_entity({
      name = new_name,
      inventory_size = #inventory,
      position = old_data.position,
      direction = old_data.direction,

      raise_built = true,
      create_build_effect_smoke = false,
      spawn_decorations = true,
      move_stuck_players = true,
    })
    -- A missing prototype has no live corpse to fall back to. Keep its backup
    -- eligible for the next configuration pass if creation failed or a build
    -- handler removed the replacement. Live swaps and uninstall are separate.
    if new_name == minime.generic_corpse_name and not (new and new.valid) then
      minime.entered_function("leave")
      return
    end
    minime.writeDebug("Создана замена %s \"%s\" для персонажа %s!",
                      {new.type, new.name, old_data.dead_character_id})

    -- Make sure the corpse has really been created!
    if new and new.valid then
      -- Update corpse data
      old_data.entity = new

      -- Update corpse entity
      -- This can't be nil!
      if old_data.character_corpse_player_index then
        new.character_corpse_player_index = old_data.character_corpse_player_index
      end
      new.character_corpse_tick_of_death = old_data.character_corpse_tick_of_death
      new.character_corpse_death_cause = old_data.character_corpse_death_cause or ""
      minime.writeDebug("Заданы индекс игрока (%s), тик (%s) и причина смерти (%s) трупа.",
                        {new.character_corpse_player_index or "nil",
                          new.character_corpse_tick_of_death,
                          new.character_corpse_death_cause})

      new.orientation = old_data.orientation
      minime.writeDebug("Изменена ориентация на %s", {new.orientation})

      -- Fill inventory
      if inventory then
        local new_inventory = new.get_inventory(defines.inventory.character_corpse)

        for slot = 1, #inventory do
          new_inventory[slot].set_stack(inventory[slot])
          --~ minime.writeDebug("Copied slot %s: %s (%s)",
                            --~ {slot, inventory[slot].name, inventory[slot].count})
          minime.writeDebug("Скопирована ячейка %s: %s",
                            {slot, minime.argprint(inventory[slot])})
        end
      end
      minime.writeDebug("Копирование инвентаря завершено!")
    end
  end

  minime.entered_function("leave")
end


------------------------------------------------------------------------------------
--                              Check stored corpses                              --
------------------------------------------------------------------------------------
minime_corpse.check_corpses = function()
  minime.entered_function()
  -- Loading with changed prototypes can precede the pending tick. Do not
  -- recreate the inventory of an already collected corpse as a fallback.
  if mod.minime_pending_mines then minime_corpse.finish_mining() end

  --~ local name, corpses, current
  local name, current

  -- Entities can have more than one corpse (only relevant for modded characters)!
  for char_id, char_data in pairs(mod.minime_corpses or {}) do
    minime.writeDebugNewBlock("Checking corpses of character %s", {char_id})

    -- Check each corpse
    for c, corpse in pairs(char_data) do
      name = corpse.name

      -- The old zero-TTL migration wrote death + 0. Repair a surviving record
      -- without copying items or replaying the migration on physical corpses.
      if char_id == "migrated corpses" and corpse.corpse_expires_on_tick ~= nil and
          corpse.corpse_expires_on_tick == corpse.character_corpse_tick_of_death then
        corpse.corpse_expires_on_tick = nil
      end

      -- Remove data of expired corpse
      --~ if corpse.corpse_expires_on_tick <= game.tick then
      if corpse.corpse_expires_on_tick and
          corpse.corpse_expires_on_tick <= game.tick then

        minime.writeDebug("Удаление трупа \"%s\" (срок истёк на тике %s)",
                          {name, corpse.corpse_expires_on_tick})
        minime_corpse.remove_corpse_data(corpse)

      -- If the corpse prototype doesn't exist, and if we didn't replace it with
      -- the generic corpse yet, do that now!
      elseif not (mod.minime_corpse_prototypes[name] or corpse.use_generic) then
        minime.writeDebug("Ожидаемый прототип \"%s\" не существует!", {name})
        minime_corpse.replace_corpse(corpse, minime.generic_corpse_name)

        if corpse.entity and corpse.entity.valid and corpse.entity.name == minime.generic_corpse_name then
          minime.writeDebug("Пометить труп как универсальный!")
          corpse.use_generic = true
        end

      -- Corpse prototype exists or has already been replaced with generic corpse
      else
        current = corpse.entity
        if current and current.valid then
          -- Corpse prototype exists, but generic corpse is used
          if current.name ~= name and mod.minime_corpse_prototypes[name] then
            minime.writeDebug("Замена трупа персонажа \"%s\" на \"%s\"!",
                              {name, current.name})
            minime_corpse.replace_corpse(corpse, name, current)

            minime.writeDebug("Снять флаг универсального трупа!")
            corpse.use_generic = nil

          -- Found expected corpse. Sync inventory with stored data!
          else
            minime.writeDebug("Синхронизация сохранённых данных инвентаря с %s",
                              {current.name})
            minime_corpse.update_corpse_inventory(corpse, current)
          end
        end
      end
    end
  end

  minime.entered_function("leave")
end


------------------------------------------------------------------------------------
--  When a character has died, get all the data we want to store with the corpse  --
--  but can't access anymore when the corpse is created in on_post_entity_died.   --
------------------------------------------------------------------------------------
minime_corpse.on_player_died = function(event)
  minime.entered_function({event})

  local player = minime.ascertain_player(event.player_index)
  local char = player.character

minime.show("player", player)
minime.show("char", char)
minime.show("char.valid", char and char.valid)

  if char and char.valid then
    local killer = event.cause
minime.show("killer.type", killer and killer.type)
minime.show("killer.name", killer and killer.name)
    if killer then
      if killer.type == "character" then
        killer = (killer.player and killer.player.name) or
                  (killer.associated_player and killer.associated_player.name)
      else
        killer = minime.loc_name(killer)
      end
    end
minime.show("killer", killer)

    -- These values will be shared by all corpses generated for this character.
    mod.minime_corpses[char.unit_number] = {
      character_corpse_player_index = player.index,
      character_corpse_death_cause = killer,
    }
minime.show("mod.minime_corpses["..char.unit_number.."]", mod.minime_corpses[char.unit_number])

  -- Nothing to do
  else
    minime.writeDebug("У %s нет персонажа!", {minime.argprint(player)})
  end

  minime.entered_function("leave")
end

------------------------------------------------------------------------------------
--  When a character has died, get all the data we want to store with the corpse  --
--  but can't access anymore when the corpse is created in on_post_entity_died.   --
------------------------------------------------------------------------------------
minime_corpse.on_entity_died = function(event)
  minime.entered_function({event})

  local entity = event.entity

minime.show("entity", entity)
minime.show("entity.player", entity.player)
minime.show("entity.associated_player", entity.associated_player)

  -- We can skip this for characters we don't care about
  if mod.minime_character_properties and
      mod.minime_character_properties[entity.name] then

    minime.writeDebug("Нас интересует погибший %s!", {minime.argprint(entity)})
    -- If the dead character was connected to a player, we've already initialized
    -- the table for this corpse!
    if not mod.minime_corpses[entity.unit_number] then
      minime.writeDebug("Инициализация таблицы трупа для погибшего %s", {minime.argprint(entity)})
      -- If the death was caused by a character, we want the name of the player!
      local killer = event.cause
minime.show("killer.type", killer and killer.type)
      if killer then
        if killer.type == "character" then
          killer = (killer.player and killer.player.name) or
                    (killer.associated_player and killer.associated_player.name)
        else
          killer = minime.loc_name(killer)
        end
      end
minime.show("killer", killer)

      -- Initialize the corpse table with data we get from the character. These
      -- values will be shared by all corpses generated for this character.
      mod.minime_corpses[entity.unit_number] = {
        character_corpse_player_index = entity.associated_player and
                                        entity.associated_player.index,
        character_corpse_death_cause = killer,
      }
    -- Nothing to do!
    else
      minime.writeDebug("Таблица трупа уже инициализирована!")
    end
  end
minime.show("mod.minime_corpses["..entity.unit_number.."]", mod.minime_corpses[entity.unit_number])
  minime.entered_function("leave")
end


------------------------------------------------------------------------------------
--    Back up the new corpse and update the inventory data of all other corpses   --
------------------------------------------------------------------------------------
minime_corpse.on_post_entity_died = function(event)
  minime.entered_function({event})

  ------------------------------------------------------------------------------------
  -- Back up data of the new corpse
  local corpses = event.corpses
  --~ local inventory, inventory_copy, data, proto
  local inventory, inventory_copy, proto

  local char_id = event.unit_number

  if mod.minime_corpses[event.unit_number] then
    -- There may be several corpses!
    for corpse_index, corpse in pairs(corpses) do
minime.show("game.tick", game.tick)
minime.show("corpse.character_corpse_tick_of_death", corpse.character_corpse_tick_of_death)

      inventory = corpse.get_inventory(defines.inventory.character_corpse)
      inventory_copy = inventory and game.create_inventory(#inventory)

      for s = 1, #inventory do
        inventory_copy[s].set_stack(inventory[s])
      end

      proto = mod.minime_corpse_prototypes[corpse.name] or
              minime.arg_err(proto, "corpse prototype name")

      table.insert(mod.minime_corpses[char_id], {
        entity = corpse,
        name = corpse.name,
        position = corpse.position,
        orientation = corpse.orientation,
        surface = corpse.surface.name,
        direction = corpse.direction,
        inventory = inventory_copy,

        -- Copy character-wide values to corpse data
        character_corpse_player_index = mod.minime_corpses[char_id].character_corpse_player_index,
        character_corpse_death_cause = mod.minime_corpses[event.unit_number].character_corpse_death_cause,

        character_corpse_tick_of_death = corpse.character_corpse_tick_of_death,
        --~ corpse_expires_on_tick = event.tick + (proto.time_to_live),
        corpse_expires_on_tick = (proto.time_to_live > 0) and
                                    (event.tick + proto.time_to_live) or nil,

        -- For unique identification, store unit number of dead character and index of
        -- corpse in this table
        dead_character_id = char_id,
        corpse_index = corpse_index,
      })
      minime.writeDebug("Сохранён %s в mod.minime_corpses[%s]!",
                        {minime.argprint(corpse), event.unit_number})
    end
    -- As these values have been copied to all corpses, we can remove the originals!
    mod.minime_corpses[char_id].character_corpse_player_index = nil
    mod.minime_corpses[char_id].character_corpse_death_cause = nil
    if not next(mod.minime_corpses[char_id]) then mod.minime_corpses[char_id] = nil end

minime.show("mod.minime_corpses["..char_id.."]", mod.minime_corpses[char_id])

  end

  minime.entered_function("leave")
end


------------------------------------------------------------------------------------
minime.entered_file("leave")

return minime_corpse
