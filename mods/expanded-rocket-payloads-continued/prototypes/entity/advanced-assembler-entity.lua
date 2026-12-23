local workshop = require('prototypes.entity.workshop')
local pictures = require('__base__.prototypes.entity.assembler-pictures')
local assembler = workshop{
    name = 'advanced-assembler', icon = 'advanced-assembler-32', image = 'advanced-assembler 210-140',
    width = 210, height = 140, shift = -0.6, radius = 1.4, mine = 2,
    slots = 6, categories = {'crafting', 'advanced-crafting', 'crafting-with-fluid', 'satellite-crafting'},
    effects = {'consumption', 'speed', 'pollution', 'productivity'}, ingredients = 14, speed = 2, power = '1MW',
}
local function inlet(side, y)
    return {
        production_type = 'input', pipe_picture = table.deepcopy(pictures.assembler3pipepictures),
        pipe_covers = pipecoverspictures(), volume = 1000,
        pipe_connections = {{flow_direction = 'input', direction = defines.direction[side], position = {0, y}}},
        secondary_draw_orders = {[side] = -1},
    }
end
assembler.fluid_boxes_off_when_no_fluid_recipe = true
assembler.fluid_boxes = {inlet('north', -1), inlet('south', 1)}
data:extend({{type = 'recipe-category', name = 'satellite-crafting'}, assembler})
