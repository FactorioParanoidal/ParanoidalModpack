-- Geology by soil colour for resource generators (Paranoidal ПР-062). Named noise expressions
--   alien-biomes-geology-<resource> = weight multiplier: MULTIPLIER where the soil colour suits
--   the resource, 1 elsewhere (RSO-reforged multiplies its resource weights by them).
-- The colour comes from the climate (temperature, moisture, aux) through the volumes of
-- biome-spec.lua, without the per-tile noise of the tiles: borders follow the climate. Grass
-- colours apply where grass prevails (moisture of the vegetation group), dirt and sand colours
-- elsewhere, volcanic ground by temperature; snow and ice favour nothing.
-- geology.boxes/geology.expressions are pure: tools/test_geology.lua checks them outside the game.
local map = require("scripts/geology-map")

local geology = {}

-- volume of a group/axis: {temperature_min = .., temperature_max = .., aux_min = .., ...}
local function constrain(volume, axes, dimensions)
  for axis_name, points in pairs(dimensions or {}) do
    local axis = axes[axis_name]
    local dim = axis.dimension
    local a, b = axis.low + (axis.high - axis.low) * points[1], axis.low + (axis.high - axis.low) * points[2]
    local lo, hi = math.min(a, b), math.max(a, b)
    volume[dim .. "_min"] = math.max(volume[dim .. "_min"] or lo, lo)
    volume[dim .. "_max"] = math.min(volume[dim .. "_max"] or hi, hi)
  end
  return volume
end

-- list of {category = colour | "volcanic", volume = ...}
function geology.boxes(spec, axes, enabled)
  local boxes = {}
  for _, group_name in ipairs({"mineral", "vegetation"}) do
    local group = spec[group_name]
    for colour, axis in pairs(group.axes) do
      if map.BY_COLOUR[colour] and (not enabled or enabled[group_name][colour]) then
        local volume = constrain(constrain({}, axes, group.dimensions), axes, axis.dimensions)
        local variants = enabled and group_name == "mineral" and enabled.mineral[colour]
        if type(variants) == "table" and not (variants.dirt and variants.sand) then
          -- The two families have independent switches. Within the mineral
          -- zone the sand/dirt boundary is the top of the sand volume.
          local edge = constrain({}, axes, group.variants["sand-1"].dimensions).moisture_max
          if variants.sand then volume.moisture_max = edge else volume.moisture_min = edge end
        end
        boxes[#boxes + 1] = {category = colour, group = group_name, volume = volume}
      end
    end
  end
  if not enabled or enabled.volcanic then
    local live = enabled and enabled.volcanic
    local all = true
    if type(live) == "table" then
      for colour in pairs(spec.volcanic.axes) do if not live[colour] then all = false; break end end
    end
    if all then
      boxes[#boxes + 1] = {category = "volcanic", group = "volcanic", volume = constrain({}, axes, spec.volcanic.dimensions)}
    else
      for colour, axis in pairs(spec.volcanic.axes) do
        if live[colour] then
          local volume = constrain(constrain({}, axes, spec.volcanic.dimensions), axes, axis.dimensions)
          boxes[#boxes + 1] = {category = "volcanic", group = "volcanic", colour = colour, volume = volume}
        end
      end
    end
  end
  table.sort(boxes, function(a, b) return a.group .. a.category .. (a.colour or "") < b.group .. b.category .. (b.colour or "") end)
  return boxes
end

-- full range of every climate dimension: no condition at its ends
local function ends(axes)
  local e = {}
  for _, axis in pairs(axes) do
    local d = e[axis.dimension] or {math.huge, -math.huge}
    e[axis.dimension] = {math.min(d[1], axis.low), math.max(d[2], axis.high)}
  end
  return e
end

-- moisture from which grass prevails over dirt (lower edge of the vegetation group)
local function grass_moisture(spec, axes)
  return constrain({}, axes, spec.vegetation.dimensions).moisture_min
end

-- condition of a box as a noise expression (product of comparisons)
local function condition(box, e, grass)
  local parts = {}
  for _, dim in ipairs({"temperature", "moisture", "aux"}) do
    local lo, hi = box.volume[dim .. "_min"], box.volume[dim .. "_max"]
    if lo and lo > e[dim][1] then parts[#parts + 1] = string.format("(%s >= %g)", dim, lo) end
    if hi and hi < e[dim][2] then parts[#parts + 1] = string.format("(%s < %g)", dim, hi) end
  end
  if box.group == "mineral" then parts[#parts + 1] = string.format("(moisture < %g)", grass) end
  return #parts > 0 and table.concat(parts, " * ") or "1"
end

-- {[resource] = expression}
function geology.expressions(spec, axes, enabled)
  local e, grass = ends(axes), grass_moisture(spec, axes)
  local terms = {}
  for _, box in ipairs(geology.boxes(spec, axes, enabled)) do
    local resources = box.category == "volcanic" and map.VOLCANIC or {map.BY_COLOUR[box.category]}
    for _, resource in ipairs(resources) do
      terms[resource] = terms[resource] or {}
      table.insert(terms[resource], condition(box, e, grass))
    end
  end
  local out = {}
  for resource, list in pairs(terms) do
    out[resource] = string.format("1 + %g * (%s)", map.MULTIPLIER - 1, table.concat(list, " + "))
  end
  return out
end

-- category of a climate point (for the test): the colour or "volcanic" of the first matching box
function geology.classify(spec, axes, temperature, moisture, aux, enabled)
  local point = {temperature = temperature, moisture = moisture, aux = aux}
  local grass = grass_moisture(spec, axes)
  for _, box in ipairs(geology.boxes(spec, axes, enabled)) do
    local inside = true
    for _, dim in ipairs({"temperature", "moisture", "aux"}) do
      local lo, hi = box.volume[dim .. "_min"], box.volume[dim .. "_max"]
      if (lo and point[dim] < lo) or (hi and point[dim] >= hi and hi < ends(axes)[dim][2]) then inside = false end
    end
    if box.group == "mineral" and moisture >= grass then inside = false end
    if inside then return box.category end
  end
  return nil
end

if data and data.extend then
  if settings.startup["alien-biomes-reforged-geology"].value then
    -- Only generated climate families count; artwork and cultivated tiles never enter the weights.
    local enabled = require("prototypes/reforged/geography").enabled
    local expressions = geology.expressions(alien_biomes.spec, alien_biomes.axes, enabled)
    local names = {}
    for resource in pairs(expressions) do names[#names + 1] = resource end
    table.sort(names)
    for _, resource in ipairs(names) do
      data:extend({{type = "noise-expression", name = "alien-biomes-geology-" .. resource, expression = expressions[resource]}})
    end
  end
end

return geology
