minime.entered_file()

local minime_surfaces = {}

local rooms = require("scripts.preview_rooms")
minime_surfaces.preview_rooms = rooms
local new_surface_properties = {
  always_day              = true,
  generate_with_lab_tiles = true,
  no_enemies_mode         = true,
  peaceful_mode           = true,
  --~ deletable               = false,    -- READ ONLY
  show_clouds             = false,
  --~ pollutant_type          = "nil",    -- READ ONLY
  wind_speed              = 0,
}
local map_gen_settings = {
  width = 1,
  height = 1,
  autoplace_controls = {},
  autoplace_settings = {},
  default_enable_all_autoplace_controls = false,
  cliff_settings = nil,
  peaceful_mode = true,
  property_expression_names = {},
  seed = 0,
  starting_area = 0,
  starting_points = {},
  terrain_segmentation = 1,
  water = 0,
}

------------------------------------------------------------------------------------
--     Create a preview character (and surface, if necessary) for all players     --
------------------------------------------------------------------------------------
local function restore_preview_characters(char_name)
  minime.entered_function({char_name})

  if not minime.character_selector then
    minime.entered_function({}, "leave", "Выбор персонажа не активен!")
    return
  end

  minime.assert(char_name, "string", "имя прототипа персонажа")

  local c_data = mod.minime_characters and
                  mod.minime_characters[char_name] or
                  minime.arg_err(char_name, "character prototype")

minime.show(char_name, c_data)
  if not c_data.preview or c_data.preview ~= rooms.current(char_name) then
    minime.writeDebug("Необходимо инициализировать mod.minime_character[%s].preview!",
                      {char_name})
    minime_character.initialize_character_preview(char_name)
  end

  local chars = c_data.preview.entities
  local offset = 10


  local player_chars, p_data, pos

  for p, player in pairs(game.players) do
    p_data = mod.player_data[p]
    player_chars = p_data and p_data.available_characters
minime.show("player_chars", player_chars)

    if player_chars[char_name] then
      -- We make sure that preview characters of different players don't overlap by
      -- using the player index to determine the character position
      pos = {(p * offset) - offset, 0}
      rooms.entity(char_name, player, pos)
      minime.writeDebug("Создан предпросмотр %s для игрока %s!",
                        {minime.argprint(chars[p]), minime.argprint(p)})

      if chars[p] and chars[p].valid then
        chars[p].disabled_by_script = true -- Factorio 2.1: LuaEntity::active is read-only
        minime.writeDebug("Перевёл %s в неактивное состояние!", {minime.argprint(chars[p])})
      end

      -- Make sure the preview character has the same armor as the player's current
      -- character, so that it will really reflect the player's appearance!
      if player.character then
        minime.writeDebug("Обновляю броню персонажа предпросмотра!")
        minime_player.update_armor({player_index = p, character = char_name})
      end
    end
  end

  minime.entered_function("leave")
end


