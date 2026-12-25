-- Beta 8's standard assemblers use color tiers 0..5; Reskins 2.3 uses 1..6.
-- Use Reskins itself before the pack's final recipe/item icon restoration.
local assembly = reskins and reskins.bobs and reskins.bobs.triggers and reskins.bobs.triggers.assembly
if not (assembly and assembly.entities) then return end
if reskins.lib.settings.get_value("reskins-lib-tier-mapping") ~= "traditional-map" then return end
for index, name in ipairs({
    "assembling-machine-1", "assembling-machine-2", "assembling-machine-3",
    "bob-assembling-machine-4", "bob-assembling-machine-5", "bob-assembling-machine-6",
}) do
    if data.raw["assembling-machine"][name] then
        reskins.lib.apply_skin.assembling_machine(name, index - 1, nil, nil, { sprite_set = index - 1 })
    end
end

-- Reskins tints the automation technologies with tiers 1..6 at the data stage;
-- match them to the shifted assembler tiers 0..5 (automation-1 becomes gray).
if not assembly.technologies then return end
for index, name in ipairs({
    "automation", "automation-2", "automation-3",
    "automation-4", "automation-5", "automation-6",
}) do
    local technology = data.raw.technology[name]
    local icons
    for slot, layer in ipairs(technology and technology.icons or {}) do
        if layer.icon == "__reskins-bobs__/graphics/technology/assembly/automation/automation-technology-mask.png" then
            -- Reskins can share these layers with a copied research or recipe.
            icons = icons or table.deepcopy(technology.icons)
            icons[slot].tint = reskins.lib.tiers.get_tint(index - 1)
        end
    end
    if icons then technology.icons = icons end
end
