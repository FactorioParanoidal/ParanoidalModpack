local constants = require "scripts.constants"
local config = require "scripts.config"
local log = require("scripts.logger").control
local cc_gui = require "scripts.gui"
local cc_remote = require "scripts.remote"
local CybersynCombinator = require "scripts.combinator"

local function read_default(name)
  local signal = config.cs_signals[name]
  local setting = signal and settings.global[name]
  local value = setting and tonumber(setting.value)
  if value then signal.default = value end
end
for name in pairs(config.cs_signals) do read_default(name) end

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  read_default(event.setting)
end)

script.on_configuration_changed(function(data)
  local roles = storage.combinator_sections
  if roles then
    for unit, sections in pairs(roles) do
      local cs, net = sections[CybersynCombinator.CYBERSYN_SECTION_ID], sections[CybersynCombinator.NETWORK_SECTION_ID]
      local section = (cs and cs.valid and cs) or (net and net.valid and net)
      local owner = section and section.owner
      if owner and owner.valid and owner.unit_number == unit then
        CybersynCombinator.watch(owner)
      else
        roles[unit] = nil
      end
    end
  end
  if not data.mod_changes[constants.MOD_NAME] then return end
  for index, player in pairs(game.players) do
    if player.gui.screen[cc_gui.WINDOW_ID] then cc_gui:close(index, true) end
  end
end)

local entity_event_filters = {
  { filter = "name", name = constants.ENTITY_NAME },
  { filter = "ghost_name", name = constants.ENTITY_NAME }
}

local function is_combinator(entity)
  return entity and entity.valid and (entity.name == constants.ENTITY_NAME or
    (entity.name == "entity-ghost" and entity.ghost_name == constants.ENTITY_NAME))
end

local function retire(unit)
  if not unit then return end
  if storage.combinator_sections then storage.combinator_sections[unit] = nil end
  if storage.combinator_watches then storage.combinator_watches[unit] = nil end
  cc_gui:on_entity_destroyed(unit)
end

local function removed(event)
  if is_combinator(event.entity) then retire(event.entity.unit_number) end
end

for _, event in ipairs({defines.events.on_player_mined_entity, defines.events.on_robot_mined_entity,
  defines.events.script_raised_destroy, defines.events.on_entity_died}) do
  script.on_event(event, removed, entity_event_filters)
end
script.on_event(defines.events.on_space_platform_mined_entity, removed, {{filter = "name", name = constants.ENTITY_NAME}})
script.on_event(defines.events.on_object_destroyed, function(event)
  if event.type ~= defines.target_type.entity then return end
  local watches = storage.combinator_watches
  if watches and watches[event.useful_id] == event.registration_number then retire(event.useful_id) end
end)

-- All builders share discovery, role assignment and the empty item section. A clone is a copy
-- of an existing configuration, not a fresh placement subject to the builder's disable preference.
local function built(event)
  local entity = event.entity
  if not is_combinator(entity) then return end
  cc_gui:on_entity_built(entity)
  local player = event.player_index and game.get_player(event.player_index) or entity.last_user
  if not player and event.robot and event.robot.valid then player = event.robot.last_user end
  local disable
  if player and player.valid then
    disable = settings.get_player_settings(player)[constants.SETTINGS.DISABLE_BUILT].value
  else
    disable = settings.global[constants.SETTINGS.DISABLE_NONPLAYER_BUILT].value
  end
  local combinator = CybersynCombinator:new(entity, true)
  if combinator:get_item_section_count() == 0 then combinator:add_item_section() end
  if disable then combinator:disable() end
end

for _, event in ipairs({defines.events.on_built_entity, defines.events.on_robot_built_entity,
  defines.events.script_raised_built, defines.events.script_raised_revive}) do
  script.on_event(event, built, entity_event_filters)
end
script.on_event(defines.events.on_space_platform_built_entity, built, {{filter = "name", name = constants.ENTITY_NAME}})
script.on_event(defines.events.on_entity_cloned, function(event)
  local dest, source = event.destination, event.source
  if not (is_combinator(dest) and is_combinator(source)) then return end
  cc_gui:on_entity_built(dest)
  CybersynCombinator:new(dest, false, source)
end, {{filter = "name", name = constants.ENTITY_NAME}})

