-- What a technology gives besides unlocked recipes, its cost and research time, as texts built from the
-- engine's own locale ([modifier-description]) so names match the vanilla research screen.
local M = {}

-- Modifier types whose value is a fraction shown in percent; the other numeric ones are plain numbers.
local PERCENT = {["ammo-damage"]=true, ["gun-speed"]=true, ["turret-attack"]=true, ["laboratory-speed"]=true,
  ["laboratory-productivity"]=true, ["mining-drill-productivity-bonus"]=true, ["train-braking-force-bonus"]=true,
  ["worker-robot-speed"]=true, ["worker-robot-battery"]=true, ["character-crafting-speed"]=true,
  ["character-mining-speed"]=true, ["character-running-speed"]=true, ["follower-robot-lifetime"]=true,
  ["artillery-range"]=true, ["beacon-distribution"]=true, ["change-recipe-productivity"]=true}

local function whole(v) return math.abs(v - math.floor(v + 0.5)) < 1e-6 end

local function number(v, percent)
  if percent then
    local x = v * 100
    if whole(x) then return string.format("%d%%", math.floor(x + 0.5)) end
    return string.format("%.1f%%", x)
  end
  if whole(v) then return string.format("%d", math.floor(v + 0.5)) end
  return string.format("%.2f", v)
end
M.number = number

-- Locale key of a modifier in [modifier-description]; damage, speed and turret bonuses are named by category.
local function key_of(e)
  if e.type == "ammo-damage" and e.ammo_category then return e.ammo_category .. "-damage-bonus" end
  if e.type == "gun-speed" and e.ammo_category then return e.ammo_category .. "-shooting-speed-bonus" end
  if e.type == "turret-attack" and e.turret_id then return e.turret_id .. "-attack-bonus" end
  return e.type
end

local function icon_of(e)
  local sprite = "utility/" .. string.gsub(e.type, "-", "_") .. "_modifier_icon"
  if helpers.is_valid_sprite_path(sprite) then return sprite end
  return nil
end

local function named(kind, name, proto)
  if not proto then return name or "" end
  return {"", "[" .. kind .. "=" .. name .. "] ", proto.localised_name}
end

-- Effects other than unlocked recipes: list of {sprite = path or nil, text = LocalisedString}.
-- A key missing in the locale falls back to the plain effect type with its value ({"?", ...}).
function M.bonuses(t)
  local list = {}
  for _, e in ipairs(t.prototype.effects or {}) do
    local text
    if e.hidden or e.type == "unlock-recipe" then
      text = nil
    elseif e.type == "nothing" then
      text = e.effect_description
    elseif e.type == "give-item" then
      local item = named('item', e.item, prototypes.item[e.item])
      if e.quality and e.quality ~= 'normal' and prototypes.quality[e.quality] then
        item = {'', item, ' (', prototypes.quality[e.quality].localised_name, ')'}
      end
      text = {'ptt.effect-give-item', item, e.count or 1}
    elseif e.type == "change-recipe-productivity" then
      text = {"modifier-description.change-recipe-productivity",
        named('recipe', e.recipe, prototypes.recipe[e.recipe]), (e.change >= 0 and '+' or '') .. number(e.change, true)}
    elseif e.type == "unlock-quality" then
      text = {"modifier-description.unlock-quality", named("quality", e.quality, prototypes.quality[e.quality])}
    elseif e.type == "unlock-space-location" then
      local location = prototypes.space_location[e.space_location]
      text = {'modifier-description.space-location-discovery', location and location.localised_name or e.space_location}
    elseif type(e.modifier) == "number" then
      local value = number(e.modifier, PERCENT[e.type])
      text = {"?", {"modifier-description." .. key_of(e), value},
        {"", e.type, e.modifier < 0 and ": " or ": +", value}}
    else
      text = {"?", {"modifier-description." .. e.type}, e.type}
    end
    if text then list[#list + 1] = {sprite = icon_of(e), text = text} end
  end
  return list
end

function M.recipes(t)
  local list, seen = {}, {}
  for _, e in ipairs(t.prototype.effects or {}) do
    if not e.hidden and e.type == 'unlock-recipe' and not seen[e.recipe] and prototypes.recipe[e.recipe] then
      seen[e.recipe] = true
      list[#list+1] = e.recipe
    end
  end
  return list
end

-- The selected card is one level; a path must finish the ENTIRE finite prerequisite.
-- Use the engine price for the current level. Match research_evolution_factor's
-- price rule for future levels; never evaluate an unbounded chain on a panel click.
function M.path_units(t)
  local units = t.research_unit_count
  local first, last = t.level, t.prototype.max_level
  if last == 4294967295 or last <= first then return units end
  local formula = t.research_unit_count_formula
  if not formula then return units * (last - first + 1) end
  local multiplier = t.prototype.ignore_tech_cost_multiplier and 1 or game.difficulty_settings.technology_price_multiplier
  local stop = math.min(last, first + 256)
  for level = first + 1, stop do
    local ok, count = pcall(helpers.evaluate_expression, formula, {L=level, l=level})
    if not ok or not (count and count > 0 and count < math.huge) then return units, true end
    local price = math.max(1, math.floor(math.floor(count) * multiplier))
    if price > 4294967295 then return units, true end
    units = units + price
  end
  return units, stop < last
end

-- Seconds for one lab of speed 1 with the force's research speed modifier.
function M.seconds(force, t, units)
  if t.prototype.research_trigger then return 0 end
  local base = (units or t.research_unit_count or 0) * (t.research_unit_energy or 0) / 60
  local speed = 1 + (force.laboratory_speed_modifier or 0)
  return speed > 0 and base / speed or math.huge
end

function M.duration(seconds)
  if seconds == math.huge then return {"ptt.time-unknown"} end
  seconds = math.floor(seconds + 0.5)
  local h, m, s = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60
  if h > 0 then return {"ptt.time-hm", h, m} end
  if m > 0 then
    if s > 0 then return {"ptt.time-ms", m, s} end
    return {"ptt.time-m", m}
  end
  return {"ptt.time-s", s}
end

-- Cost as rich text for tooltips: "[item=…] 50 [item=…] 50" (totals for all units).
function M.cost_text(t)
  if t.prototype.research_trigger then return nil end
  local parts = {}
  for _, i in ipairs(t.research_unit_ingredients or {}) do
    parts[#parts + 1] = "[item=" .. i.name .. "] " .. number(i.amount * (t.research_unit_count or 0)) .. "  "
  end
  if #parts == 0 then return nil end
  return table.concat(parts)
end

return M
