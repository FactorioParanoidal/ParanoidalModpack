local function inverse(values)
  local names = {}
  for name, id in pairs(values) do names[id] = name end
  return names
end

local bootstrap = {on_init = true, on_load = true, on_configuration_changed = true, on_nth_tick = true}
local function startup(key)
  local setting = key and settings and settings.startup[key]
  return setting and setting.value or false
end

local function noop() end
local function compact(value)
  return serpent.line(value, {nocode = true})
end

return function(mod_args, common)
  local prefix = mod_args.mod_shortname
  common = common or _ENV[prefix]
  local api = {}
  local log_key = mod_args.debug_log_setting
  api.debug_in_log = not not (common.check_mods("_debug") or (log_key and not settings) or startup(log_key))
  api.debug_in_game = not not (script and startup(mod_args.debug_game_setting))
  local permitted = api.debug_in_log or api.debug_in_game
  api.is_debug = permitted

  function api.set_debug_state(enabled)
    if type(enabled) ~= "boolean" then error("Ожидалось логическое значение!") end
    api.is_debug = permitted and enabled
    common.is_debug = api.is_debug
  end

  function api.get_debug_state() return api.is_debug end

  -- Public maps also drive event routing and GUI state when logging is disabled.
  if script then
    api.event_names = inverse(defines.events)
    for key in pairs(bootstrap) do api.event_names[key] = key end
    api.controller_names = inverse(defines.controllers)
    api.mouse_button_names = inverse(defines.mouse_button_type)
    api.entity_status = inverse(defines.entity_status)
    api.riding_state = {
      acceleration = inverse(defines.riding.acceleration),
      direction = inverse(defines.riding.direction),
    }
    api.gui_types = inverse(defines.gui_type)
    api.logistic_modes = inverse(defines.logistic_mode)
    api.logistic_section_types = inverse(defines.logistic_section_type)
  end

  function api.print_name_id(entity)
    if not (entity and entity.valid) then return "unknown entity (nil)" end
    local kind = entity.object_name
    local id = kind
    if kind == "LuaPlayer" or kind == "LuaForce" or kind == "LuaSurface" then
      id = entity.index
    elseif kind == "LuaEntity" then
      id = entity.type == "sticker" and "sticker" or entity.unit_number or kind
    end
    return string.format("%s (%s)", entity.name, id)
  end

  function api.print_name(entity)
    return entity and entity.valid and entity.name or "nil"
  end

  local function describe_object(obj)
    local kind = obj.object_name
    if not obj.valid then return kind.." (invalid)" end
    if kind == "LuaPlayer" or kind == "LuaForce" or kind == "LuaSurface" then
      return string.format("%s %s (%s)", kind, obj.index, common.enquote(obj.name))
    elseif kind == "LuaRecipe" or kind == "LuaTechnology" or kind == "LuaStyle" or kind:match("Prototype$") then
      return kind.." "..common.enquote(obj.name)
    elseif kind == "LuaEntity" then
      return string.format("%s %s (%s)", obj.type, common.enquote(obj.name), obj.unit_number)
    elseif kind == "LuaInventory" then
      local owner = obj.mod_owner and ("from mod "..common.enquote(obj.mod_owner))
        or obj.entity_owner or obj.equipment_owner or obj.player_owner
      return string.format("Inventory %s (%s, %s slots)", obj.name or obj.index or "-", owner or "unknown owner", #obj)
    elseif kind == "LuaItemStack" then
      if not obj.valid_for_read then return kind.." (empty)" end
      return string.format("%s %s (%s, %s)", kind, common.enquote(obj.name), obj.count, obj.quality.name)
    elseif kind == "LuaGuiElement" then
      return string.format("%s %s %s", kind, obj.type, common.enquote(obj.name))
    elseif kind == "LuaEquipmentGrid" then
      return string.format("%s %s (%s x %s)", kind, obj.unique_id, obj.width, obj.height)
    elseif kind == "LuaEquipment" then
      return string.format("%s %s (%s)", kind, obj.name, obj.type)
    elseif kind == "LuaLogisticNetwork" then
      return string.format("%s (%s providers, %s requesters, %s con-bots/%s log-bots)",
        kind, #obj.providers, #obj.requesters, obj.all_construction_robots, obj.all_logistic_robots)
    elseif kind == "LuaLogisticPoint" then
      local network = obj.logistic_network
      return string.format("%s %s (%s, %s of %s, %s sections, %s, %s)", kind,
        obj.logistic_member_index, network and network.valid and "network "..network.network_id or "no network",
        api.logistic_modes[obj.mode], api.argprint(obj.owner, true), obj.sections_count,
        obj.trash_not_requested and "autotrash" or "no autotrash", obj.enabled and "enabled" or "disabled")
    elseif kind == "LuaLogisticSection" then
      return string.format("%s %s of %s (%s, %s, %s filters, %s)", kind, obj.index, api.argprint(obj.owner, true),
        obj.group == "" and "no group" or "group "..common.enquote(obj.group), api.logistic_section_types[obj.type],
        obj.filters_count, obj.active and "active" or "not active")
    elseif kind == "LuaTrain" then
      local engines = obj.locomotives
      local count = #engines.front_movers + #engines.back_movers
      return string.format("%s %s (%s locomotives, %s wagons)", kind, obj.id, count, #obj.carriages - count)
    elseif kind == "LuaCustomChartTag" then
      return string.format('%s %s on "%s"', kind, obj.tag_number, obj.surface.name)
    elseif kind == "LuaRenderObject" then
      return string.format("%s %s %s", kind, obj.type, obj.id)
    elseif kind == "LuaTile" then
      return string.format('%s "%s" on "%s"', kind, obj.name, obj.surface.name)
    end
    return kind
  end

  -- Used by ordinary error reporting too. Do not serialize arbitrary tables or
  -- walk engine objects merely to prepare an argument for a disabled logger.
  function api.argprint(value, detailed)
    local t = type(value)
    if t == "string" then return common.enquote(value) end
    if t == "function" then return "function" end
    if t == "table" then
      if data and type(value.type) == "string" and value.name then
        return value.type.." "..common.enquote(value.name)
      end
      if not (api.is_debug or detailed) then return "table" end
      return compact(value)
    end
    if t == "userdata" then
      if not (api.is_debug or detailed) then return value.object_name end
      -- Some fields are only available for specific subtypes. Formatting an
      -- error must not obscure the error being reported.
      local ok, text = pcall(describe_object, value)
      return ok and text or value.object_name
    end
    return tostring(value)
  end

  if not permitted then
    api.writeDebug, api.show, api.writeDebugNewBlock = noop, noop, noop
    api.created_msg, api.readdata_msg, api.modified_msg = noop, noop, noop
    api.entered_file, api.entered_function, api.nothing_to_do = noop, noop, noop
    if script then api.entered_command, api.entered_event = noop, noop end
    return api
  end

  local function output(text)
    if api.debug_in_log then log(text) end
    if api.debug_in_game and game then game.print(text) end
  end

  function api.writeDebug(msg, values, print_line)
    if not api.is_debug then return end
    msg = tostring(msg)
    if values == nil and not msg:find("%%") then return output(msg) end
    if type(values) ~= "table" then values = {values} end
    local line = type(print_line) == "string" and print_line:lower()
    local render = (line == "l" or line == "line") and serpent.line or serpent.block
    local n = type(values.n) == "number" and values.n or #values
    local args = {}
    for i = 1, n do
      local value = values[i]
      if value == nil then value = "NIL"
      elseif value == "" then value = '""'
      elseif type(value) == "table" then value = render(value, {nocode = true})
      elseif type(value) == "userdata" then value = api.argprint(value) end
      args[i] = value
    end
    if n == 0 then args[1], n = "nil", 1 end
    local ok, text = pcall(string.format, msg, table.unpack(args, 1, n))
    output(ok and text or msg.." "..compact(values))
  end

  function api.show(desc, value, line)
    if not api.is_debug then return end
    local mode = type(line) == "string" and line:lower()
    if line ~= nil and mode ~= "l" and mode ~= "line" then
      value, line = {value, line}, nil
    end
    api.writeDebug("%s: %s", {tostring(desc), value, n = 2}, line)
  end

  function api.writeDebugNewBlock(msg, ...)
    if not (api.is_debug and msg) then return end
    output("")
    api.writeDebug(msg, ...)
  end

  function api.created_msg(obj)
    if api.is_debug then api.writeDebug("Создано %s.", {api.argprint(obj)}) end
  end

  function api.readdata_msg(data, list, name, list_name)
    if not api.is_debug then return end
    local found = data and not list and next(data) ~= nil
    if data and list then
      for _, key in pairs(list) do
        if data[key] and next(data[key]) then found = true; break end
      end
    end
    if found then
      api.writeDebug("Прочитаны данные для %s%s.", {name, list_name and " ("..list_name..")" or ""})
    else
      api.writeDebug("Данные для %s не прочитаны.", {name})
    end
  end

  function api.modified_msg(desc, proto, mode)
    if not api.is_debug then return end
    mode = type(mode) == "string" and mode or "Changed"
    local action = mode:lower()
    local preposition = action == "added" and "to" or action == "removed" and "from" or "of"
    api.writeDebug("Действие %s: свойство «%s» %s %s.", {mode, desc, preposition, api.argprint(proto)})
  end

  local file_sep, func_sep = string.rep("*", 100), string.rep("-", 100)
  local cmd_sep, event_sep = string.rep(":", 100), string.rep("=", 100)
  local function trace(info, sep, desc, name, args, leave, reason, omit_name)
    info = info or {}
    local parts = {}
    if type(args) == "table" then
      for key, value in pairs(args) do
        if not (omit_name and key == "name") then
          local prefix_text = type(key) == "number" and "" or tostring(key).." = "
          parts[#parts + 1] = prefix_text..api.argprint(value)
        end
      end
    end
    local text = (leave and "Выход: " or "Вход: ")..desc.." "..tostring(name or "NIL")
    if sep ~= file_sep then text = text.."("..table.concat(parts, ", ")..")" end
    if reason then
      text = text..(type(reason) == "string" and reason ~= "" and " досрочно: "..reason or " досрочно!")
    end
    if sep ~= file_sep then
      text = text..string.format("\n(%s: %s)", info.source, leave and info.currentline or info.linedefined)
    end
    output("\n"..sep.."\n"..text.."\n"..sep.."\n")
  end

  function api.entered_file(leave, reason)
    if not api.is_debug then return end
    local info = debug.getinfo(2)
    trace(info, file_sep, "файл", info and info.source, nil, leave, reason)
  end

  function api.entered_function(args, leave, reason)
    if not api.is_debug then return end
    if args and type(args) ~= "table" then reason, leave, args = reason or leave, true, nil end
    local info = debug.getinfo(2)
    trace(info, func_sep, "функция", info and info.name, args, leave, reason)
  end

  function api.nothing_to_do(sep)
    if not api.is_debug then return end
    local info = debug.getinfo(2) or {}
    sep = sep or func_sep
    api.writeDebug("\n%s\nНечего делать в %s\n(%s: %s)\n%s\n", {sep, info.name or "NIL", info.source, info.currentline, sep})
  end

  if not script then return api end

  function api.entered_command(args, leave, reason)
    if not api.is_debug then return end
    local name = args and (args.name or args[1])
    trace(debug.getinfo(2), cmd_sep, "функция команды", name, args, leave, reason, true)
  end

  function api.entered_event(event, leave, reason)
    if not api.is_debug then return end
    local name = event and (api.event_names[event.name] or event.input_name or event.name)
    trace(debug.getinfo(2), event_sep, "обработчик события", name or "unnamed event",
      event or {tick = game and game.tick}, leave, reason, true)
  end

  local mod_string = {"mod-name."..script.mod_name}
  local function reply(player, message)
    if player and player.valid then player.print(message) end
    log(message)
  end

  function api.command_err(player, msg)
    reply(common.ascertain_player(player), {"PiClib-command-errors.error", msg})
  end

  local function register(suffix, callback)
    local name = prefix.."-"..suffix
    if not commands.commands[name] then
      commands.add_command(name, {"PiClib-commands.command-"..suffix.."-help", name}, callback)
    end
  end

  register("show-active-events", function(command)
    local events = {}
    for id, name in pairs(api.event_names) do
      if not bootstrap[name] and script.get_event_handler(id) then
        events[#events + 1] = string.format("%s: %s", id, name)
      end
    end
    local player = common.ascertain_player(command.player_index)
    if #events > 0 then
      reply(player, {"PiClib-command-output.show-active-events", mod_string, serpent.block(events)})
    else
      reply(player, {"PiClib-command-output.show-active-events-no-events", mod_string})
    end
  end)

  register("is-event-active", function(command)
    local player = common.ascertain_player(command.player_index)
    local param = command.parameter
    if not param or param == "" then
      return api.command_err(player, {"PiClib-command-errors.is-event-active-no-args"})
    end
    local id = tonumber(param)
    if not id then
      for key, name in pairs(api.event_names) do
        if name == param then id = key; break end
      end
    end
    local name = id and api.event_names[id]
    if not name or bootstrap[name] then
      return api.command_err(player, {"PiClib-command-errors.is-event-active-invalid-event", param})
    end
    local state = script.get_event_handler(id) and "true" or "false"
    reply(player, {"PiClib-command-output.is-event-active-"..state, mod_string, name, id})
  end)
  return api
end
