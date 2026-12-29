aragasmods = aragasmods or {}
aragasmods.functions = aragasmods.functions or {}
aragasmods.functions.OV = require("prototypes.override-functions")

require("prototypes.remelting-category")

for tier in ipairs(require("prototypes.mixer-tiers")) do
    require("prototypes.buildings.alloy-mixer-mk" .. tier)
end

if angelsmods and angelsmods.smelting then
    for _, metal in ipairs(require("prototypes.angel-metals")) do
        require("prototypes.recipes.angelssmelting.remelting-" .. metal)
    end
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

