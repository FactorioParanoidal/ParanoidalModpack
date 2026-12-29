-- Shared IDs, not prototypes: existence of each optional part is checked at
-- the point of use. Base robots and the first Bob components have no suffix.
local R = { kinds = { "logistic", "construction" } }

function R.robot(kind, tier)
  if tier == 1 then return kind .. "-robot" end
  return "bob-" .. kind .. "-robot-" .. tier
end
function R.icon(kind, tier)
  -- Only these construction tiers also appear in portable roboports.
  if kind == "construction" and tier <= 4 then
    return "__boblibrary__/graphics/icons/construction-robot-" .. tier .. ".png"
  end
  return "__boblogistics__/graphics/icons/robots/" .. kind .. "-robot-" .. tier .. ".png"
end
function R.frame(tier)
  return tier == 1 and "flying-robot-frame" or "bob-flying-robot-frame-" .. tier
end
function R.brain(tier)
  return tier == 1 and "bob-robot-brain" or "bob-robot-brain-" .. tier
end
function R.tool(kind, tier)
  local name = "bob-robot-tool-" .. kind
  return tier == 1 and name or name .. "-" .. tier
end
function R.item(name, amount)
  return { type = "item", name = name, amount = amount }
end
function R.recipe(name, ingredients, time, productive)
  return {
    type = "recipe", name = name, enabled = false, energy_required = time,
    ingredients = ingredients, results = { R.item(name, 1) }, allow_productivity = productive,
  }
end
return R
