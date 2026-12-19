-- Use the 2.1 tutorial scripts and their typed widget selectors. Only the stack
-- size, the iron plate tab and the inserter preview differ from Base.
local tips = data.raw["tips-and-tricks-item"]
local clear = tips["clear-cursor"] and tips["clear-cursor"].simulation
if clear and type(clear.init) == "string" then
  clear.init = clear.init:gsub('player.insert{name = "iron%-plate", count = 300}', 'player.insert{name = "iron-plate", count = 600}', 1)
end

local circuit = tips["circuit-network"] and tips["circuit-network"].simulation
if circuit and type(circuit.init) == "string" then
  circuit.init = circuit.init
    :gsub('group = "intermediate%-products"', 'group = "bob-resource-products"')
    :gsub('action = function%(%) game%.simulation%.camera_player_cursor_direction = defines%.direction%.west end',
      'game.simulation.camera_player_cursor_direction = defines.direction.west')
end
