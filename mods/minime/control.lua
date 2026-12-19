minime = require(string.format("__%s__/common", script.mod_name))
if script.active_mods.gvv then require("__gvv__.gvv")() end
BP_SANDBOXES = script.active_mods["blueprint-sandboxes"] ~= nil
mod = storage

local scripts = minime.modRoot..".scripts."
minime_gui = require(scripts.."gui")
minime_forces = require(scripts.."forces")
minime_player = require(scripts.."player")
minime_character = require(scripts.."character")
minime_corpse = require(scripts.."corpse")
minime_inventories = require(scripts.."inventories")
minime_surfaces = require(scripts.."surfaces")
minime_if = require(scripts.."remote_interface")
minime_events = require(scripts.."events")
minime_commands = require(scripts.."commands")

local function supports_characters()
  local level = script.level
  return not (level.mod_name and minime.scenarios_without_character[level.mod_name] == level.level_name)
end

local function characterless_player_created(event)
  -- Repair the legacy spelling only in a writable event.
  mod.no_characters, mod.no_characcters = true, nil
  minime_player.on_player_created(event)
end

local function attach_events()
  if mod.minime_uninstalled then
    -- Deletion of a surface requested by /minime-uninstall is asynchronous.
    if mod.deleted_surfaces then script.on_event(defines.events.on_surface_deleted, minime_surfaces.on_surface_deleted) end
  elseif not supports_characters() then
    script.on_event(defines.events.on_player_created, characterless_player_created)
  else
    minime_events.get_event_handlers()
    minime_events.attach_events()
    if minime.character_selector and mod.optional_events and mod.optional_events.shortcut then
      minime_events.attach_events(minime.optional_events.shortcut)
    end
  end
end

local function disable_for_scenario()
  local reason = {"minime-selector-mode.disabled-no-char-scenario", script.level.level_name,
    {"?", {"mod-name."..script.level.mod_name}, script.level.mod_name}}
  if script.active_mods.CharacterModHelper then
    minime.remote_call("CharacterModHelper", "selector_mode_disabled", minime.modName, reason)
    minime.remote_call("CharacterModHelper", "forbid_character_commands", minime.modName)
  else
    game.print({"minime-selector-mode.wrapper", {"mod-name."..script.mod_name}, reason})
  end
  mod.no_characters, mod.no_characcters = true, nil
  local shortcut = minime.toggle_gui_input_shortcut_name
  for _, player in pairs(game.players) do
    minime_gui.remove_gui(player)
    if prototypes.shortcut[shortcut] and player.is_shortcut_available(shortcut) then
      player.set_shortcut_available(shortcut, false)
    end
  end
  attach_events()
end

local function seed_player(player)
  local index = player.index
  if not player.connected or mod.player_data[index] then return end
  local char = player.character or player.cutscene_character
  local controller = player.controller_type
  mod.player_data[index] = {
    last_character = char and char.valid and char.name or "",
    char_entity = char,
    god_mode = controller == defines.controllers.god or nil,
    editor_mode = controller == defines.controllers.editor or nil,
  }
end

-- Also called from the Bob Classes interface when it loads first.
function init(event)
  mod = storage
  if mod.minime_uninstalled then return end
  if minime.is_debug then helpers.check_prototype_translations() end
  if not supports_characters() then return disable_for_scenario() end
  if mod.no_characters or mod.no_characcters then
    mod.no_characters, mod.no_characcters = nil, nil
    minime.remote_call("CharacterModHelper", "selector_mode_active", minime.modName)
    minime.remote_call("CharacterModHelper", "allow_character_commands", minime.modName)
  end

  for _, key in ipairs({"player_data", "force_data", "minime_corpses", "map_settings", "optional_events"}) do
    mod[key] = mod[key] or {}
  end
  mod.researched_by = nil -- superseded by direct queries of the current force
  if not minime.character_selector then mod.optional_events.shortcut = nil end
  if event.name == "on_init" then
    for _, player in pairs(game.players) do seed_player(player) end
  end
  local flags = {dont_hide = true}
  local dummy, created = minime_surfaces.dummy(flags)
  if not created then minime_surfaces.blacklist_surface(dummy.name) end
  minime_character.make_armor_list()
  minime_character.update_character_list({defer_pages = true})
  minime_corpse.make_corpse_list()
  if minime.character_selector then
    for name in pairs(mod.minime_characters) do minime_character.initialize_character_preview(name, flags) end
  end
  minime_surfaces.hide_surface()
  minime_player.update_global_settings({keep_gui = true})
  for _, player in pairs(game.players) do
    if player.connected and not player.cutscene_character then
      minime_player.init_player({player = player})
    else
      minime_gui.remove_gui(player)
    end
  end
  attach_events()
end

script.on_init(function() init({name = "on_init"}) end)

script.on_configuration_changed(function(event)
  mod = storage
  if mod.minime_uninstalled then return end
  local change = event.mod_changes and event.mod_changes.minime
  local added = change and not change.old_version
  if not supports_characters() then
    if not (added and mod.no_characters) then disable_for_scenario() end
    return
  end
  for _, record in pairs(mod.player_data or minime.EMPTY_TAB) do
    if not script.active_mods.bobclasses then record.bob_class = nil end
    if not script.active_mods.jetpack then record.flying = nil end
  end
  if not added or not mod.minime_characters then
    init({name = "on_configuration_changed"})
  elseif storage.rebuild_preview_characters and minime.character_selector then
    for _, player in pairs(game.connected_players) do minime_player.initialize_player_previews(player) end
  end
  storage.rebuild_preview_characters = nil
  if mod.no_characters then return end
  if not minime.character_selector then
    local characters = mod.minime_characters
    local fallback = characters.character and "character" or next(characters)
    for index, player in pairs(game.players) do
      local record = mod.player_data[index]
      local last = record and record.last_character
      if last and last ~= "" and not characters[last] and fallback then
        record.last_character = fallback
        if player.connected and not player.cutscene_character then minime_character.switch_characters(player) end
      end
    end
    for name, room in pairs(storage.minime_preview_rooms or minime.EMPTY_TAB) do
      if room.surface and room.surface.valid then minime_surfaces.delete_surface(room.surface, name)
      else storage.minime_preview_rooms[name] = nil end
    end
  end
  minime_corpse.check_corpses()
end)

script.on_load(function()
  mod = storage
  attach_events()
end)

minime_if.attach_interfaces()

-- Keep the mod's global lock. The data-stage globals can legitimately be nil
-- when a helper common to both stages is used at runtime.
local allowed_vars = {data = true, game = true, script = true, mods = true}
setmetatable(_ENV, {
  __newindex = function(_, key, value)
    error("[ER Global Lock] Запрещена запись в глобальную переменную: "..serpent.line({key = key, value = value}))
  end,
  __index = function(_, key)
    if not allowed_vars[key] then
      error("[ER Global Lock] Запрещено чтение глобальной переменной: "..serpent.line(key))
    end
  end,
})
