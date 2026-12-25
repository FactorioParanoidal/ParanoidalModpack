-- These are the standalone tiers. zzzparanoidal overrides the research
-- units and prerequisites by the same IDs later in the data stage.
local dependencies = {'engine', 'plastics', 'chemical-science-pack', 'lubricant'}
local order = {'ab', 'ac', 'ad', 'ae'}
return function(prefix, marker, effect, modifier)
    local technologies = {}
    for i, dependency in ipairs(dependencies) do
        local ingredients = {{'automation-science-pack', 1}, {'logistic-science-pack', 1}}
        if i >= 3 then ingredients[3] = {'chemical-science-pack', 1} end
        technologies[i] = {
            type='technology', name=prefix..i, order='a-b-'..order[i], upgrade=true,
            icons={
                {icon='__nanobots-refined-reforged__/graphics/technology/tech-nano-range.png', icon_size=256},
                {icon='__core__/graphics/icons/technology/constants/constant-'..marker..'.png', icon_size=128, shift={100,100}},
            },
            effects={{type=effect, ammo_category='nano-ammo', modifier=modifier}},
            prerequisites={dependency, i == 1 and 'nanobots' or prefix..(i-1)},
            unit={count=100*i, ingredients=ingredients, time=i == 1 and 30 or 60},
        }
    end
    data:extend(technologies)
end
