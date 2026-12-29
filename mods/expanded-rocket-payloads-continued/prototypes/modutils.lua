local modutils = {}

---@alias RecipeComponent data.FluidIngredientPrototype|data.ItemIngredientPrototype|data.FluidProductPrototype|data.ItemProductPrototype

---@param base RecipeComponent[]?
---@param nospace_ingredients RecipeComponent[]?
---@param space_ingredients RecipeComponent[]?
---@return RecipeComponent[]
function modutils.select(base, nospace_ingredients, space_ingredients)
    local additions = nospace_ingredients
    if mods["space-age"] then additions = space_ingredients end
    -- Late patches edit both arrays and the individual amounts inside them.
    -- Prerequisites are plain strings; ingredients, packs and effects own rows.
    local result = {}
    local function append(list)
        if not list then return end
        for _, entry in ipairs(list) do
            result[#result + 1] = type(entry) == 'table' and table.deepcopy(entry) or entry
        end
    end
    append(base)
    append(additions)
    return result
end

modutils.select_any = modutils.select

---@param recipes string[]
---@return {type:"unlock-recipe", recipe:string}[]
function modutils.unlock_recipes(recipes)
    local result = {}
    for _, recipe in ipairs(recipes) do
        table.insert(result,
            {
                type = "unlock-recipe",
                recipe = recipe
            })
    end
    return result
end

modutils.tungsten_carbide = "tungsten-carbide"
modutils.tungsten_plate = "tungsten-plate"
modutils.foundry = "foundry"

modutils.holmium_plate = "holmium-plate"
modutils.superconductor = "superconductor"
modutils.electromagnetic_plant = "electromagnetic-plant"

modutils.biolab = "biolab"
modutils.carbon_fiber = "carbon-fiber"
modutils.biochamber = "biochamber"

modutils.cryogenic_plant = "cryogenic-plant"
modutils.lithium_plate = "lithium-plate"
modutils.quantum_processor = "quantum-processor"
modutils.fusion_power_cell = "fusion-power-cell"

modutils.thruster = "thruster"
modutils.cargo_bay = "cargo-bay"
modutils.asteroid_collector = "asteroid-collector"
modutils.crusher = "crusher"

function modutils.full_science_pack()
    -- These rows are already private to the calling technology.
    local packs = {
        { "automation-science-pack", 1 },
        { "logistic-science-pack",   1 },
        { "chemical-science-pack",   1 },
        { "production-science-pack", 1 },
        { "utility-science-pack",    1 },
        { "space-science-pack",      1 },
    }
    if mods["space-age"] then
        packs[#packs + 1] = { "metallurgic-science-pack", 1 }
        packs[#packs + 1] = { "agricultural-science-pack", 1 }
        packs[#packs + 1] = { "electromagnetic-science-pack", 1 }
        packs[#packs + 1] = { "cryogenic-science-pack", 1 }
    end
    return packs
end

return modutils
