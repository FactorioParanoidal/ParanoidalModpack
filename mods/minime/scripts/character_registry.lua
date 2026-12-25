-- Derive the selector and the reverse index together. Nothing here depends on
-- a cache of prototype names left in Lua locals by a previous game session.
local registry = {}

local function class_names()
  local api = remote.interfaces.bobclasses
  if not (api and api.get_classes) then return end
  local classes = remote.call("bobclasses", "get_classes")
  if type(classes) ~= "table" then return end
  local names = {}
  for class, record in pairs(classes) do
    if class ~= "balanced" and type(record) == "table" and type(record.entity_name) == "string" then
      names[class] = record.entity_name
    end
  end
  return next(names) and names
end

local function excluded(name)
  local active = script.active_mods
  return (active.jetpack and name:find(minime.jetpack_pattern, 1, true)) or
    (active.bobclasses and name:find(minime.bobclasses_pattern, 1, true)) or
    (active.RenaiTransportation and name:find(minime.renaitransportation_pattern, 1, true)) or
    (active.katamari and name:find(minime.katamari_pattern, 1, true))
end

local function variants(prototypes_by_name)
  local flying = {}
  for name in pairs(prototypes_by_name) do
    local upper = name:upper()
    local start = upper:find(minime.jetpack_pattern, 2, true)
    if start then
      local base = upper:sub(1, start - 1)
      if not flying[base] or upper == base..minime.jetpack_pattern then flying[base] = name end
    end
  end
  return flying
end

local function add_skin(list, index, name, characters, flying, classes)
  local prototype = characters[name]
  if not prototype or list[name] or name == minime.dummy_character_name then return end
  local button = minime.character_button_prefix..name
  local function add_version(version, class, in_flight)
    local p = characters[version]
    if not p then return end
    local corpse = p.character_corpse
    index[version] = {base_name = name, button = button, bob_class = class, flying = in_flight,
      corpse = corpse and corpse.name}
  end
  local function version_pair(version, class)
    if not characters[version] then return end
    local jetpack = flying[version:upper()]
    add_version(version, class)
    if jetpack then add_version(jetpack, class, true) end
    return {character = version, jetpack = jetpack}
  end

  local entry = version_pair(name, classes and "balanced" or nil)
  entry.loc_name = minime.loc_name(prototype)
  if classes then
    entry.bobclasses = {balanced = {character = name, jetpack = entry.jetpack}}
    for class, entity in pairs(classes) do
      -- Exactly the name produced by 2-bob_classes, not a Lua pattern. In
      -- particular "builder-2" must not be assigned to "builder".
      local version = name == "character" and entity or name.."-"..entity
      entry.bobclasses[class] = version_pair(version, class)
    end
  end
  list[name] = entry
end

function registry.make_character_list()
  local characters = prototypes.get_entity_filtered({{filter = "type", type = "character"}})
  local classes, flying = class_names(), variants(characters)
  local list, index = {}, {}
  local function add(name) add_skin(list, index, name, characters, flying, classes) end
  add("character")
  for name in pairs(characters) do
    local upper = name:upper()
    if upper:find(minime.pattern, 1, true) and not excluded(upper) then add(name) end
  end
  for name in pairs(mod.mod_registered_characters or minime.EMPTY_TAB) do
    if characters[name] then add(name) else mod.mod_registered_characters[name] = nil end
  end
  if script.active_mods.CharSelect then
    local settings = prototypes.get_mod_setting_filtered({{filter = "mod", mod = "CharSelect"},
      {filter = "setting-type", type = "runtime-per-user", mode = "and"}})
    local selected = settings["Selected-Character"]
    if selected then for _, name in ipairs(selected.allowed_values or minime.EMPTY_TAB) do add(name) end end
  end
  mod.minime_characters, mod.minime_character_properties = list, index
end

local function remove_player_entry(data, name)
  if data.last_character == name then data.flying = nil end
  if data.available_characters then
    if data.available_characters[name] == false then
      data.hidden_characters = math.max(0, (data.hidden_characters or 0) - 1)
    end
    data.available_characters[name] = nil
  end
  local pending = data.available_pending_changes
  if pending then
    pending[name] = nil
    if not next(pending) then data.available_pending_changes = nil end
  end
end

