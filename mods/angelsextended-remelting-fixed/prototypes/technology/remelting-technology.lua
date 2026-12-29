local mixers = require("prototypes.mixer-tiers")
local research = require("prototypes.technology.research")
local technologies = {}
for tier, mixer in ipairs(mixers) do
  local parent = tier == 1 and "angels-metallurgy-1" or mixers[tier - 1].technology
  local effects = { { type = "unlock-recipe", recipe = mixer.name } }
  technologies[tier] = research(mixer.technology, tier + 1, { parent }, effects, 256, 2)
end
data:extend(technologies)
