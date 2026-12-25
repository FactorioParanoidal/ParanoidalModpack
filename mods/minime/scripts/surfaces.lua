local rooms = require("scripts.preview_rooms")
local surfaces = {preview_rooms = rooms}
local map_settings = {
  width = 1, height = 1, seed = 0, starting_area = 0, starting_points = {},
  autoplace_controls = {}, autoplace_settings = {}, default_enable_all_autoplace_controls = false,
  property_expression_names = {}, peaceful_mode = true, no_enemies_mode = true,
}

local function surface_name(value)
  if type(value) == "string" then return value end
  local surface = minime.ascertain_surface(value)
  if not surface then minime.arg_err(value, "имя поверхности или поверхность") end
  return surface.name
end

function surfaces.blacklist_surface(value)
  local name = surface_name(value)
  minime.remote_call("AbandonedRuins", "exclude_surface", name)
  minime.remote_call("RSO", "ignoreSurface", name)
end

function surfaces.whitelist_surface(value)
  minime.remote_call("AbandonedRuins", "reinclude_surface", surface_name(value))
end

local function hide(surface, force)
  if not (surface and surface.valid) then return end
  if force then
    force.set_surface_hidden(surface, true)
  else
    for _, f in pairs(game.forces) do f.set_surface_hidden(surface, true) end
  end
end

function surfaces.hide_surface(surface_id, force_id)
  local force = force_id and minime.ascertain_force(force_id)
  if force_id and not force then minime.arg_err(force_id, "фракция") end
  if surface_id then
    local surface = minime.ascertain_surface(surface_id)
    if not surface then minime.arg_err(surface_id, "поверхность") end
    hide(surface, force)
    return
  end
  hide(storage.minime_created_dummy, force)
  for _, room in pairs(storage.minime_preview_rooms or minime.EMPTY_TAB) do hide(room.surface, force) end
end

function surfaces.create_surface(name, flags)
  minime.assert(name, "string", "имя поверхности")
  local existing = game.get_surface(name)
  if existing then return existing, false end
  surfaces.blacklist_surface(name)
  local surface = game.create_surface(name, map_settings)
  if not (surface and surface.valid) then return nil, false end
  surface.always_day = true
  surface.generate_with_lab_tiles = true
  surface.show_clouds = false
  surface.wind_speed = 0
  if not (flags and flags.dont_hide) then hide(surface) end
  return surface, true
end

-- A matching name is not a creation record. In particular a scenario can
-- already own the traditional dummy surface name when this mod is installed.
function surfaces.dummy(flags)
  local room = storage.minime_created_dummy
  if room and room.valid then return room, false end
  local base = minime.dummy_surface
  local name, suffix = base, 0
  while game.get_surface(name) do
    suffix = suffix + 1
    name = base.."-"..suffix
  end
  local surface, created = surfaces.create_surface(name, flags)
  assert(created and surface and surface.valid, "minime: cannot create dummy surface")
  storage.minime_created_dummy = surface
  return surface, true
end

function surfaces.delete_surface(value, known_character)
  local surface = minime.ascertain_surface(value)
  if not surface then return false end
  local character = known_character
  if character then
    local room = rooms.current(character)
    if not room or room.surface ~= surface then return false end
  elseif surface ~= storage.minime_created_dummy then
    character = rooms.lookup(surface)
    if not character then return false end
  end
  if character then rooms.clear(character) end
  -- A player body, chest or any other unowned entity keeps both kinds of
  -- private surface alive. Never delete an occupied room on uninstall.
  if not surface.deletable or surface.count_entities_filtered{limit = 1} ~= 0 then return false end
  local index, name = surface.index, surface.name
  if not game.delete_surface(surface) then return false end
  if character then storage.minime_preview_rooms[character] = nil
  else storage.minime_created_dummy = nil end
  -- Both surface-deletion notifications run on a future tick.
  mod.deleted_surfaces = mod.deleted_surfaces or {}
  mod.deleted_surfaces[index] = name
  return true
end

function surfaces.on_pre_surface_deleted(event)
  local index = event.surface_index
  if mod.deleted_surfaces and mod.deleted_surfaces[index] then return end
  local surface = game.get_surface(index)
  if not surface then return end
  local restore
  if surface == storage.minime_created_dummy then
    restore = minime.dummy_surface
  else
    local character = rooms.lookup(surface)
    if character then restore = {character = character, name = surface.name} end
  end
  if restore then
    mod.restore_surfaces = mod.restore_surfaces or {}
    mod.restore_surfaces[index] = restore
  end
end

local function pop(key, index)
  local records = mod[key]
  if not records then return end
  local value = records[index]
  records[index] = nil
  if not next(records) then mod[key] = nil end
  return value
end

function surfaces.on_surface_deleted(event)
  local index = event.surface_index
  local deleted = pop("deleted_surfaces", index)
  if deleted then
    if not game.get_surface(deleted) then surfaces.whitelist_surface(deleted) end
    if mod.minime_uninstalled and not mod.deleted_surfaces then script.on_event(defines.events.on_surface_deleted, nil) end
    return
  end
  local restore = pop("restore_surfaces", index)
  if not restore or mod.minime_uninstalled then return end
  if restore == minime.dummy_surface then
    surfaces.dummy()
    for index, data in pairs(mod.player_data or minime.EMPTY_TAB) do
      local player = game.get_player(index)
      if player and not (data.dummy and data.dummy.valid) then
        -- Recreate a snapshot from the real body when available, never from
        -- an unrelated character found at the old coordinates.
        data.dummy = minime_player.make_dummy(player, true)
      end
    end
  elseif type(restore) == "table" and restore.character then
    local name = restore.character
    if minime.character_selector and mod.minime_characters and mod.minime_characters[name] then
      minime_character.initialize_character_preview(name)
      for p, player in pairs(game.players) do
        local data = mod.player_data[p]
        if data and data.available_characters and data.available_characters[name] then
          minime_player.initialize_player_previews(player, {character = name})
        end
      end
    elseif storage.minime_preview_rooms and not rooms.current(name) then
      storage.minime_preview_rooms[name] = nil
      if restore.name and not game.get_surface(restore.name) then surfaces.whitelist_surface(restore.name) end
    end
  end
end

return surfaces
