local util = require("util")
local libs = "__Pi-C_lib__.libs."
-- Startup values are published only after the settings stage.
local is_settings_stage = data and not settings

-- Kept for library modules that use the import trace independently of mod logging.
PClib_must_log = false
function PClib_log(msg)
  if PClib_must_log then log(msg) end
end

local function string_argument(name, value, required)
  if value == nil and not required then return end
  if type(value) ~= "string" or value == "" then
    error(string.format("Аргумент '%s' должен быть непустой строкой!", name))
  end
  return value
end

return function(mod_args)
  if type(mod_args) ~= "table" then error("Аргументы не заданы!") end
  local prefix = string_argument("mod_shortname", mod_args.mod_shortname, true)
  local name = mod_args.mod_name
  if name == nil and script then name = script.mod_name end
  string_argument("mod_name", name, true)
  for _, key in ipairs({"debug_log_setting", "debug_game_setting",
                          "debug_log_setting_type", "debug_game_setting_type"}) do
    string_argument(key, mod_args[key])
  end

  local include = not is_settings_stage and mod_args.include
  if type(include) == "string" then include = {include} end
  if include and type(include) ~= "table" then
    error("Ожидалось имя файла или массив имён файлов!")
  end

  local common = {modName = name, modRoot = "__"..name.."__", EMPTY_TAB = {}, quote = '"'}
  -- The global is part of the public interface; closures use this instance directly.
  _ENV[prefix] = common

  function common.enquote(text)
    if text == nil then text = ""
    elseif type(text) ~= "string" then text = serpent.line(text, {nocode = true}) end
    return '"'..text..'"'
  end

  function common.check_mods(mod_name)
    return (mods and mods[mod_name]) or (script and script.active_mods[mod_name])
  end

  function common.import_from_file(target, file)
    if type(target) == "string" and file == nil then file, target = target, common end
    if target == nil then target = common end
    if type(target) ~= "table" then
      error("Не указана таблица, в которую следует включить данные!")
    end
    string_argument("file_name", file, true)
    local imported = require(file)
    local own_factory = type(imported) == "function" and file:sub(1, #libs) == libs
    if own_factory then
      imported = imported(mod_args, common)
    else
      if type(imported) == "function" then imported = imported(mod_args) end
      -- Copy a cached module as one graph, not once for every exported field.
      imported = util.table.deepcopy(imported)
    end
    if type(imported) ~= "table" then error("Библиотека не вернула таблицу: "..file) end
    for key, value in pairs(imported) do target[key] = value end
    if PClib_must_log then PClib_log("Imported "..file..": "..serpent.block(imported, {nocode = true})) end
  end

  -- Optional libraries also use assert, arg_err and the tracing interface, even
  -- when the caller uses script.mod_name instead of supplying mod_name.
  common.import_from_file(libs.."assertions")

  function common.swap_args(a, b, condition)
    if condition then return b, a end
    return a, b
  end

  function common.get_setting_value(setting)
    return setting and setting.value
  end

  local function setting_value(group, key)
    if key == nil then return nil end
    common.assert(key, "string", "имя настройки")
    return group and common.get_setting_value(group[key])
  end

  function common.get_startup_setting(key)
    return setting_value(settings and settings.startup, key)
  end

  if script then
    function common.get_global_setting(key)
      return setting_value(settings.global, key)
    end

    function common.remote_call(interface, func, ...)
      common.assert(interface, "string")
      common.assert(func, "string")
      local methods = remote.interfaces[interface]
      if not (methods and methods[func]) then
        if common.is_debug then
          common.writeDebug("Удалённый объект %s не существует!", {
            methods and "функция "..common.enquote(func) or "интерфейс "..common.enquote(interface)
          })
        end
        return
      end
      -- Forward the complete argument/result lists, including nils and zero returns.
      if not common.is_debug then return remote.call(interface, func, ...) end
      common.writeDebug("Вызов функции %s интерфейса %s!", {func, interface})
      local result = table.pack(remote.call(interface, func, ...))
      common.show("Возвращено удалённым вызовом", result)
      return table.unpack(result, 1, result.n)
    end
  end

  for _, filename in pairs(include or common.EMPTY_TAB) do
    local key = string_argument("include", filename, true):gsub("%.lua$", "")
    if key == "" then error("Не указано имя библиотеки!") end
    -- Some modules pull in dependencies ahead of their entry in include.
    if not common[key] then
      common[key] = {}
      common.import_from_file(common[key], libs..key)
    end
  end
  return common
end
