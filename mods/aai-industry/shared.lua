-- Stateless operations used by both public util entry points. Keep multiplier
-- maps per importer: compatibility extensions may add their own suffixes.
return function(api)
  api.char_to_multiplier = {m = 0.001, c = 0.01, d = 0.1, h = 100, k = 1e3, M = 1e6, G = 1e9, T = 1e12, P = 1e15}
  function api.string_to_number(value)
    if type(value) == "number" then return value end
    if type(value) ~= "string" then return end
    local digits, unit = value:match("^%s*([%+%-]?[%d%.]+[eE][%+%-]?%d+)%s*(.?)")
    if not digits then digits, unit = value:match("^%s*([%+%-]?[%d%.]+)%s*(.?)") end
    local number = tonumber(digits)
    if number then return number * (api.char_to_multiplier[unit] or 1) end
  end

  function api.replace(str, what, with)
    local pattern = what:gsub("([%(%)%.%+%-%*%?%[%]%^%$%%])", "%%%1")
    return str:gsub(pattern, (with:gsub("%%", "%%%%")))
  end

  local function walk(subject, seen, visit, files)
    if type(subject) ~= "table" or seen[subject] then return end
    seen[subject] = true
    if subject.filename or subject.filenames or subject.stripes then visit(subject) end
    local sheets = subject.filenames
    if files and type(sheets) == "table" and not seen[sheets] then
      seen[sheets] = true
      for i, name in ipairs(sheets) do sheets[i] = files(name) end
    end
    for key, child in pairs(subject) do
      -- Stripes contain file offsets, not independent sprite tint settings.
      if type(child) == "table" and (files or key ~= "stripes") then walk(child, seen, visit, files) end
    end
  end

  function api.replace_filenames_recursive(subject, what, with)
    local function replace(name) return api.replace(name, what, with) end
    walk(subject, {}, function(row)
      if type(row.filename) == "string" then row.filename = replace(row.filename) end
    end, replace)
  end
  function api.tint_recursive(subject, tint)
    walk(subject, {}, function(row) row.tint = table.deepcopy(tint) end)
  end
end
