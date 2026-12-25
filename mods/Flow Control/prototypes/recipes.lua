local fittings = {"pipe-elbow", "pipe-junction", "pipe-straight"}

-- Keep the existing point in the technology tree. Do not edit the effect list
-- while traversing it or add a second unlock supplied by a compatibility mod.
local function pipe_unlock()
  for _, technology in pairs(data.raw.technology) do
    for index, effect in ipairs(technology.effects or {}) do
      if effect.type == "unlock-recipe" and effect.recipe == "pipe" then return technology, index end
    end
  end
end

local technology, position = pipe_unlock()
local unlocked = {}
if technology then
  local effects = table.deepcopy(technology.effects)
  for _, effect in ipairs(effects) do
    if effect.type == "unlock-recipe" then unlocked[effect.recipe] = true end
  end
  for _, name in ipairs(fittings) do
    if not unlocked[name] then table.insert(effects, position, {type = "unlock-recipe", recipe = name}) end
  end
  technology.effects = effects
end

local recipes = {}
for _, name in ipairs(fittings) do
  recipes[#recipes + 1] = {
    type = "recipe", name = name, energy_required = 0.2, enabled = technology == nil,
    ingredients = {{type = "item", name = "pipe", amount = 1}},
    results = {{type = "item", name = name, amount = 1}},
  }
end
data:extend(recipes)