------------------------------------------------------------------------------------
--                               Create new surface                               --
------------------------------------------------------------------------------------
minime_surfaces.create_surface = function(surface_name, flags)
  minime.entered_function({surface_name, flags})

  minime.assert(surface_name, "string", "имя поверхности")
  minime.assert(flags, {"table", "nil"}, "таблица флагов или nil")

  local surface = game.get_surface(surface_name)
  local created = false

  -- When we create surfaces while initializing the game we will skip the call to
  -- minime_surfaces.hide_surface. We will call that function once all surfaces have
  -- been created.
  local dont_hide = flags and flags.dont_hide

  minime.writeDebugNewBlock("Create surface %s?", {minime.enquote(surface_name)})
  if surface and surface.valid then
    minime.writeDebug("Нет: поверхность уже существует!")

  else
    --~ minime.writeDebug("Yes!")
    minime.writeDebug("Да: пытаюсь добавить поверхность %s в чёрный список других модов!",
                      {minime.argprint(surface_name)})
    minime_surfaces.blacklist_surface(surface_name)

    minime.writeDebugNewBlock("Trying to create surface!")
    surface = game.create_surface(surface_name, map_gen_settings)
    created = true
    if surface_name == minime.dummy_surface then storage.minime_created_dummy = surface end
    minime.writeDebug("Создано %s!", {minime.argprint(surface)})

    if surface and surface.valid then
      -- Adjust some properties
      minime.writeDebugNewBlock("Trying to set surface properties!")
      for p_name, p in pairs(new_surface_properties) do
        if surface[p_name] == p then
          minime.writeDebug("Игнорирую свойство %s!", {minime.enquote(p_name)})
        elseif p == "nil" then
          surface[p_name] = nil
          minime.modified_msg(p_name, surface, "Removed")
        else
          surface[p_name] = p
          minime.modified_msg(p_name, surface)
        end
      end
      --~ minime.writeDebugNewBlock("Trying to blacklist surface with other mods!")
      --~ minime_surfaces.blacklist_surface(surface.name)
    end
  end

  minime.writeDebugNewBlock("Hide surface?")
  if dont_hide then
    minime.writeDebug("Нет: запрещено флагом!")

  elseif surface and surface.valid then
    minime.writeDebug("Да!")
    -- Calling function with just the surface name will hide it to all forces!
    minime_surfaces.hide_surface(surface)
  else
    minime.writeDebug("Поверхность: %s!", {surface and "недопустима" or "отсутствует"})
  end


  minime.entered_function("leave")
  return surface, created
end


------------------------------------------------------------------------------------
--                     Mark surface for removal and delete it                     --
------------------------------------------------------------------------------------
minime_surfaces.delete_surface = function(surface)
  minime.entered_function({surface})

  surface = minime.ascertain_surface(surface)

  local character = surface and surface.valid and rooms.lookup(surface)
  if character then
    rooms.clear(character)
    -- A chest, a player body, or any other unowned entity keeps even our room alive.
    if surface.count_entities_filtered{limit = 1} ~= 0 then return end
  end
  if surface and surface.valid and (character or surface == storage.minime_created_dummy)
      and surface.deletable and game.delete_surface(surface) then
    if character then storage.minime_preview_rooms[character] = nil end
    -- Deletion was queued; on_surface_deleted handles the notification later.
    mod.deleted_surfaces = mod.deleted_surfaces or {}
    mod.deleted_surfaces[surface.index] = surface.name

    minime.writeDebug("Удаляю %s!", {minime.argprint(surface)})

    --------------------------------------------------------------------------------
    --  The surface will be removed on a later tick, so we will whitelist it when --
    --  on_surface_deleted is raised for it!
    --------------------------------------------------------------------------------
    --~ -- Whitelist surface with other mods
    --~ minime.writeDebug("Whitelisting %s with other mods!",
                      --~ {minime.argprint(surface)})
    --~ minime_surfaces.whitelist_surface(surface)
    --------------------------------------------------------------------------------
  else
    minime.writeDebug("Ничего делать не нужно: %s — недопустимая поверхность!",
                      {minime.argprint(surface)})
  end

  minime.entered_function("leave")
end


------------------------------------------------------------------------------------
--                         Hide preview and dummy surfaces                        --
------------------------------------------------------------------------------------
minime_surfaces.hide_surface = function(surface_or_id, force_or_id)
  minime.entered_function({surface_or_id, force_or_id})

  local surfaces, forces
  do
    -- Use specified surface?
    minime.writeDebugNewBlock("Did we get a surface specification?")
    if surface_or_id then
      minime.writeDebug("Да! Проверяю, разрешается ли это в допустимую поверхность.")
      local surface = minime.ascertain_surface(surface_or_id)
      -- We'll hide just this one surface!
      if surface and surface.valid then
        minime.writeDebug("Да!")
        surfaces = {surface}
      -- Error: not a valid surface!
      else
        minime.writeDebug("Нет!")
        minime.arg_err(surface_or_id, "reference to a valid surface")
      end

    -- surface_or_id is nil
    else
      minime.writeDebug("Нет!")
    end

    -- Use specified force?
    minime.writeDebugNewBlock("Did we get a force specification?")
    if force_or_id then
      minime.writeDebug("Да! Проверяю, разрешается ли это в допустимую фракцию.")
      local force = minime.ascertain_force(force_or_id)
      -- We'll hide the surface(s) for just this one force!
      if force and force.valid then
        minime.writeDebug("Да!")
        forces = force and force.valid and {force}
      -- Error: not a valid force!
      else
        minime.writeDebug("Нет!")
        minime.arg_err(force_or_id, "reference to a valid force")
      end

    -- force_or_id is nil
    else
      minime.writeDebug("Нет!")
    end
