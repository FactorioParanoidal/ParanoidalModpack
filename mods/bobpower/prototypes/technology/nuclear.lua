local steam = settings.startup['bobmods-power-steam'].value
local nuclear = settings.startup['bobmods-power-nuclear'].value
local tech = bobmods.lib.tech
local tiers = require('prototypes.nuclear-series')
-- Moving the base heat pipe unlock belongs to steam; the nuclear recipe
-- update independently attaches its own pipe prerequisite when used.
if steam then
  tech.remove_recipe_unlock('nuclear-power', 'heat-pipe')
  tech.add_prerequisite('nuclear-power', tiers[1].pipe.name)
end
if not nuclear then return end

local packs = {'automation-science-pack', 'logistic-science-pack', 'chemical-science-pack',
  'production-science-pack', 'utility-science-pack'}
for tier = 2, #tiers do
  local spec = tiers[tier]
  if data.raw.technology[spec.technology] then
    tech.add_recipe_unlock(spec.technology, spec.name)
    if tier == 2 then tech.add_prerequisite(spec.technology, 'processing-unit') end
  else
    local parents = {tiers[tier - 1].technology}
    if tier == 2 then parents[#parents + 1] = 'processing-unit' end
    parents[#parents + 1] = packs[tier + 2]
    parents[#parents + 1] = spec.pipe.name
    local ingredients = {}
    for i = 1, tier + 2 do ingredients[i] = {packs[i], 1} end
    data:extend({{
      type = 'technology', name = spec.technology, icon = '__base__/graphics/technology/nuclear-power.png',
      icon_size = 256, effects = {{type = 'unlock-recipe', recipe = spec.name}}, prerequisites = parents,
      unit = {ingredients = ingredients, time = 30, count = 800}, order = tier == 2 and 'e-p-b-d' or 'e-p-b-e',
    }})
  end
end
if steam and mods.bobplates then
  for _, spec in ipairs(tiers) do
    local technology = data.raw.technology[spec.technology]
    if technology then
      technology.icon, technology.icons = '__bobpower__/graphics/icons/technology/nuclear-power.png', nil
      technology.icon_size = 128
    end
  end
end