-- Thirty seconds of input at the machine's current crafting speed. Sum repeated ingredients
-- before rounding. A missing recipe or a ghost with no live crafting speed is not an erase command.
local function recipe_signals(player, source)
  if source.type ~= "assembling-machine" then return end
  local recipe, quality = source.get_recipe()
  if not recipe or recipe.energy <= 0 then return end
  local speed = source.crafting_speed
  if not speed or speed <= 0 then return end
  local negative = settings.get_player_settings(player)[constants.SETTINGS.NEGATIVE_SIGNALS].value
  local items, by_type = {}, {item = {}, fluid = {}}
  for _, ingredient in ipairs(recipe.ingredients) do
    local kind = ingredient.type or "item"
    local index = by_type[kind]
    if not index or not ingredient.name or not ingredient.amount then return end
    local request = index[ingredient.name]
    if not request then
      request = {signal = {type = kind, name = ingredient.name,
        quality = kind == "fluid" and "normal" or (quality and quality.name or "normal")}, count = 0}
      index[ingredient.name], items[#items + 1] = request, request
    end
    request.count = request.count + ingredient.amount
  end
  for _, request in ipairs(items) do
    local count = math.ceil(request.count * 30 * speed / recipe.energy)
    if not (count > 0 and count <= constants.INT32_MAX) then return end
    request.count = negative and -count or count
  end
  if items[1] then return items end
end

script.on_event(defines.events.on_entity_settings_pasted, function(event)
  local src, dest = event.source, event.destination
  if not (src and src.valid and is_combinator(dest)) or src == dest then return end
  local kind = src.name == "entity-ghost" and src.ghost_type or src.type
  if kind == "constant-combinator" then
    local same = is_combinator(src)
    -- Paste may retain the destination handles while replacing their entire contents.
    if storage.combinator_sections then storage.combinator_sections[dest.unit_number] = nil end
    CybersynCombinator:new(dest, not same, same and src or nil)
  elseif kind == "assembling-machine" then
    local player = game.get_player(event.player_index)
    if not player or player.force ~= dest.force then return end
    local signals = recipe_signals(player, src)
    if not signals then player.print({"cybersyn-combinator-window.recipe-unavailable"}); return end
    local ok = CybersynCombinator:new(dest, false):replace_item_signals(signals)
    if not ok then player.print({"cybersyn-combinator-window.paste-failed"}) end
  else
    return
  end
  cc_gui:on_entity_destroyed(dest.unit_number)
end)

script.on_event(defines.events.on_player_removed, function(event)
  if storage.player_data then storage.player_data[event.player_index] = nil end
end)
script.on_event({defines.events.on_player_changed_force, defines.events.on_player_left_game}, function(event)
  if storage.player_data and storage.player_data[event.player_index] then cc_gui:close(event.player_index, true) end
end)

local function sort_one(entity)
  cc_gui:on_entity_destroyed(entity.unit_number)
  local combinator = CybersynCombinator:new(entity, false)
  combinator:sort_signals()
  if combinator:get_item_section_count() == 0 then combinator:add_item_section() end
end

commands.add_command("cc_sort", {"cybersyn-combinator-commands.sort"}, function(command)
  if not cc_remote.command_has_player(command) then return end
  local player = game.get_player(command.player_index)
  local entity = player and player.selected
  if entity and entity.valid and entity.name == constants.ENTITY_NAME and entity.force == player.force then sort_one(entity) end
end)

commands.add_command("cc_sort_all", {"cybersyn-combinator-commands.sort-all"}, function(command)
  local actor = command.player_index and game.get_player(command.player_index)
  if command.player_index and not actor then return end
  if actor and game.is_multiplayer() and not actor.admin then
    actor.print({"cybersyn-combinator-commands.admin-only"})
    return
  end
  -- Close open editors once, not once per entity on every surface.
  for index, data in pairs(storage.player_data or {}) do
    if data.state then cc_gui:close(index, true) end
  end
  for _, surface in pairs(game.surfaces) do
    for _, entity in pairs(surface.find_entities_filtered({name = constants.ENTITY_NAME})) do
      if entity.valid then
        local combinator = CybersynCombinator:new(entity, true)
        if combinator:get_item_section_count() == 0 then combinator:add_item_section() end
      end
    end
  end
  log:info("Сортировка комбинаторов заявок: ", actor and actor.name or "server")
end)

cc_gui:register()
cc_remote:register()
