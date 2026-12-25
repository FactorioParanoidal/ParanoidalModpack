-- The catalog and the runtime counters must accept the same entity names.
-- Only name lists survive registration; the temporary type index is released afterwards.
local M = {}
local groups

local function visible(name, prototype)
  -- Ranked HeroTurretRedux variants are hidden only to keep research tooltips short.
  return prototype and (not prototype.hidden or name:find('^hero%-turret%-%d+%-for%-'))
end

local function index(entities)
  local result = {}
  for name, prototype in pairs(entities) do
    if visible(name, prototype) then
      local kind = prototype.type
      local names = result[kind]
      if not names then names = {}; result[kind] = names end
      names[#names + 1] = name
    end
  end
  return result
end

-- WideChests encodes a one-tile-wide row differently from a warehouse or trash dump.
local function area(name)
  local w, h = name:match('(%d+)x(%d+)$')
  if w then return tonumber(w) * tonumber(h) end
  if name:find('^WideChests_wide%-') or name:find('^WideChests_high%-') then
    return tonumber(name:match('%-(%d+)$')) or 0
  end
  return 0
end

function M.names(entities, spec)
  local found, result = {}, {}
  local types = spec.types
  local function accept(name)
    if found[name] or (spec.exclude and name:find(spec.exclude)) then return end
    if spec.min_area and area(name) < spec.min_area then return end
    found[name] = true
    result[#result + 1] = name
  end
  for _, name in ipairs(spec.names or {}) do
    local prototype = entities[name]
    if visible(name, prototype) then
      if not types then accept(name) else
        for _, kind in ipairs(types) do
          if prototype.type == kind then accept(name); break end
        end
      end
    end
  end
  if spec.patterns then
    groups = groups or index(entities)
    local function collect(names)
      if not names then return end
      for _, name in ipairs(names) do
        for _, pattern in ipairs(spec.patterns) do
          if name:find(pattern) then accept(name); break end
        end
      end
    end
    if types then
      for _, kind in ipairs(types) do collect(groups[kind]) end
    else
      for _, names in pairs(groups) do collect(names) end
    end
  end
  table.sort(result)
  return result
end

function M.release() groups = nil end
return M
