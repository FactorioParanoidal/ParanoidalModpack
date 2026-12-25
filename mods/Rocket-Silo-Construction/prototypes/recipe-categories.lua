local categories = {}
for stage = 1, 6 do
    categories[stage] = {type = 'recipe-category', name = 'rsc-stage' .. stage}
end
data:extend(categories)
