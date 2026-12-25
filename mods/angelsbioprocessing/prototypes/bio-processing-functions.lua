function angelsmods.functions.make_seed(plant)
  if data.raw.item[plant] and data.raw.item[plant .. "-seed"] and not data.raw.recipe[plant .. "-seed"] then
    data:extend({
      {
        type = "recipe",
        name = plant .. "-seed",
        categories = {"angels-seed-extractor"},
        enabled = true,
        energy_required = 0.5,
        ingredients = {
          { type = "item", name = plant, amount = 1 },
        },
        results = {
          { type = "item", name = plant .. "-seed", amount = 1 },
        },
      },
    })
  end
end

function angelsmods.functions.make_process(plant)
  -- Same quantities as the bulk crop generator. The route is mandatory.
  angelsmods.functions.make_void_batch("bio", {{plant, 2}, {plant .. "-seed", 20}})
end

function angelsmods.functions.modify_trees()
  for _, tree in pairs(data.raw["tree"]) do
    local original, changed = tree.minable, nil
    if original and original.result == "wood" and original.count == 4 then
      changed = table.deepcopy(original)
      changed.result, changed.count = nil, nil
      changed.mining_particle, changed.mining_time = "wooden-particle", 1.5
      changed.results = {{type = "item", name = "wood", amount_min = 1, amount_max = 6}}
    elseif original and original.results then
      for i, result in ipairs(original.results) do
        if result.type ~= "fluid" and result.name == "wood" and result.amount == 4 then
          changed = changed or table.deepcopy(original)
          local row = changed.results[i]
          row.amount, row.amount_min, row.amount_max = nil, 1, 6
        end
      end
    end
    if changed then tree.minable = changed end
  end
end
