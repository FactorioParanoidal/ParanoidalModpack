if not aragasmods then aragasmods = {} end

if not aragasmods.functions then aragasmods.functions = {} end

if aragasmods.functions then
	aragasmods.functions.OV = require("prototypes.override-functions")
end

require("prototypes.remelting-category")

require("prototypes.buildings.alloy-mixer-mk1")
require("prototypes.buildings.alloy-mixer-mk2")
require("prototypes.buildings.alloy-mixer-mk3")
require("prototypes.buildings.alloy-mixer-mk4")


if angelsmods and angelsmods.smelting then
    require("prototypes.recipes.angelssmelting.remelting-aluminium")
    require("prototypes.recipes.angelssmelting.remelting-chrome")
    require("prototypes.recipes.angelssmelting.remelting-cobalt")
    require("prototypes.recipes.angelssmelting.remelting-copper")
    require("prototypes.recipes.angelssmelting.remelting-glass")
    require("prototypes.recipes.angelssmelting.remelting-gold")
    require("prototypes.recipes.angelssmelting.remelting-iron")
    require("prototypes.recipes.angelssmelting.remelting-lead")
    require("prototypes.recipes.angelssmelting.remelting-manganese")
    require("prototypes.recipes.angelssmelting.remelting-nickel")
    require("prototypes.recipes.angelssmelting.remelting-platinum")
    require("prototypes.recipes.angelssmelting.remelting-silicon")
    require("prototypes.recipes.angelssmelting.remelting-silver")
    require("prototypes.recipes.angelssmelting.remelting-solder")
    require("prototypes.recipes.angelssmelting.remelting-steel")
    require("prototypes.recipes.angelssmelting.remelting-tin")
    require("prototypes.recipes.angelssmelting.remelting-titanium")
    require("prototypes.recipes.angelssmelting.remelting-tungsten")
    require("prototypes.recipes.angelssmelting.remelting-zinc")
end

require("prototypes.technology.remelting-technology")

if bobmods and bobmods.plates then
    require("prototypes.remelting-category-bobplates")

    require("prototypes.recipes.bobplates.remelting-brass")
    require("prototypes.recipes.bobplates.remelting-bronze")
    require("prototypes.recipes.bobplates.remelting-cobalt-steel")
    require("prototypes.recipes.bobplates.remelting-gunmetal")
    require("prototypes.recipes.bobplates.remelting-invar")
    require("prototypes.recipes.bobplates.remelting-nitinol")
end

if mods["paranoidal-clowns"] then
    require("prototypes.recipes.clowns.remelting-magnesium")
end

if mods["ShinyAngelGFX"] and iconset then -- Check if iconset exist as it could be edited in the future
    require("prototypes.remelting-override-shinygfx")
end

-- The legacy coordinates mark the adjacent pipe tile. In 2.1 the position is
-- on the machine and the direction points to that neighbouring tile.
for _, name in ipairs({ "alloy-mixer", "alloy-mixer-2", "alloy-mixer-3", "alloy-mixer-4" }) do
    for _, box in ipairs(data.raw["assembling-machine"][name].fluid_boxes) do
        local input = box.production_type == "input"
        for _, connection in ipairs(box.pipe_connections) do
            connection.position[2] = connection.position[2] + (input and -1 or 1)
            connection.direction = input and defines.direction.south or defines.direction.north
        end
    end
end
