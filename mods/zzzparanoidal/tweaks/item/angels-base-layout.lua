-- Preserve the ordinary craft layout without Industries. Run after Bob/Angels data-updates
-- and before Paranoidal's final menu and recipe/product synchronization passes.
if mods["angelsindustries"] then return end

local rows = data.raw["item-subgroup"]
local function place(name, group, order)
    local row = rows[name]
    if row then
        row.group = group
        row.order = order or row.order
    end
end

place("bob-gears", "angels-components", "a[basic]-b")
place("bob-bearings", "angels-components", "a[basic]-c")
place("science-pack", "angels-components", "z[science]-a")
place("bob-fluid-pump", "angels-water-treatment", "c[water]-z[bob-fluid-pump]")
place("circuit-network", "logistics")

-- Keep rail support selectors and the source rows for Paranoidal's vehicle menu.
local vehicles = "angels-vehicles"
place("transport", vehicles, "ba[railway]-a[vanilla]")
place("train-transport", vehicles, "ba[railway]-e[signals]")
place("bob-locomotive", vehicles, "ba[vanilla-train]-a[locomotive]")
place("bob-cargo-wagon", vehicles, "ba[vanilla-train]-b[cargo-wagon]")
place("bob-fluid-wagon", vehicles, "ba[vanilla-train]-c[fluid-wagon]")
place("bob-mech-parts", vehicles, "cbb")

-- Petrochem declares the rows. The late menu sync uses this source group to place
-- isotopes and spent cells that do not have a visible crafting recipe.
for _, suffix in ipairs({"", "-processing", "-fuel-cell", "-reactor-a", "-reactor-b", "-heat-pipe", "-heat-exchanger"}) do
    place("angels-power-nuclear" .. suffix, "angels-power")
end

local move = angelsmods.functions.move_item
move("rocket-part", "angels-basic-intermediate", "z[rocket]-z[rocket-part]")
move("rocket-silo", "production-machine", "z[rocket]-a[silo]")
move("bob-fibreglass-board", "angels-board", "z[bob]-c", "recipe")
move("electronic-circuit", "angels-loaded-circuit-board", nil, "recipe")
