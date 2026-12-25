-- Wild coloured grass has fertility 70 in Bio Industries. It cannot represent the
-- two fertiliser grades without changing natural growth. These are non-generating
-- variants of its two existing surfaces: same layers, collisions, sheets and tints.
return function(natural)
  if not mods["Bio_Industries_2"] then return end
  local rows, additions = {}, {}
  local function meadow(grass, colour, grade)
    local tile = table.deepcopy(grass)
    tile.name = "pab-meadow-" .. colour .. "-" .. grade
    tile.autoplace = nil
    tile.transition_merges_with_tile = grass.name
    tile.hidden_in_factoriopedia = true
    tile.localised_name = {"pab-field.meadow-" .. grade, {"alien-biomes." .. colour}}
    tile.localised_description = {"pab-field.reclaimed"}
    additions[#additions + 1] = tile
    return tile.name
  end

  for colour in pairs(alien_biomes.spec.vegetation.axes) do
    if colour ~= "green" then
      local prefix = "vegetation-" .. colour .. "-grass-"
      local first, second = data.raw.tile[prefix .. "1"], data.raw.tile[prefix .. "2"]
      if first and second then
        rows[colour] = {
          standard = meadow(second, colour, "standard"), rich = meadow(first, colour, "rich"),
          base_standard = second.name, base_rich = first.name, sources = {},
        }
      end
    end
  end
  if not additions[1] then return end

  -- A volcanic colour is not soil. Exact hue matches only, including e.g. red sand.
  -- Keep the grades for existing meadows but offer no new conversions with vegetation off.
  if settings.startup["alien-biomes-disable-vegetation"].value ~= "Enabled" then
    for name, tile in pairs(natural) do
      local tags = tile.tags
      if tags.dirt or tags.sand or tags.grass then
        local row = rows[name:match("^[^-]+%-([^-]+)%-")]
        if row and data.raw.tile[name].autoplace then row.sources[#row.sources + 1] = name end
      end
    end
  end
  additions[#additions + 1] = {type="mod-data", name="pab-meadows", data_type="pab-meadows", data=rows}
  data:extend(additions)
end
