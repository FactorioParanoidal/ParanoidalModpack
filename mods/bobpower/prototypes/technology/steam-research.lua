-- Machine index, research level and steam grade differ for exchangers,
-- turbines and oil boilers. Keep each explicit at the family boundary.
local packs = {"automation-science-pack", "logistic-science-pack", "chemical-science-pack",
  "production-science-pack", "utility-science-pack"}
local steam = require("prototypes.steam-series")
local M = {steam = steam}
function M.register(spec)
  local rows, previous = {}, nil
  local first = spec.first or 1
  for tier = first, #spec.family do
    local grade = tier + (spec.offset or 0)
    local name = "bob-" .. spec.stem .. "-" .. tier
    local ingredients = {}
    for i = 1, grade do ingredients[i] = {packs[i], 1} end
    local parents = spec.parents and spec.parents[tier] or {previous, packs[grade]}
    local recipe = spec.family[tier]
    local redirect = spec.redirect and tier == first
    rows[#rows + 1] = {
      type = "technology", name = name, prerequisites = parents,
      icon = "__bobpower__/graphics/icons/technology/" .. spec.stem .. ".png", icon_size = spec.size,
      effects = not redirect and {{type = "unlock-recipe", recipe = recipe}} or {},
      unit = {count = spec.counts and spec.counts[tier] or spec.count, time = 30, ingredients = ingredients},
      order = spec.order and spec.order(tier) or nil,
    }
    previous = name
  end
  data:extend(rows)
  if spec.redirect then
    -- Keep any metadata on the vanilla unlock, or create it if another
    -- provider already removed the nuclear-power effect.
    bobmods.lib.tech.redirect_recipe_unlocks("nuclear-power", rows[1].name, {spec.family[first]})
  end
end
return M
