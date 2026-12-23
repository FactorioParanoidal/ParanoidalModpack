-- Heat pipes and the matching exchanger inlet covers share a tier. Keep
-- research order independent of the recipe material substitutions in updates.
return {
  {name = "heat-pipe", max = 750, transfer = "2GW", glow = 300, count = 50, order = 1},
  {name = "bob-heat-pipe-2", max = 1000, transfer = "4GW", glow = 400, hp = 300, count = 50, order = 0,
    structure = {"bob-nickel-plate", "bob-nickel-processing"}, conductor = {"bob-aluminium-plate", "bob-aluminium-processing"}},
  {name = "bob-heat-pipe-3", max = 1250, transfer = "7GW", glow = 400, hp = 300, count = 100, order = 2,
    structure = {"bob-invar-alloy", "bob-invar-processing"}, conductor = {"bob-silver-plate", "bob-lead-processing"}},
  {name = "bob-heat-pipe-4", max = 1500, transfer = "10GW", glow = 450, hp = 400, count = 150, order = 3,
    structure = {"tungsten-plate", "bob-tungsten-processing"}, conductor = {"bob-gold-plate", "bob-gold-processing"}},
}
