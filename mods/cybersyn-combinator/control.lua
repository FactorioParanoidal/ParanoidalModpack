local constants = require "scripts.constants"
local config = require "scripts.config"
local log = require("scripts.logger").control
local cc_gui = require "scripts.gui"
local cc_remote = require "scripts.remote"
local CybersynCombinator = require "scripts.combinator"

local function init_cs_default(name)
  if not settings.global[name] then return end
  local num = tonumber(settings.global[name].value)
  if not num then return end
  config.cs_signals[name].default = num
  log:debug("Параметру ", name, " назначено значение по умолчанию ", num)
end

init_cs_default(constants.SETTINGS.CS_REQUEST_THRESHOLD)
init_cs_default(constants.SETTINGS.CS_FLUID_REQUEST_THRESHOLD)
init_cs_default(constants.SETTINGS.CS_PRIORITY)
init_cs_default(constants.SETTINGS.CS_LOCKED_SLOTS)
init_cs_default(constants.SETTINGS.CS_RESERVED_FLUID_CAPACITY)

local function sort_all_combinators()
  log:info("Сортировка всех станционных контроллеров диспетчерской сети поездов")
  ---@type EntitySearchFilters
  local filter = {
    name = constants.ENTITY_NAME
  }
  for surface_name, surface in pairs(game.surfaces) do
    log:info("Обработка поверхности ", surface_name)
    local entities = surface.find_entities_filtered(filter)
    for _, entity in pairs(entities) do
      if entity.valid then
        log:debug("Сортировка контроллера ", entity.unit_number)
        local combinator = CybersynCombinator:new(entity, false)
        combinator:sort_signals()
      end
    end
    log:info("Завершена обработка поверхности ", surface_name)
  end
  log:info("Сортировка контроллеров завершена")
end

script.on_configuration_changed(function(data)
  -- local previous_is_old_map = data.old_version and data.old_version:match("^1%.")
  -- local current_is_new_map = data.new_version and data.new_version:match("^[^01]%.")
  local cc_changes = data.mod_changes[constants.MOD_NAME]
  -- local cc_old_ver_pre2 = cc_changes and cc_changes.old_version and (cc_changes.old_version:match("^[01]%.") or cc_changes.old_version == "2.0.0")
  -- local cc_new_ver_post2 = cc_changes and cc_changes.new_version and cc_changes.new_version:match("^[^01]%.")
  -- if (previous_is_old_map and current_is_new_map) or (cc_old_ver_pre2 and cc_new_ver_post2) then
  --   log:info("Map or mod version upgraded from old v0 or v1 (or v2.0.0), sorting combinators")
  --   sort_all_combinators()
  -- end
  if not cc_changes then return end
  for player_index, player in pairs(game.players) do
    if player.gui.screen[cc_gui.WINDOW_ID] then
      cc_gui:close(player_index, true)
    end
  end
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  local name = event.setting
  local tbl = config.cs_signals[name]
  if not tbl then return end
  local num = tonumber(settings.global[name].value)
  if not num then return end
  tbl.default = num
  log:debug("значение по умолчанию для ", name, " изменено на ", num)
end)

local entity_event_filters = {
  { filter = "type", type = "constant-combinator" },
  { filter = "name", name = constants.ENTITY_NAME, mode = "and" },
  { filter = "ghost_type", type = "constant-combinator", mode = "or" },
  { filter = "ghost_name", name = constants.ENTITY_NAME, mode = "and" }
}

local function retire_combinator(event)
  local entity = event.entity
  if not entity or not entity.valid then return end
  local unit_number = entity.unit_number
  if not unit_number then return end
  if storage.combinator_sections then storage.combinator_sections[unit_number] = nil end
  cc_gui:on_entity_destroyed(unit_number)
end

script.on_event(defines.events.on_player_mined_entity, retire_combinator, entity_event_filters)
script.on_event(defines.events.on_robot_mined_entity, retire_combinator, entity_event_filters)
script.on_event(defines.events.script_raised_destroy, retire_combinator, entity_event_filters)
script.on_event(defines.events.on_entity_died, retire_combinator, entity_event_filters)

script.on_event(defines.events.on_built_entity, function(event)
  local player = game.get_player(event.player_index)
  local entity = event.entity
  cc_gui:on_entity_built(entity)
  if not player or not entity then return end
  local pname = player.name
  log:debug(entity.name, "[", entity.unit_number, "] построен игроком ", pname)
  local disable = settings.get_player_settings(player)[constants.SETTINGS.DISABLE_BUILT].value
  local combinator = CybersynCombinator:new(entity, true)
  if combinator:get_item_section_count() == 0 then
    combinator:add_item_section()
  end
  if not disable then return end
  combinator:disable()
  log:debug(entity.name, "[", entity.unit_number, "] отключён индивидуальной настройкой игрока")
end, entity_event_filters)

