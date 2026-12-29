-- Ordinary deposits only. The optional starting multiplier also enables
-- a starting patch. Core may modify its input, so build it on every call.
return function(key, ore, density, regular, starting)
  local name = ore.name
  ore.enabled = false
  ore.icon = "__bobores__/graphics/icons/" .. name:sub(5) .. ".png"
  ore.stage_mult = 100
  ore.item = ore.item or {}
  ore.item.create = true
  ore.item.create_variations = true
  ore.item.subgroup = "bob-ores"
  ore.sprite = ore.sprite or { sheet = 1 }
  ore.autoplace = "control-only"
  ore.planets = { "nauvis" }

  function ore.create_autoplace()
    data.raw.resource[name].autoplace = bobmods.lib.resource_autoplace.resource_autoplace_settings({
      name = name,
      order = "c",
      base_density = density,
      has_starting_area_placement = starting ~= nil,
      regular_rq_factor_multiplier = regular,
      starting_rq_factor_multiplier = starting,
    })
    bobmods.ores[key].enabled = true
  end
  bobmods.ores[key] = ore
end
