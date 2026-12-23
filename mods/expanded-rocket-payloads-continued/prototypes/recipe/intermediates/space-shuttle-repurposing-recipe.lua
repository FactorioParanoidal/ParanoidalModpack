local shuttles = require('prototypes.shuttles')
local recipes = {}
for i = 1, #shuttles do recipes[i] = shuttles.repurpose(i) end
data:extend(recipes)
