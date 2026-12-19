-- Iterate complete UTF-8 characters. Lua patterns inside a byte class would
-- interpret e.g. '-' as a range and could trim half a Cyrillic character.
local character = "[%z\1-\127\194-\244][\128-\191]*"
local function charset(chars)
  local set = {}
  for ch in chars:gmatch(character) do set[ch] = true end
  return set
end

return function(mod_args, common)
  common = common or _ENV[mod_args.mod_shortname]
  local strings = {}

  function strings.trim_chars(text, left, right)
    common.assert(text, "string", "строка для обрезки")
    common.assert(left, "string", "символы для обрезки слева")
    common.assert(right, {"string", "nil"}, "символы для обрезки справа или nil")
    local first, last = 1, #text
    local start_chars = charset(left)
    local end_chars = (right and right ~= left) and charset(right) or start_chars
    while first <= last do
      local ch = text:match("^"..character, first)
      if not start_chars[ch] then break end
      first = first + #ch
    end
    while last >= first do
      local start = last
      while start > first and text:byte(start) >= 128 and text:byte(start) < 192 do
        start = start - 1
      end
      if not end_chars[text:sub(start, last)] then break end
      last = start - 1
    end
    return text:sub(first, last)
  end

  function strings.add_to_msg(msg, parts)
    common.assert(msg, "table", "локализованное сообщение")
    common.assert(parts, {"table", "string"}, "строка или массив строк для добавления")
    if type(parts) == "string" then
      msg[#msg + 1] = parts
    else
      local length = #msg
      for i = 1, #parts do msg[length + i] = parts[i] end
    end
    return msg
  end

  return strings
end
