local tech = data.raw.technology["uranium-mining"]
if tech then
  tech.localised_name = { "technology-name.mining-with-fluid" }
  if data.raw.technology["electric-mining-drill"] and data.raw.technology["sulfur-processing"] then
    tech.prerequisites = { "electric-mining-drill", "sulfur-processing" }
  end
  tech.icon = nil
  tech.icon_size = nil
  tech.icons = {
    { icon = "__base__/graphics/technology/fluid-handling.png", icon_size = 256 },
    { icon = "__base__/graphics/technology/mining-productivity.png", icon_size = 256 },
  }
  local ingredients = tech.unit and tech.unit.ingredients
  if ingredients then
    local kept = {}
    for _, ingredient in ipairs(ingredients) do
      if ingredient[1] ~= "chemical-science-pack" then kept[#kept + 1] = ingredient end
    end
    if #kept > 0 and #kept < #ingredients then
      tech.unit = table.deepcopy(tech.unit)
      tech.unit.ingredients = table.deepcopy(kept)
    end
  end
end
