local util = require("util")
local make_debugging = require("__Pi-C_lib__.libs.debugging")
local color_keys = {r = true, g = true, b = true, a = true, true, true, true, true}
local hex_lengths = {[1] = true, [2] = true, [3] = true, [4] = true, [6] = true, [8] = true}

-- Do not put assertions on a shared module table: its closures and switches
-- belong to the particular caller of the library factory.
return function(args, common)
  common = common or _ENV[args.mod_shortname]
  local api = make_debugging(args, common)

  function api.arg_err(value, expected)
    error(string.format("Неверный аргумент: %s. Ожидалось: %s.",
      api.argprint(value, true), expected or "допустимое значение"), 2)
  end

  function api.check_args(value, expected)
    if type(expected) ~= "string" then return false end
    local kind = type(value)
    if expected == kind then return true end
    expected = expected:lower()
    if expected == kind then return true end
    if kind == "userdata" then
      return value.object_name:lower() == expected
    elseif data and kind == "table" and type(value.type) == "string" then
      return value.type:lower() == expected
    end
    return false
  end

  function api.assert(value, expected, description)
    if expected == nil then expected = "nil" end
    if type(expected) == "string" then
      if api.check_args(value, expected) then return true end
      description = description or expected
    elseif type(expected) == "table" then
      local matched = false
      for _, kind in pairs(expected) do
        if type(kind) ~= "string" then api.arg_err(kind, "название типа") end
        if not matched then matched = api.check_args(value, kind) end
      end
      if matched then return true end
      description = description or serpent.line(expected, {nocode = true})
    else
      api.arg_err(expected, "nil, строка или массив строк")
    end
    api.arg_err(value, description)
  end

  function api.is_custom_table_empty(t)
    -- next and table_size cannot enumerate LuaCustomTable.
    for _ in pairs(t) do return false end
    return true
  end

  api.colors = {
    default  = {r = 1.000, g = 0.630, b = 0.259},
    red      = {r = 1.000, g = 0.166, b = 0.141},
    green    = {r = 0.173, g = 0.824, b = 0.250},
    blue     = {r = 0.343, g = 0.683, b = 1.000},
    orange   = {r = 1.000, g = 0.630, b = 0.259},
    yellow   = {r = 1.000, g = 0.828, b = 0.231},
    pink     = {r = 1.000, g = 0.520, b = 0.633},
    purple   = {r = 0.821, g = 0.440, b = 0.998},
    white    = {r = 0.900, g = 0.900, b = 0.900},
    black    = {r = 0.500, g = 0.500, b = 0.500},
    gray     = {r = 0.700, g = 0.700, b = 0.700},
    brown    = {r = 0.757, g = 0.522, b = 0.371},
    cyan     = {r = 0.335, g = 0.918, b = 0.866},
    acid     = {r = 0.708, g = 0.996, b = 0.134},
    no_color = {r = 0, g = 0, b = 0, a = 0.5},
  }

  local function channels(color)
    local kind = type(color)
    if kind == "string" then
      local named = api.colors[color]
      if named then
        color = named
      else
        local hex = color:match("^#?(%x+)$")
        if not hex or not hex_lengths[#hex] then return end
        color = util.color(hex)
      end
    elseif color == nil then
      return
    elseif kind ~= "table" then
      api.arg_err(color, "цвет, строка или nil")
    end
    for k, v in pairs(color) do
      if not color_keys[k] or type(v) ~= "number" or not (v >= 0 and v <= 255) then return end
    end
    local r, g, b = color.r or color[1] or 0, color.g or color[2] or 0, color.b or color[3] or 0
    local a = color.a or color[4]
    if r > 1 or g > 1 or b > 1 or (a and a > 1) then
      return r / 255, g / 255, b / 255, (a or 255) / 255
    end
    return r, g, b, a or 1
  end

  function api.ascertain_color(color)
    local r, g, b, a = channels(color)
    if r then return {r = r, g = g, b = b, a = a} end
  end

  function api.compare_colors(first, second)
    local r, g, b, a = channels(first)
    local r2, g2, b2, a2 = channels(second)
    return r ~= nil and r == r2 and g == g2 and b == b2 and a == a2
  end

  if script then
    local function object(value, kind, class, alternate)
      if kind ~= "userdata" then return end
      local name = value.object_name
      if (name == class or (alternate and name == alternate)) and value.valid then return value end
    end

    -- Keep game lookups inside the callback: game is not available on import.
    local function by_index_or_name(class, lookup)
      return function(value)
        local kind = type(value)
        if kind == "string" or (kind == "number" and value >= 0 and value <= 4294967295 and value % 1 == 0) then
          return lookup(value)
        end
        return object(value, kind, class)
      end
    end

    api.ascertain_player = by_index_or_name("LuaPlayer", function(key) return game.get_player(key) end)
    api.ascertain_force = by_index_or_name("LuaForce", function(key) return game.forces[key] end)
    api.ascertain_surface = by_index_or_name("LuaSurface", function(key) return game.get_surface(key) end)

    function api.ascertain_technology(value)
      local kind = type(value)
      if kind == "string" then return prototypes.technology[value] end
      -- The historical `a or b` returns one value, even on a miss.
      return (object(value, kind, "LuaTechnology", "LuaTechnologyPrototype"))
    end

    function api.ascertain_itemstack(stack)
      local kind = type(stack)
      if kind == "userdata" then
        api.assert(stack, "LuaItemStack", "стек предметов")
        return object(stack, kind, "LuaItemStack")
      end
      api.assert(stack, {"table", "string"}, "стек предметов или имя")
      local by_name = kind == "string"
      local name = by_name and stack or stack.name
      local proto = name and prototypes.item[name]
      if not proto then return end
      -- A bare name denotes a full stack. An omitted SimpleItemStack.count is one.
      local result = by_name and {name = name, count = proto.stack_size} or table.deepcopy(stack)
      result.count = result.count or 1
      if result.quality == nil then result.quality = prototypes.quality.normal.name end
      return result
    end
    api.ascertain_item_stack = api.ascertain_itemstack

    function api.ascertain_rendering(value)
      local kind = type(value)
      if kind == "number" then return rendering.get_object_by_id(value) end
      return object(value, kind, "LuaRenderObject")
    end

    function api.ascertain_quality(value)
      local kind = type(value)
      if kind == "string" then return prototypes.quality[value] end
      return object(value, kind, "LuaQualityPrototype")
    end

    function api.is_same_quality(a, b, ...)
      local quality = api.ascertain_quality(a)
      if not quality then api.arg_err(a, "имя качества или прототип") end
      api.assert(b, {"LuaQualityPrototype", "string"}, "имя качества или прототип")
      if quality ~= api.ascertain_quality(b) then return false end
      for i = 1, select("#", ...) do
        if quality ~= api.ascertain_quality(select(i, ...)) then return false end
      end
      return true
    end

    function api.is_same_signal_id(a, b)
      api.assert(a, "table", "таблица с данными сигнала")
      api.assert(b, "table", "таблица с данными сигнала")
      if a.name ~= b.name or (a.type or "item") ~= (b.type or "item") then return false end
      -- SignalID defaults to item/normal. Equal levels do not imply equal qualities.
      local default = prototypes.quality.normal
      return api.is_same_quality(a.quality or default, b.quality or default)
    end
  end

  -- Preserve the sign of textual and numeric negative zero.
  local function negative_zero(value)
    if type(value) == "string" then return value:match("^%s*%-") ~= nil end
    return 1 / value < 0
  end

  function api.is_negative_number(value)
    local n = tonumber(value)
    return n ~= nil and (n < 0 or (n == 0 and negative_zero(value)))
  end

  function api.is_positive_number(value)
    local n = tonumber(value)
    return n ~= nil and (n > 0 or (n == 0 and not negative_zero(value)))
  end

  function api.position_components(position)
    if type(position) ~= "table" or table_size(position) ~= 2 then
      api.arg_err(position, "координаты x и y")
    end
    local x, y = position.x or position[1], position.y or position[2]
    if type(x) ~= "number" then api.arg_err(x, "координата x") end
    if type(y) ~= "number" then api.arg_err(y, "координата y") end
    return x, y
  end

  function api.normalize_position(position)
    local x, y = api.position_components(position)
    return {x = x, y = y}
  end

  function api.is_same_position(a, b)
    local x, y = api.position_components(a)
    local x2, y2 = api.position_components(b)
    return x == x2 and y == y2
  end

  function api.get_chunk_pos(position)
    local x, y = api.position_components(position)
    return {x = math.floor(x / 32), y = math.floor(y / 32)}
  end

  function api.check_version(mod_name, operator, need_version)
    local have_version = common.check_mods(mod_name) or api.arg_err(mod_name, "имя мода")
    local order = helpers.compare_versions(have_version, need_version)
    if operator == "=" or operator == "==" then return order == 0 end
    if operator == "!=" or operator == "~=" then return order ~= 0 end
    if operator == ">" then return order > 0 end
    if operator == ">=" then return order >= 0 end
    if operator == "<" then return order < 0 end
    if operator == "<=" then return order <= 0 end
    api.arg_err(operator, "оператор сравнения")
  end

  function api.prefixed(text, prefix)
    api.assert(text, "string")
    api.assert(prefix, "string")
    return text:sub(1, #prefix) == prefix
  end

  function api.number_from_string(text, pattern)
    api.assert(text, "string", "строка, содержащая число")
    api.assert(pattern, "string", "шаблон поиска")
    local first = text:match(pattern)
    return tonumber(first)
  end

  function api.states_differ(a, b)
    if a ~= nil then api.assert(a, "boolean", "логическое значение или nil") end
    if b ~= nil then api.assert(b, "boolean", "логическое значение или nil") end
    return (not a) ~= (not b)
  end

  function api.table_contains(t, value)
    local nested = type(value) == "table"
    for k, v in pairs(t or common.EMPTY_TAB) do
      if v == value or (nested and type(v) == "table" and util.table.compare(v, value)) then
        return k
      end
    end
  end

  function api.array_to_lookup(t)
    local lookup = {}
    for _, v in pairs(t or common.EMPTY_TAB) do lookup[v] = true end
    return lookup
  end

  function api.array_to_table(t)
    local inverse = {}
    for k, v in pairs(t or common.EMPTY_TAB) do inverse[v] = k end
    return inverse
  end

  function api.loc_name(entity)
    return entity and entity.valid and (entity.localised_name or entity.name) or "nil"
  end

  return api
end
