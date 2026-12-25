local function prereqs_met(technology)
  for _, prerequisite in pairs(technology.prerequisites) do
    if not prerequisite.researched then return false end
  end
  return true
end

function tech_has_prereq(force, tech, check_prereq_only)
  local technology = force.technologies[tech]
  if not technology then return nil end
  return (check_prereq_only or not technology.researched) and prereqs_met(technology)
end

-- Consecutive numbered prototypes may transition into a multi-level technology.
function get_tech_level(force, techname)
  local technologies, level = force.technologies, 1
  while true do
    local technology = technologies[techname .. "-" .. level]
    if not technology then return level - 1 end
    if not technology.researched then return math.max(level, technology.level) - 1 end
    level = math.max(level, technology.level) + 1
  end
end

function is_multilevel(technology)
  if technology.object_name == "LuaTechnology" then technology = technology.prototype end
  return technology.level ~= technology.max_level
end

function get_research_progress(technology, level)
  if level and technology.level ~= level and is_multilevel(technology) then return 0 end
  local force = technology.force
  local current = force.current_research
  if current and current.name == technology.name then return force.research_progress end
  return technology.saved_progress
end

function get_research_unit_count(technology, level)
  local formula = technology.research_unit_count_formula
  if not formula or not level or level == technology.level then return technology.research_unit_count end
  local prototype = technology.object_name == "LuaTechnology" and technology.prototype or technology
  local count = math.floor(helpers.evaluate_expression(formula, { l = level, L = level }))
  local multiplier = prototype.ignore_tech_cost_multiplier and 1 or game.difficulty_settings.technology_price_multiplier
  return math.max(1, math.floor(count * multiplier))
end

local basic_packs = {
  ["basic-tech-card"] = true,
  ["automation-science-pack"] = true,
  ["logistic-science-pack"] = true,
  ["chemical-science-pack"] = true,
  ["military-science-pack"] = true,
  ["utility-science-pack"] = true,
  ["production-science-pack"] = true,
}
local space_packs = {
  ["space-science-pack"] = true,
  ["se-rocket-science-pack"] = true,
  ["se-astronomic-science-pack-1"] = true,
  ["se-biological-science-pack-1"] = true,
  ["se-energy-science-pack-1"] = true,
  ["se-material-science-pack-1"] = true,
}

local function uses_basic_packs(ingredients, require_packs, space_exploration)
  if require_packs and #ingredients == 0 then return false end
  for _, ingredient in ipairs(ingredients) do
    local name = ingredient.name
    if not basic_packs[name] and not (space_exploration and space_packs[name]) then return false end
  end
  return true
end

function get_techs_available_for_force(force, excludes, with_ingredients, allow_locked)
  local available, excluded = {}, {}
  if excludes then
    for _, name in pairs(excludes) do excluded[name] = true end
  end
  local space_exploration = script.active_mods["space-exploration"]
  -- There is no approved locked-tech list. Keep the compatibility parameter
  -- without admitting all technologies disabled by other mods.
  for name, tech in pairs(force.technologies) do
    if tech.enabled and not tech.researched and not excluded[name] and prereqs_met(tech)
      and uses_basic_packs(tech.research_unit_ingredients, with_ingredients, space_exploration) then
      available[#available + 1] = name
    end
  end
  return available
end

function GetTechCost(tech, mp)
  local cost = {}
  local units = get_research_unit_count(tech)
  mp = mp or 1
  for _, ingredient in ipairs(tech.research_unit_ingredients) do
    cost[#cost + 1] = { name = ingredient.name, count = math.ceil(ingredient.amount * units * mp) }
  end
  return cost
end
