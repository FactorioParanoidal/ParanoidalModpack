-- Only the issued names belong in storage. Local tables can be rebuilt from
-- the read-only modules and map settings without consuming random numbers.
local sets = require("sets")
local types = {"train-stop", "locomotive", "lab", "radar", "roboport"}
local supported, lists, eligible = {}, {}, {}
for _, kind in ipairs(types) do supported[kind], lists[kind] = true, {} end

-- The large uniform sets can use the array length directly. Other sets
-- still discover weights independently for each entity type.
local function compile(rows, pools, uniform)
  if uniform then return {rows = rows, total = #rows, pools = pools} end
  local cumulative, total = nil, 0
  for i, entry in ipairs(rows) do
    local weight = type(entry) == "table" and entry[2] or 1
    if weight ~= 1 and not cumulative then
      cumulative = {}
      for j = 1, i - 1 do cumulative[j] = j end
    end
    total = total + weight
    if cumulative then cumulative[i] = total end
  end
  return {rows = rows, cumulative = cumulative, total = total, pools = pools}
end
for _, set in ipairs(sets) do
  local source = set.module and require(set.module)
  local setting = "runames-set-" .. set.id
  for _, kind in ipairs(types) do
    local rows = source and source[kind]
    if set.backer or (rows and #rows > 0) then
      local list = set.backer and {backer = true} or compile(rows, source.pools, set.uniform)
      list.setting = setting
      local group = lists[kind]
      group[#group + 1] = list
    end
  end
end

local upper = {}
do
  local chars = {}
  for letter in ("АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ"):gmatch("[\192-\255][\128-\191]*") do chars[#chars + 1] = letter end
  local i = 0
  for letter in ("абвгдеёжзийклмнопрстуфхцчшщъыьэюя"):gmatch("[\192-\255][\128-\191]*") do
    i = i + 1
    upper[letter] = chars[i]
  end
end
local function capitalize(word)
  local first = word:match("^[\192-\255][\128-\191]*") or word:sub(1, 1)
  return (upper[first] or first:upper()) .. word:sub(#first + 1)
end
local function expand(text, pools)
  if not text:find("{", 1, true) then return text end
  -- Pool substitutions precede numeric ranges, including ranges in words.
  text = text:gsub("{@(%^?)([%w_]+)}", function(caret, key)
    local pool = pools[key]
    local word = pool[math.random(#pool)]
    return caret == "" and word or capitalize(word)
  end)
  text = text:gsub("{(%d+)%-(%d+)}", function(low, high)
    local value = math.random(tonumber(low), tonumber(high))
    if #low > 1 and low:sub(1, 1) == "0" then return string.format("%0" .. #low .. "d", value) end
    return tostring(value)
  end)
  return text
end

local backers, lookup
local function names()
  if not backers then backers = game.backer_names end
  return backers
end
local function candidates(kind)
  if eligible[kind] then return eligible[kind] end
  local result = {}
  for _, list in ipairs(lists[kind]) do
    local option = settings.global[list.setting]
    if option and option.value and (not list.backer or #names() > 0) then result[#result + 1] = list end
  end
  eligible[kind] = result
  return result
end
local function roll(list)
  if list.backer then return names()[math.random(#names())] end
  local index = math.random(list.total)
  local sums = list.cumulative
  if sums then
    local low, high = 1, #sums
    while low < high do
      local middle = math.floor((low + high) / 2)
      if sums[middle] < index then low = middle + 1 else high = middle end
    end
    index = low
  end
  local entry = list.rows[index]
  return expand(type(entry) == "table" and entry[1] or entry, list.pools)
end
local M = {types = types, supported = supported}
function M.reset()
  eligible, backers, lookup = {}, nil, nil
end
function M.is_backer(name)
  if not lookup then
    lookup = {}
    for _, backer in pairs(names()) do lookup[backer] = true end
  end
  return lookup[name] == true
end
function M.pick(kind)
  if not supported[kind] then return end
  local choices = candidates(kind)
  if #choices == 0 then return end
  local name
  for _ = 1, 10 do
    name = roll(choices[math.random(#choices)])
    if not storage.used[name] then break end
  end
  return name
end
return M
