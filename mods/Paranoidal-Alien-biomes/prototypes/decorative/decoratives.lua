-- Defer these base decals to the terrain layer chosen in data-final-fixes.
for _, name in ipairs({"light-mud-decal", "dark-mud-decal", "cracked-mud-decal", "red-desert-decal"}) do
  data.raw["optimized-decorative"][name].tile_layer = nil
end
