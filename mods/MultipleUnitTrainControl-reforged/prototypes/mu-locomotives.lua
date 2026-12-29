-- Creates "<name>-mu" for every placeable locomotive and records the pairs in mod-data.
-- A twin is a deep copy with max_power x shared.power_multiplier. It has no item or recipe of its own:
-- it is placed (ghosts, pipette) and mined as the normal locomotive.
local shared = require("shared")
local util = require("util")

-- Locomotives that must keep working alone (dummy or scripted entities of other mods).
local EXCLUDED = {}

-- Build once, rather than rescanning the item prototypes for each locomotive.
-- An explicit placeable_by still takes precedence, including multi-item costs.
local placing = {}
for kind in pairs(defines.prototypes.item) do
  for item_name, item in pairs(data.raw[kind] or {}) do
    local result = item.place_result
    if result and data.raw.locomotive[result] then
      local rank = (kind == "item-with-entity-data" and 1 or kind == "item" and 2 or 3) + (item.hidden and 3 or 0)
      local known = placing[result]
      if not known or rank < known.rank or (rank == known.rank and item_name < known.item) then
        placing[result] = {item = item_name, rank = rank}
      end
    end
  end
end

local function placing_item(name, locomotive)
  local by = locomotive.placeable_by
  if by then
    local first = by.item and by or by[1]
    if first and first.item then return first.item end
  end
  return placing[name] and placing[name].item
end

local function watts(power)
  -- util.parse_energy returns joules per tick for a power value.
  return util.parse_energy(power) * 60
end

local locomotives = data.raw.locomotive
local sources = {}
for name, locomotive in pairs(locomotives) do
  local is_twin = name:sub(-#shared.suffix) == shared.suffix and locomotives[name:sub(1, -#shared.suffix - 1)]
  if not (is_twin or locomotive.hidden or EXCLUDED[name] or locomotives[name .. shared.suffix]) then
    local item = placing_item(name, locomotive)
    if item then
      local power = watts(locomotive.max_power)
      if power > 0 then
        sources[#sources + 1] = {name = name, item = item, power = power}
      else
        log("MUTC: unpowered locomotive " .. name .. ", no MU twin")
      end
    else
      log("MUTC: no item places locomotive " .. name .. ", no MU twin")
    end
  end
end
table.sort(sources, function(a, b) return a.name < b.name end)

local catalog, created, additions = {}, {}, {}
for _, source in ipairs(sources) do
  local base = locomotives[source.name]
  local twin = table.deepcopy(base)
  twin.name = source.name .. shared.suffix
  twin.hidden = true
  twin.factoriopedia_alternative = source.name
  twin.placeable_by = twin.placeable_by or {item = source.item, count = 1}
  local power = math.max(1, math.floor(source.power * shared.power_multiplier + 0.5))
  twin.max_power = string.format("%.0fW", power)
  twin.localised_name = {"mutc.mu-name", base.localised_name or {"entity-name." .. source.name}}
  local description = base.localised_description or {"entity-description." .. source.name}
  twin.localised_description = {"?", {"", description, "\n", {"mutc.mu-description"}}, {"mutc.mu-description"}}
  additions[#additions + 1] = twin
  catalog[source.name] = {
    mu = twin.name,
    bonus = math.floor((power / source.power - 1) * 100 + 0.5),
  }
  created[#created + 1] = twin.name
end

additions[#additions + 1] = {type = "mod-data", name = shared.catalog, data = catalog}
data:extend(additions)
log("MUTC: " .. #created .. " MU twins: " .. table.concat(created, ", "))
