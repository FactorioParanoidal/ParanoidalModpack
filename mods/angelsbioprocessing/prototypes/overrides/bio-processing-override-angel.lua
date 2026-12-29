local OV = angelsmods.functions.OV
if angelsmods.trigger.smelting_products.glass.mixture then
  OV.modify_input("angels-bio-tile", {type = "item", name = "angels-solid-glass-mixture", amount = 1})
  OV.add_prereq("angels-gardens-3", "angels-glass-smelting-1")
end

-- The crop descriptions are built after the queued recipe edits have run.
-- Keep the basic and harmonic gates distinct even when both use full crystals.
local grades = require("prototypes.crystal-grades")
local function modules(family, color)
  local harmonic = color == "harmonic"
  for tier, grade in ipairs(grades) do
    local name = family .. "-module" .. (tier == 1 and "" or "-" .. tier)
    OV.modify_input(name, {type = "item", name = grade.prefix .. color, amount = 1})
    if tier > 1 or harmonic then OV.add_prereq(name, harmonic and grade.harmonic or grade.basic) end
    local technology = data.raw.technology[name]
    if technology and tier > 1 and not harmonic then technology.upgrade = false end
  end
end
modules("speed", "blue")
modules("productivity", "red")
modules("efficiency", "green")
OV.add_prereq("modules", grades[1].basic)
if mods.quality then modules("quality", "harmonic") end
for _, row in ipairs(require("prototypes.yield-tiers").tiers) do
  OV.add_additional_category(row.name, "electronics")
end
OV.modify_input("beacon", {type = "item", name = grades[3].prefix .. "harmonic", amount = 1})
OV.add_prereq("effect-transmission", grades[3].harmonic)
