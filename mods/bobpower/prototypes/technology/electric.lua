local packs = {'automation-science-pack', 'logistic-science-pack', 'chemical-science-pack', 'production-science-pack'}
return function(spec)
  local effects, ingredients = {}, {}
  for i, recipe in ipairs(spec.recipes) do effects[i] = {type = 'unlock-recipe', recipe = recipe} end
  for i = 1, spec.packs do ingredients[i] = {packs[i], 1} end
  return {
    type = 'technology', name = spec.name, localised_name = spec.title, localised_description = spec.description,
    icon = '__base__/graphics/technology/' .. spec.icon .. '.png', icon_size = 256,
    effects = effects, prerequisites = spec.parents, order = spec.order,
    unit = {count = spec.count, time = spec.seconds or 30, ingredients = ingredients},
  }
end