function registry.update_character_list(options)
  local previous = mod.minime_characters
  registry.make_character_list()
  local current = mod.minime_characters
  for name, old in pairs(previous or minime.EMPTY_TAB) do
    if not current[name] then
      for _, data in pairs(mod.player_data) do remove_player_entry(data, name) end
    elseif old.preview and minime_surfaces.preview_rooms.current(name) == old.preview then
      current[name].preview = old.preview
    end
  end
  for name, room in pairs(storage.minime_preview_rooms or minime.EMPTY_TAB) do
    if not current[name] and ((previous and previous[name]) or not prototypes.entity[name]) then
      if room.surface and room.surface.valid then minime_surfaces.delete_surface(room.surface, name)
      else storage.minime_preview_rooms[name] = nil end
    end
  end
  if minime.character_selector and not (options and options.defer_pages) then
    for _, player in pairs(game.connected_players) do
      if mod.player_data[player.index] then minime_player.refresh_selector(player) end
    end
  end
end

-- A remote call may precede our own on_init. Validate the entire batch before
-- modifying either the queue or the current list. Removing a GUI registration
-- does not constitute permission to delete the corresponding surface.
function registry.register(input, enable)
  if type(input) == "string" then input = {input} end
  if type(input) ~= "table" then minime.arg_err(input, "имя персонажа или список имён") end
  local names = {}
  for _, name in pairs(input) do
    if type(name) ~= "string" then minime.arg_err(name, "имя персонажа") end
    if enable then
      local prototype = prototypes.entity[name]
      if not prototype or prototype.type ~= "character" or name == minime.dummy_character_name then
        minime.arg_err(name, "имя персонажа")
      end
    end
    names[name] = true
  end
  if mod.minime_uninstalled or not next(names) then return end
  local queued = mod.mod_registered_characters or {}
  mod.mod_registered_characters = queued
  local list, index = mod.minime_characters, mod.minime_character_properties
  local changed, characters, flying, classes
  for name in pairs(names) do
    queued[name] = enable or nil
    if list and index then
      if enable and not list[name] then
        if not characters then
          characters = prototypes.get_entity_filtered({{filter = "type", type = "character"}})
          flying, classes = variants(characters), class_names()
        end
        add_skin(list, index, name, characters, flying, classes)
        changed = true
      elseif not enable and list[name] then
        list[name] = nil
        for _, data in pairs(mod.player_data) do remove_player_entry(data, name) end
        minime_surfaces.preview_rooms.clear(name)
        changed = true
      end
    end
  end
  if changed and not enable then
    for version, data in pairs(index) do if names[data.base_name] then index[version] = nil end end
  end
  if changed and minime.character_selector then
    for _, player in pairs(game.connected_players) do
      if mod.player_data[player.index] then minime_player.refresh_selector(player) end
    end
  end
end

function registry.get_character_basename(value)
  local name
  if type(value) == "userdata" and value.valid and value.object_name == "LuaEntity" then
    if value.type ~= "character" then return end
    name = value.name
  else
    local player = minime.ascertain_player(value)
    if player then
      local data = mod.player_data and mod.player_data[player.index]
      local detached = data and data.detached_character
      name = data and data.last_character
      if not name or name == "" then
        local body = player.character or detached
        name = body and body.valid and body.name
      end
    elseif type(value) == "string" then name = value end
  end
  local info = mod.minime_character_properties and mod.minime_character_properties[name]
  return info and info.base_name
end

function registry.pick_character_version(value)
  local player = minime.ascertain_player(value)
  local data = player and mod.player_data and mod.player_data[player.index]
  local versions = data and mod.minime_characters and mod.minime_characters[data.last_character]
  if versions and data.bob_class and data.bob_class ~= "balanced" then
    versions = versions.bobclasses and versions.bobclasses[data.bob_class]
  end
  return versions and (data.flying and versions.jetpack or versions.character)
end

function registry.initialize_character_preview(name, flags)
  local skin = mod.minime_characters[name]
  if not skin then return end
  local room, created = minime_surfaces.preview_rooms.acquire(name, minime.preview_surface_name_prefix,
    minime_surfaces.create_surface, flags)
  skin.preview = room
  if not created then minime_surfaces.blacklist_surface(room.surface.name) end
  return room
end

-- Bonus values are quality dependent. Read the actual armor stack at change
-- time instead of retaining the product of all armor and quality prototypes.
function registry.make_armor_list()
  mod.minime_armor_prototypes = nil
end

return registry