minime.show("surfaces", surfaces)
minime.show("forces", forces)

    -- Use all our surfaces if none has been specified
    if not surfaces then
      minime.writeDebugNewBlock("Compiling list of surfaces to hide!")
      local s

      surfaces = { game.get_surface(minime.dummy_surface), }
      for c_name, c_data in pairs(mod.minime_characters or minime.EMPTY_TAB) do
        s = c_data.preview and c_data.preview.surface
        if s and s.valid then
          minime.writeDebug("Добавляю %s!", {minime.argprint(s)})
          table.insert(surfaces, s)
        else
          minime.writeDebug("Игнорирую поверхность для предпросмотра \"%s\"!", {c_name})
        end
      end
    end
minime.show("surfaces", surfaces)

    -- Use all forces if none has been specified
    if not forces then
      minime.writeDebugNewBlock("Compiling list of forces!")
      forces = {}

      for f_name, force in pairs(game.forces) do
        table.insert(forces, force)
      end
    end
minime.show("forces", forces)
  end


  -- Hide the surfaces!
  do
    if #surfaces > #forces then
      for f, force in pairs(forces) do
        if force.valid then
          minime.writeDebugNewBlock("Hiding these surfaces from %s:",
                                    {minime.argprint(force)})
          for s, surface in pairs(surfaces) do
            if surface.valid then
              minime.writeDebug("%s", {minime.argprint(surface)})
              force.set_surface_hidden(surface, true)
            end
          end
        end
      end

    else
      for s, surface in pairs(surfaces) do
        if surface.valid then
          minime.writeDebugNewBlock("Hiding %s from these forces:",
                                    {minime.argprint(surface)})

          for f, force in pairs(forces) do
            if force.valid then
              minime.writeDebug("%s", {minime.argprint(force)})
              force.set_surface_hidden(surface, true)
            end
          end
        end
      end
    end
  end

  minime.entered_function("leave")
end


------------------------------------------------------------------------------------
-- A surface is about to be deleted. Store its index if it's one of our surfaces! --
------------------------------------------------------------------------------------
minime_surfaces.on_pre_surface_deleted = function(event)
  minime.entered_function({event})

  local surface = game.surfaces[event.surface_index]
  local index, name = surface.index, surface.name

  -- We've deleted the surface ourselves!
  if mod.deleted_surfaces and mod.deleted_surfaces[index] then
    minime.writeDebug("%s помечена для удаления!", {minime.argprint(surface)})

  -- Some other mod destroyed one of our surfaces!
  elseif name == minime.dummy_surface or rooms.lookup(surface) then
    mod.restore_surfaces = mod.restore_surfaces or {}
    local character = rooms.lookup(surface)
    mod.restore_surfaces[index] = character and {character = character} or name

    minime.writeDebug("Помечена %s для восстановления!", {minime.argprint(surface)})
  end

  minime.entered_function("leave")
end


