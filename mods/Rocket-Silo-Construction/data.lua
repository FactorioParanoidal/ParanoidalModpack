require('prototypes.recipe-categories')
require('prototypes.recipe')
require('prototypes.item')
require('prototypes.entities')

if mods['space-age'] then
    local main = require('sites').main
    data.raw.recipe[main.recipe].surface_conditions = {{property = 'gravity', min = 0.1}}
    data.raw['assembling-machine'][main.machines[1]].surface_conditions = {{property = 'gravity', min = 0.1}}
end
