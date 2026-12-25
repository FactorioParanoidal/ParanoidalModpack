-- Only the first three tiers are new prototypes. The final machine and
-- technology belong to Recycler and keep their original IDs and unlocks.
local tiers = {
  {health = 200, speed = 0.125, energy = "45kW", pollution = 0.5, slots = 0,
    parts = {{"iron-plate", 20}, {"iron-gear-wheel", 10}, {"electric-motor", 2}, {"stone-brick", 10}}},
  {health = 250, speed = 0.25, energy = "90kW", pollution = 1, slots = 2,
    parts = {{"steel-plate", 10}, {"electronic-circuit", 5}, {"electric-motor", 4}, {"basic-structure-components", 1}},
    research = {count = 75, parents = {"automation-2"}, packs = {"automation-science-pack", "logistic-science-pack"}}},
  {health = 300, speed = 0.375, energy = "135kW", pollution = 1.5, slots = 3,
    parts = {{"steel-plate", 10}, {"advanced-circuit", 4}, {"electric-engine-unit", 3}, {"intermediate-structure-components", 1}},
    research = {count = 200, parents = {"recycler-2", "electric-engine", "chemical-science-pack"},
      packs = {"automation-science-pack", "logistic-science-pack", "chemical-science-pack"}}},
}
local final = {name = "recycler", technology = "recycling", count = 500,
  parts = {{"processing-unit", 4}, {"steel-plate", 10}, {"iron-gear-wheel", 20}, {"concrete", 10}}}
local function icon(tier)
  return "__recycler-progression__/graphics/icons/recycler-" .. tier .. ".png"
end
for index, tier in ipairs(tiers) do
  tier.name = "recycler-" .. index
  tier.icon, tier.order = icon(index), "d" .. string.char(96 + index) .. "[" .. tier.name .. "]"
  if index > 1 then tier.previous = tiers[index - 1].name end
  tier.upgrade = index < #tiers and "recycler-" .. (index + 1) or final.name
end
final.icon, final.order, final.previous = icon(4), "dd[recycler]", tiers[#tiers].name
return {early = tiers, final = final}