--- @param event EventData.script_raised_built|EventData.script_raised_revive
local function on_script_raised_built_or_revive(event)
  local entity = event.entity
  if not entity then return end
  cc_gui:on_entity_built(entity)
  local player = entity.last_user
  local disable = false
  if player then
    log:debug("Найден соответствующий игрок в событии script_raised_built_or_revive")
    disable = settings.get_player_settings(player)[constants.SETTINGS.DISABLE_BUILT].value == true
  else
    disable = settings.global[constants.SETTINGS.DISABLE_NONPLAYER_BUILT].value == true
  end
  local combinator = CybersynCombinator:new(entity, true)
  if combinator:get_item_section_count() == 0 then
    combinator:add_item_section()
  end
  if not disable then return end
  combinator:disable()
  log:debug(entity.name, "[", entity.unit_number, "] отключён индивидуальной или глобальной настройкой")
end

script.on_event(defines.events.script_raised_built, on_script_raised_built_or_revive, entity_event_filters)
script.on_event(defines.events.script_raised_revive, on_script_raised_built_or_revive, entity_event_filters)

script.on_event(defines.events.on_robot_built_entity, function(event)
  local entity = event.entity
  if not entity then return end
  cc_gui:on_entity_built(entity)
  local robot = event.robot
  local player = entity.last_user or robot.last_user
  local disable = false
  if player then
    log:debug("Найден соответствующий игрок в событии robot_built_entity")
    disable = settings.get_player_settings(player)[constants.SETTINGS.DISABLE_BUILT].value == true
  else
    disable = settings.global[constants.SETTINGS.DISABLE_NONPLAYER_BUILT].value == true
  end
  local combinator = CybersynCombinator:new(entity, true)
  if combinator:get_item_section_count() == 0 then
    combinator:add_item_section()
  end
  if not disable then return end
  combinator:disable()
  log:debug(entity.name, "[", entity.unit_number, "] отключён индивидуальной или глобальной настройкой")
end, entity_event_filters)

---@param source LuaEntity
---@param dest LuaEntity
local function on_cc_pasted(source, dest)
  local source_name = source.name == "entity-ghost" and source.ghost_name or source.name
  local dest_name = dest.name == "entity-ghost" and dest.ghost_name or dest.name
  local needs_sort = source_name ~= dest_name
  -- A paste can change the section's content without retiring its Lua handle.
  -- Drop the old destination roles before opening/using the pasted settings.
  CybersynCombinator:new(dest, needs_sort, source_name == dest_name and source or nil)
end

---@param player_index integer
---@param source LuaEntity
---@param dest LuaEntity
local function on_am_pasted(player_index, source, dest)
  local speed = source.crafting_speed
  local recipe, quality = source.get_recipe()
  local combinator = CybersynCombinator:new(dest, false)
  combinator:remove_item_sections()
  if not recipe then return end
  local negative = settings.get_player_settings(player_index)[constants.SETTINGS.NEGATIVE_SIGNALS].value == true
  local quality_name = quality and quality.name or "normal"
  local crafting_time = recipe.energy
  local craft_count = 30 / (crafting_time / speed)
  local section = combinator:add_item_section()
  if not section then return end
  for i, ingredient in pairs(recipe.ingredients) do
    local count = math.ceil(ingredient.amount * craft_count)
    local ingredient_quality = ingredient.type == "fluid" and "normal" or quality_name
    if negative then count = count * -1 end
    ---@type Signal
    local signal = { count = count, signal = { type = ingredient.type, name = ingredient.name, quality = ingredient_quality } }
    combinator:set_item_slot(section.index, i, signal)
  end
end

script.on_event(defines.events.on_entity_settings_pasted, function(event)
  local src = event.source
  if not src or not src.valid then return end
  local dest = event.destination
  if not dest or not dest.valid then return end
  if src.unit_number == dest.unit_number then return end
  local dest_type = dest.name == "entity-ghost" and dest.ghost_type or dest.type
  if dest_type ~= "constant-combinator" then return end
  local dest_name = dest.name == "entity-ghost" and dest.ghost_name or dest.name
  if dest_name ~= constants.ENTITY_NAME then return end
  if not src or not src.valid then return end
  local src_type = src.name == "entity-ghost" and src.ghost_type or src.type
  local src_name = src.name == "entity-ghost" and src.ghost_name or src.name
  log:debug("Копирование из ", src_name, " (", src_type, ") [", src.unit_number, "] to ", dest.unit_number)
  if src_type == "constant-combinator" then
    local unit = dest.unit_number
    if unit and storage.combinator_sections then storage.combinator_sections[unit] = nil end
    on_cc_pasted(src, dest)
  elseif src_type == "assembling-machine" then
    on_am_pasted(event.player_index, src, dest)
  else
    return
  end
  cc_gui:on_entity_destroyed(dest.unit_number) -- Discard drafts made against the pre-paste layout.
end)

script.on_event(defines.events.on_player_removed, function(event)
  if storage.player_data then storage.player_data[event.player_index] = nil end
end)

local function sort_combinator(command)
  if not cc_remote.command_has_player(command) then return end
  local player = game.get_player(command.player_index)
  if not player then return end
  local entity = player.selected
  if not entity or not entity.valid then return end
  if entity.name ~= constants.ENTITY_NAME then return end
  local combinator = CybersynCombinator:new(entity, false)
  combinator:sort_signals()
end

commands.add_command("cc_sort", { "cybersyn-combinator-commands.sort" }, sort_combinator)
commands.add_command("cc_sort_all", { "cybersyn-combinator-commands.sort-all" }, sort_all_combinators)

cc_gui:register()
cc_remote:register()
