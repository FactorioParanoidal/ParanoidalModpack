require("__base__/prototypes/factoriopedia-util")
local simulations = {}

-- All backgrounds are solid rectangles. Correct their edges once, before placing the subject.
local function scene(name, tile, fish, camera_y)
  local camera = fish and "" or string.format([[
    game.simulation.camera_zoom = 1.4
    game.simulation.camera_position = {-0.5, %g}
  ]], camera_y)
  local init = camera .. string.format([[
    local surface, tiles = game.surfaces[1], {}
    for x = %d, %d do
      for y = %d, %d do
        tiles[#tiles + 1] = {position = {x, y}, name = %q}
      end
    end
    surface.set_tiles(tiles, true)
    surface.create_entity{name = %q, position = {0, %g}}
  ]], fish and -8 or -10, fish and 8 or 9, fish and -3 or -4, fish and 3 or 4, tile, name, fish and 0 or 1.5)

  local simulation = { init = init }
  if not fish then simulation.hide_factoriopedia_gradient = true end
  simulations["factoriopedia_" .. name:gsub("-", "_")] = simulation
end

for i = 1, 3 do scene("angels-alien-fish-" .. i, "water", true) end
scene("angels-temperate-tree", "grass-1", false, -0.5)
scene("angels-swamp-tree", "dirt-1", false, -0.5)
scene("angels-desert-tree", "grass-1", false, -0.5)
scene("angels-puffer-nest", "grass-1", false, 0)
scene("angels-temperate-garden", "grass-1", false, 0)
scene("angels-desert-garden", "red-desert-1", false, 0)
scene("angels-swamp-garden", "dirt-1", false, 0)

return simulations
