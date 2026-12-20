local simulations = require("prototypes.tips-and-tricks.1-1-1-start.tips-and-tricks-simulations")

local function lesson(name, order, indent, seconds, simulation)
    return {
        type = "tips-and-tricks-item", name = name, category = "start", order = order,
        is_title = true, indent = indent, tag = "[img=utility/played_green]",
        localised_name = {"tips-and-tricks-name." .. name},
        localised_description = {"tips-and-tricks-description." .. name},
        starting_status = "locked", trigger = {type = "time-elapsed", ticks = seconds * 60},
        simulation = simulation,
    }
end

data:extend({
    {type = "tips-and-tricks-item-category", name = "start", order = "a"},
    lesson("start", "a", 0, 10, simulations.introduction),
    lesson("no-update", "b", 1, 60, simulations.update),
})