------------------------------------------------------------------------------------
--               A surface has been deleted -- did it belong to us?               --
------------------------------------------------------------------------------------
minime_surfaces.on_surface_deleted = function(event)
  minime.entered_function({event})

  local index = event.surface_index

  -- Whitelist surface with other mods if we have deleted it ourselves!
  minime.writeDebugNewBlock("Did we delete surface %s ourselves?", {index})
  if mod.deleted_surfaces and mod.deleted_surfaces[index] then
    minime.writeDebug("Да! Добавляю поверхность \"%s\" в белый список других модов!",
                      {mod.deleted_surfaces[index]})
    minime_surfaces.whitelist_surface(mod.deleted_surfaces[index])

    minime.writeDebugNewBlock("Removing mod.deleted_surfaces[%s]!", {index})
    mod.deleted_surfaces[index] = nil
    if not next(mod.deleted_surfaces) then
      mod.deleted_surfaces = nil
      minime.writeDebug("Удалён mod.deleted_surfaces!")
    end

    minime.entered_function({}, "leave", "всё готово")
    return

  -- Proceed if it was deleted by some other mod
  else
    minime.writeDebug("Нет: продолжаем!")
  end


  local name = mod.restore_surfaces and mod.restore_surfaces[index]

  -- Leave if this surface doesn't concern us!
  if not name then
    local reason = "Нечего делать с поверхностью "..index
    minime.entered_function({}, "leave", reason)
    return
  end


  -- Recreate dummy surface and dummies?
  if name == minime.dummy_surface then
    minime.writeDebug("Восстанавливаю поверхность-заглушку!")
    minime_surfaces.create_surface(name)

    minime.writeDebug("Пересоздаю персонажей-заглушек!")
    local p_data
    for p, player in pairs(game.players) do
      p_data = mod.player_data[p]
      if p_data then
        minime.writeDebug("Создаю новую заглушку для %s!", {minime.argprint(player)})
        p_data.dummy = minime_player.make_dummy(p)
      else
        minime.writeDebug("Пропускаю: данные игрока %s ещё не созданы!")
      end
    end

  -- Recreate surface for preview character and reinitialize preview data
  elseif type(name) == "table" and name.character then
    local char_name = name.character
    if minime.character_selector and mod.minime_characters and mod.minime_characters[char_name] then
      minime.writeDebug("Восстанавливаю поверхность предпросмотра для \"%s\"!", {char_name})
      restore_preview_characters(char_name)
    elseif storage.minime_preview_rooms and not rooms.current(char_name) then
      -- An occupied room can outlive its character prototype.
      storage.minime_preview_rooms[char_name] = nil
    end
  end

  mod.restore_surfaces[index] = nil
  minime.writeDebug("Удалён mod.restore_surfaces[%s]!", {index})

  if not next(mod.restore_surfaces) then
    mod.restore_surfaces = nil
    minime.writeDebug("Удалён mod.restore_surfaces!")
  end

  minime.entered_function("leave")
end


----------------------------------------------------------------------------------
--        Mods like Bilka's "Abandoned Ruins" should ignore this surface        --
----------------------------------------------------------------------------------
minime_surfaces.blacklist_surface = function(surface)
  minime.entered_function({surface})

  surface = (type(surface) == "string" and surface) or
            (type(surface) == "userdata" and surface.object_name == "LuaSurface" and
              surface.valid and surface.name)
  minime.assert(surface, "string", "имя поверхности или поверхность")

  local mod_interfaces = {
    ["AbandonedRuins"] = {
      f_name = "exclude_surface",
      args = {surface}
    },
    ["RSO"] = {
      f_name = "ignoreSurface",
      args =  {surface}
    },
  }

  for mod_name, mod_data in pairs(mod_interfaces) do
    minime.writeDebugNewBlock("Trying to blacklist surface %s with mod \"%s\"!",
                              {minime.argprint(surface), mod_name})
    minime.remote_call(mod_name, mod_data.f_name, table.unpack(mod_data.args))
  end

  minime.entered_function("leave")
end



----------------------------------------------------------------------------------
--              Whitelist surface with mods like "Abandoned Ruins"              --
----------------------------------------------------------------------------------
minime_surfaces.whitelist_surface = function(surface)
  minime.entered_function({surface})

  surface = (type(surface) == "string" and surface) or
            (type(surface) == "userdata" and surface.valid and
              surface.object_name == "LuaSurface" and surface.name)
  minime.assert(surface, "string", "имя поверхности или поверхность")

  local mod_interfaces = {
    ["AbandonedRuins"] = {
      f_name = "reinclude_surface",
      args = {surface}
    },
  }

  for mod_name, mod_data in pairs(mod_interfaces) do
    minime.writeDebug("Пытаюсь добавить поверхность \"%s\" в белый список мода \"%s\"!",
                      {surface, mod_name})
    minime.remote_call(mod_name, mod_data.f_name, table.unpack(mod_data.args))
  end

  minime.entered_function("leave")
end



------------------------------------------------------------------------------------
minime.entered_file("leave")

return minime_surfaces
