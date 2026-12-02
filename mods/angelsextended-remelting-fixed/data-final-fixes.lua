---fixes for paranoidal

-- In non-smooth mode the integration patches refer to these tiers directly.
if not settings.startup["remelting-smooth-integration"].value then
    require("prototypes.technology.remelting-technology-optional")
    for tier = 4, 6 do
        aragasmods.functions.OV.disable_technology("remelting-tier-" .. tier)
    end
end

if bobmods and bobmods.plates then
    require("prototypes.remelting-override-bobplates")
end

if angelsmods and angelsmods.smelting then
    require("prototypes.remelting-override-angelssmelting")
end

if mods["paranoidal-clowns"] then
    require("prototypes.remelting-override-clowns")
end

-- Paranoidal applies this queue later; the standalone dependency graph does not.
if not mods["zzzparanoidal"] then
    angelsmods.functions.OV.execute()
end