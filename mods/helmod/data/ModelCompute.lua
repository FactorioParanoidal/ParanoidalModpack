require "math.Matrix"
require "math.SolverMatrix"
require "math.SolverMatrixAlgebra"
require "math.SolverMatrixSimplex"
require "math.SolverLinkedMatrix"
require "math.SolverLinkedMatrixAlgebra"
require "math.SolverLinkedMatrixSimplex"

------------------------------------------------------------------------------
---Description of the module.
---@class ModelCompute
local ModelCompute = {
    classname = "HMModelCompute",
    capEnergy = -0.8,
    capSpeed = -0.8,
    capPollution = -0.8,
    waste_value = 0.00001,
    new_solver = false,
    cap_reason = {
        speed = {
            cycle = 1,
            module_low = 2,
            module_high = 4
        },
        productivity = {
            module_low = 1,
            recipe_maximum = 2
        },
        consumption = {
            module_low = 1
        },
        pollution = {
            module_low = 1
        }
    }
}

-------------------------------------------------------------------------------
---Check and valid unlinked all blocks
---@param model table
function ModelCompute.checkUnlinkedBlocks(model)
    if model.blocks ~= nil then
        for _, block in spairs(model.blocks, function(t, a, b) return t[b].index > t[a].index end) do
            ModelCompute.checkUnlinkedBlock(model, block)
        end
    end
end

-------------------------------------------------------------------------------
---Check and valid unlinked block
---@param model table
---@param block table
function ModelCompute.checkUnlinkedBlock(model, block)
    local unlinked = true
    local recipe = Player.getPlayerRecipe(block.name)
    if recipe ~= nil then
        if model.blocks ~= nil then
            for _, current_block in spairs(model.blocks, function(t, a, b) return t[b].index > t[a].index end) do
                if current_block.id == block.id then
                    break
                end
                for _, ingredient in pairs(current_block.ingredients) do
                    for _, product in pairs(recipe.products) do
                        if product.name == ingredient.name then
                            unlinked = false
                        end
                    end
                end
                if current_block.id ~= block.id and current_block.name == block.name then
                    unlinked = true
                end
            end
        end
        block.unlinked = unlinked
    else
        ---not a recipe
        block.unlinked = true
    end
end

-------------------------------------------------------------------------------
---Update model
---@param model table
function ModelCompute.try_update(model)
    local ok , err = pcall(function()
        ModelCompute.update(model)
    end)
    if not(ok) then
        log(err)
    end
end

-------------------------------------------------------------------------------
---Recalculate each saved plan independently when crossing a registered version boundary.
function ModelCompute.migrateModels(version)
    for id, model in pairs(storage.models or {}) do
        local ok, err = pcall(function()
            if Player.try_load_by_name(model.owner) then ModelCompute.update(model) end
        end)
        if not ok then log("[helmod " .. version .. "] model " .. tostring(id) .. ": " .. tostring(err)) end
    end
end

-------------------------------------------------------------------------------
---Update model
---@param model ModelData
function ModelCompute.update(model, strict)
    if model ~= nil and model.blocks ~= nil then
        if not model.block_root then
            -- The original new-model action saved this exact empty shape, before any recipe.
            -- A nonempty orphaned block map is not equivalent to an empty plan.
            if next(model.blocks) then error("missing root for nonempty model " .. tostring(model.id)) end
            local root = Model.newBlock(model, {name=model.id})
            root.parent_id, root.owner = model.id, model.owner
            model.block_root = root
        end
        -- Add parameters
        Model.appendParameters(model)
        ModelCompute.updateBlock(model, model.block_root, strict)
        ModelCompute.finalizeBlock(model.block_root, 1)
        model.version = Model.version
    end
end

-------------------------------------------------------------------------------
---Update model
---@param model ModelData
---@param block BlockData
function ModelCompute.updateBlock(model, block, strict)
    block.time = model.time
    local children = block.children

    -- check if block has child
    local _, child
    if children ~= nil then
        _, child = next(children)
    end
    if child == nil then
        -- No leftover virtual rows or objectives when removing the final recipe.
        block.ingredients = {}
        block.products = {}
        block.objectives, block.blocks_linked, block.runtimes = {}, nil, nil
        block.has_input = false
    else
        -- compute block children
        for _, child in spairs(children, defines.sorters.block.sort) do
            local is_block = Model.isBlock(child)
            if is_block then
                ModelCompute.updateBlock(model, child, strict)
            end
        end
        ---prepare block
        -- Use one set of rolls per recipe for this solve only. Effects must be
        -- current before we identify the quality columns and restore user inputs.
        local prepared = ModelCompute.prepareBlockElements(block, model.parameters, true)
        prepared.strict = strict == true
        ModelCompute.prepareBlockObjectives(block, prepared)
        ModelCompute.computeBlock(block, model.parameters, prepared)
        
        -- TODO
        --ModelCompute.computeResources(model)
    end
end

-------------------------------------------------------------------------------
local sections = { "factories", "beacons", "modules" }

local function new_summary()
    return { building = 0, building_limit = 0, building_deep = 0, factories = {}, beacons = {}, modules = {} }
end

local function add_quantity(summary, section, key, source, quantity)
    if quantity <= 0 then return end
    local entry = summary[section][key]
    if not entry then
        entry = { name = source.name, quality = source.quality,
            type = section == "modules" and "item" or (source.type or "entity"), count = 0 }
        summary[section][key] = entry
    end
    entry.count = entry.count + quantity
    if section ~= "modules" then summary.building = summary.building + quantity end
end

local function add_machine(summary, section, machine)
    -- Round installed machines per recipe, not again at every enclosing block.
    local installed = math.ceil(machine.count)
    if installed <= 0 then return end
    add_quantity(summary, section, Model.getQualityElementKey(machine), machine, installed)
    for _, module in pairs(machine.modules or {}) do
        add_quantity(summary, "modules", Model.getQualityElementKey(module), module, module.amount * installed)
    end
end

local function merge_summary(target, source, copies)
    if copies <= 0 then return end
    for _, section in ipairs(sections) do
        for key, entry in pairs(source[section]) do
            add_quantity(target, section, key, entry, entry.count * copies)
        end
    end
end

local function scale_summary(summary, deep, limit)
    summary.building_limit = summary.building * limit
    summary.building_deep = summary.building * deep
    for _, section in ipairs(sections) do
        for _, entry in pairs(summary[section]) do
            entry.count_limit = entry.count * limit
            entry.count_deep = entry.count * deep
        end
    end
end

-------------------------------------------------------------------------------
---Finalize input block
---@param block BlockData
function ModelCompute.finalizeBlock(block, factor)
    local one_block_factor_enable = User.getPreferenceSetting("one_block_factor_enable")
    local one_block_factor = 1
    if one_block_factor_enable and block.has_input ~= true then
        one_block_factor = block.count
        block.count = 1
        block.count_limit = 1
        for _, product in pairs(block.products) do
            product.amount = product.amount * one_block_factor
        end
        for _, ingredient in pairs(block.ingredients) do
            ingredient.amount = ingredient.amount * one_block_factor
        end
    end
    block.count_limit = block.count
    block.power = 0
    block.power_limit = 0
    block.power_deep = 0
    block.pollution = 0
    block.pollution_limit = 0
    block.pollution_deep = 0
    block.summary = new_summary()
    block.summary_global = new_summary()
    block.count_ratio_limit = nil
    
    block.count_deep = block.count * factor
    local children = block.children
    if children ~= nil and table.size(children) > 0 then
        local spoilage_recipes = {has_spoil = false, recipes={}, products={}, ingredients={}}
        local ratio_limit = -1
        local sorter = defines.sorters.block.sort
        if block.by_product == false then
            sorter = defines.sorters.block.reverse
        end
        -- compute block children
        for _, child in spairs(children, sorter) do
            child.count = child.count * one_block_factor
            child.count_limit = child.count
            local is_block = Model.isBlock(child)
            if is_block then
                ModelCompute.finalizeBlock(child, block.count_deep)

                block.power = block.power + child.power * block.count
                block.power_limit = block.power
                block.power_deep = block.power_deep + child.power_deep

                block.pollution = block.pollution + child.pollution * block.count
                block.pollution_limit = block.pollution
                block.pollution_deep = block.pollution_deep + child.pollution_deep

                merge_summary(block.summary_global, child.summary_global, child.count)
                if child.products ~= nil then
                    for key, lua_product in pairs(child.products) do
                        if lua_product.spoil ~= nil and lua_product.amount > 0 then
                            local spoil_product = {
                                spoil=lua_product.spoil,
                                spoil_out = lua_product.spoil,
                                spoil_amount=lua_product.spoil * lua_product.amount,
                                count=lua_product.amount}
                            spoilage_recipes.products[key] = spoil_product
                        end
                        
                    end
                   
                end
            else
                ---@type RecipeData
                local recipe = child
                recipe.count_limit = recipe.count
                recipe.count_deep = recipe.count * block.count_deep
                
                if recipe.factory ~= nil then
                    recipe.factory.count = recipe.factory.amount * recipe.count
                    recipe.factory.count_limit = recipe.factory.count
                    recipe.factory.count_deep = recipe.factory.count * block.count_deep

                    recipe.factory.energy_limit = recipe.factory.energy_total
                    add_machine(block.summary, "factories", recipe.factory)
                end

                local fixed_power = 0
                for _, beacon in pairs(recipe.beacons or {}) do
                    local constant = 0
                    if recipe.count > 0 and beacon.active then
                        constant = beacon.per_factory_constant or 0
                    end
                    beacon.count = (beacon.amount or 0) * recipe.count + constant
                    beacon.count_limit = beacon.count
                    beacon.count_deep = beacon.count * block.count_deep
                    beacon.energy_limit = beacon.energy_total
                    fixed_power = fixed_power + constant * (beacon.energy or 0)
                    add_machine(block.summary, "beacons", beacon)
                end
                recipe.power = (recipe.energy_total or 0) * recipe.count + fixed_power
                recipe.power_limit = recipe.power
                recipe.power_deep = recipe.power * block.count_deep
                
                recipe.pollution = recipe.pollution_amount * recipe.count
                recipe.pollution_limit = recipe.pollution
                recipe.pollution_deep = recipe.pollution * block.count_deep
                
                block.power = block.power + recipe.power * block.count
                block.power_limit = block.power
                block.power_deep = block.power_deep + recipe.power_deep

                block.pollution = block.pollution + recipe.pollution * block.count
                block.pollution_limit = block.pollution
                block.pollution_deep = block.pollution_deep + recipe.pollution_deep

                if recipe.factory and recipe.factory.count > 0 and type(recipe.factory.limit) == "number" and recipe.factory.limit > 0 then
                    local current_ratio = recipe.factory.limit / recipe.factory.count
                    if ratio_limit > current_ratio or ratio_limit == -1 then
                        ratio_limit = current_ratio
                    end
                end
                -- spoilage
                if recipe.spoilage ~= nil then
                    table.insert(spoilage_recipes.recipes, recipe)
                    spoilage_recipes.has_spoil = true
                end
            end
        end

        if spoilage_recipes.has_spoil then
            for index = #spoilage_recipes.recipes, 1, -1 do
                local recipe = spoilage_recipes.recipes[index]
                local spoil_product = {spoil=1, spoil_amount=0, count=0}
                for key, spoilage in pairs(recipe.spoilage.ingredients) do
                    recipe.spoilage.has_spoil = true
                    if spoilage_recipes.products[key] ~= nil then
                        spoilage.spoil = spoilage_recipes.products[key].spoil_out
                    end
                    recipe.spoilage.ingredients[key] = spoilage
                    spoil_product.spoil_amount = spoil_product.spoil_amount + spoilage.spoil * spoilage.amount
                    spoil_product.count = spoil_product.count + spoilage.amount
                    if spoil_product.count > 0 then
                        spoil_product.spoil = spoil_product.spoil_amount / spoil_product.count
                    end
                end
                for key, spoilage in pairs(recipe.spoilage.products) do
                    recipe.spoilage.has_spoil = true
                    if recipe.spoilage.ingredients[key] ~= nil then
                        spoilage.spoil = 1   
                    end
                    -- percent_spoiled used in some recipe
                    spoilage.spoil = spoil_product.spoil * (spoilage.percent_spoiled or 1)
                    spoilage.spoil_out = spoil_product.spoil * (recipe.spoilage_factor or 1)
                    spoilage_recipes.products[key] = spoilage
                    if block.products[key] ~= nil then
                        block.products[key].spoil = spoilage.spoil_out
                    end
                end
            end
        end
        -- Each child is expressed per instance of this block. Only the deep
        -- display applies the parent multiplier; local excludes descendants.
        merge_summary(block.summary_global, block.summary, 1)
        local limit = ratio_limit > 0 and ratio_limit or 1
        scale_summary(block.summary, block.count_deep, limit)
        scale_summary(block.summary_global, block.count_deep, limit)
        if ratio_limit > 0 then
            block.count_ratio_limit = ratio_limit
            block.count_limit = ratio_limit
            block.power_limit = block.power * ratio_limit
            block.pollution_limit = block.pollution * ratio_limit

            for _, child in spairs(children, defines.sorters.block.sort) do
                local is_block = Model.isBlock(child)
                if is_block then
                    child.count_limit = child.count * ratio_limit
                    child.power_limit = child.power * ratio_limit
                    child.pollution_limit = child.pollution * ratio_limit
                else
                    local recipe = child
                    recipe.count_limit = recipe.count * ratio_limit
                    if recipe.factory ~= nil then
                        recipe.factory.count_limit = recipe.factory.count * ratio_limit
                        recipe.factory.energy_limit = recipe.factory.energy_total * ratio_limit
                    end
                    if recipe.beacons ~= nil then
                        for _, beacon in pairs(recipe.beacons) do
                            beacon.count_limit = beacon.count * ratio_limit
                            beacon.energy_limit = beacon.energy_total * ratio_limit
                        end
                    end
                    recipe.power_limit = recipe.power * ratio_limit
                    recipe.pollution_limit = recipe.pollution * ratio_limit
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
---Clear all inputs of block
---@param block BlockData
function ModelCompute.clearBlockInputs(block)
    -- state = 0 => product
    -- state = 1 => main product
    -- state = 2 => remaining product
    -- prepare input
    if block.products == nil then
        ModelCompute.computeBlock(block)
    end
    local block_elements = block.products
    if block.by_product == false then
        block_elements = block.ingredients
    end
    if block_elements ~= nil then
        for _, element in pairs(block_elements) do
            element.input = nil
        end
    end
end

-------------------------------------------------------------------------------
---Prepare objectives of block
---@param block BlockData
function ModelCompute.prepareBlockObjectives(block, prepared)
    -- state = 0 => product
    -- state = 1 => main product
    -- state = 2 => remaining product
    -- prepare input
    if block.products == nil then
        ModelCompute.computeBlock(block)
    end
    local objectives_block = {}

    local input = block.by_product == false
    local block_elements = input and block.ingredients or block.products
    for key, element in pairs(block_elements or {}) do
        if element.input ~= nil then
            objectives_block[key] = { key = key, value = element.input }
        end
    end
    block.has_input = next(objectives_block) ~= nil
    if not block.has_input then
        local fallback
        local sorter = input and defines.sorters.block.reverse or defines.sorters.block.sort
        for _, child in spairs(block.children, sorter) do
            if child.need_candidat_objective ~= false then
                local flows = Model.isBlock(child) and child or (prepared and prepared[child.id])
                local elements
                if flows then
                    elements = input and flows.ingredients or flows.products
                else
                    local prototype = RecipePrototype(child)
                    if input then
                        elements = prototype:getQualityIngredients(child.factory, child.quality)
                    else
                        elements = prototype:getQualityProducts(child.factory, child.quality)
                    end
                end
                -- Select the first usable external flow, not a zero-probability
                -- quality or an intermediate preceding the main result.
                for _, element in pairs(elements) do
                    local product = Product(element)
                    local key = product:getTableKey()
                    local count = product:getAmount()
                    if count > 0 and block_elements[key] then
                        if block_elements[key].state == 1 then
                            objectives_block[key] = { key = key, value = count }
                            break
                        elseif child.need_first_candidat_objective and not fallback then
                            fallback = { key = key, value = count }
                        end
                    end
                end
            end
        end
        if not next(objectives_block) and fallback then objectives_block[fallback.key] = fallback end
    end

    block.objectives = objectives_block
end

-------------------------------------------------------------------------------
-- Re-key saved inputs by their actual descriptors. In old plans a one-sided
-- requirement had a bare key, but its stored descriptor still has the bound.
local function saved_inputs(elements)
    local inputs = {}
    for _, element in pairs(elements or {}) do
        if element.input ~= nil then inputs[Product(element):getTableKey()] = element.input end
    end
    return inputs
end

---Prepare products and ingredients of block
---@param block BlockData
function ModelCompute.prepareBlockElements(block, parameters, for_solve)
    local children = block.children
    if children ~= nil then
        local prepared = {}
        local block_products = {}
        local block_ingredients = {}
        -- prepare
        local sorter = defines.sorters.block.sort
        if block.by_product == false then
            sorter = defines.sorters.block.reverse
        end
        for _, child in spairs(children, sorter) do
            -- necessary otherwise need_candidat_objective remains false
            child.need_candidat_objective = true
            local is_block = Model.isBlock(child)
            local child_products = nil
            local child_ingredients = nil
            if is_block then
                child_products = child.products
                child_ingredients = child.ingredients
            else
                local recipe_prototype = RecipePrototype(child)
                -- Older plans could select the missile silo for cargo. Repair only
                -- this impossible pairing, and only with an unambiguous substitute.
                if for_solve and child.type == "rocket" and child.factory
                    and child.factory.name == "ballistic-missile-silo" and recipe_prototype:native() then
                    local silos = recipe_prototype:getAllowedMachines()
                    if #silos == 1 then
                        child.factory.name = silos[1].name
                        recipe_prototype = RecipePrototype(child)
                    end
                end
                if for_solve and recipe_prototype:native() then
                    child.base_time = block.time
                    ModelCompute.computeModuleEffects(child, parameters)
                    if child.type == "energy" then
                        ModelCompute.computeEnergyFactory(child)
                    else
                        ModelCompute.computeFactory(child)
                    end
                end
                child_products = recipe_prototype:getQualityProducts(child.factory, child.quality)
                child_ingredients = recipe_prototype:getQualityIngredients(child.factory, child.quality)
                if for_solve then
                    prepared[child.id] = { products = child_products, ingredients = child_ingredients }
                end
                child.spoilage = {products={}, ingredients={}}
            end
            -- prepare products
            local function prepare_product()
                for _, lua_product in pairs(child_products) do
                    local product = Product(lua_product)
                    local product_key = product:getTableKey()

                    lua_product.spoil = product:getSpoil()
                    if child.spoilage ~= nil and lua_product.spoil ~= nil then
                        local amount = product:getAmount()
                        child.spoilage.products[product_key] = {spoil = lua_product.spoil, percent_spoiled=lua_product.percent_spoiled, amount = amount}
                    end

                    block_products[product_key] = {
                        key = product_key,
                        name = lua_product.name,
                        type = lua_product.type,
                        quality = lua_product.quality,
                        amount = 0,
                        spoil = lua_product.spoil,
                        temperature = lua_product.temperature,
                        minimum_temperature = lua_product.minimum_temperature,
                        maximum_temperature = lua_product.maximum_temperature
                    }
                    if not(block.by_product == false) then
                        -- check if is linked child
                        if block_ingredients[product_key] then
                            child.need_candidat_objective = false
                        end
                    end
                end
            end
            -- prepare ingredients
            local function prepare_ingredients()
                for _, lua_ingredient in pairs(child_ingredients) do
                    local product = Product(lua_ingredient)
                    local ingredient_key = product:getTableKey()

                    lua_ingredient.spoil = product:getSpoil()
                    if child.spoilage ~= nil and lua_ingredient.spoil ~= nil then
                        local amount = product:getAmount()
                        child.spoilage.ingredients[ingredient_key] = {spoil = lua_ingredient.spoil, amount = amount}
                    end

                    block_ingredients[ingredient_key] = {
                        key = ingredient_key,
                        name = lua_ingredient.name,
                        type = lua_ingredient.type,
                        quality = lua_ingredient.quality,
                        amount = 0,
                        spoil = lua_ingredient.spoil,
                        temperature = lua_ingredient.temperature,
                        minimum_temperature = lua_ingredient.minimum_temperature,
                        maximum_temperature = lua_ingredient.maximum_temperature
                    }
                    if block.by_product == false then
                        -- check if is linked child
                        if block_products[ingredient_key] then
                            child.need_candidat_objective = false
                        end
                    end
                end
            end
            -- change order of process
            if block.by_product == false then
                prepare_ingredients()
                prepare_product()
            else
                prepare_product()
                prepare_ingredients()
            end
        end

        local product_inputs = block.by_factory ~= true and saved_inputs(block.products) or {}
        local ingredient_inputs = block.by_factory ~= true and saved_inputs(block.ingredients) or {}
        -- Each matching temperature connects both ends. Only compare ranges
        -- for the same fluid; the solver direction does not reverse physics.
        local fluid_inputs = {}
        for key, ingredient in pairs(block_ingredients) do
            ingredient.input = ingredient_inputs[key]
            ingredient.state = 1
            if ingredient.type == "fluid" then
                local group = fluid_inputs[ingredient.name] or {}
                fluid_inputs[ingredient.name] = group
                group[#group + 1] = ingredient
            end
        end
        for key, product in pairs(block_products) do
            product.input = product_inputs[key]
            product.state = 1
            if product.type == "fluid" then
                local group = fluid_inputs[product.name]
                if group then
                    for _, ingredient in ipairs(group) do
                        if Product.acceptsFluid(product, ingredient) then
                            product.state, ingredient.state = 0, 0
                        end
                    end
                end
            elseif block_ingredients[key] and block_ingredients[key].type == product.type then
                product.state, block_ingredients[key].state = 0, 0
            end
        end
        block.products = block_products
        block.ingredients = block_ingredients
        return prepared
    end
end
-------------------------------------------------------------------------------
---Compute production block
---@param block table
function ModelCompute.computeBlock(block, parameters, prepared)
    local children = block.children
    block.power = 0
    block.count = 1
    block.pollution = 0

    if children ~= nil then
        local solver_selected = User.getParameter("solver_selected")
        local my_solver

        local solvers = {}
        solvers[defines.constant.solvers.matrix] = { algebra = SolverMatrixAlgebra, simplex = SolverMatrixSimplex }
        solvers[defines.constant.solvers.default] = { algebra = SolverLinkedMatrixAlgebra, simplex = SolverLinkedMatrixSimplex }
        local selected_solver = solvers[defines.constant.solvers.default]
        if solvers[solver_selected] ~= nil then
            selected_solver = solvers[solver_selected]
        end
        if block.solver == true and block.by_factory ~= true then
            my_solver = selected_solver.simplex()
        else
            my_solver = selected_solver.algebra()
        end

        local debug = User.getModGlobalSetting("debug_solver")
        my_solver:solve(block, parameters, debug, prepared)
        
    end
end

--------------------------------------------------------------------------------
---Compute module effects of factory
---@param recipe RecipeData
---@param parameters ParametersData
---@return RecipeData
function ModelCompute.computeModuleEffects(recipe, parameters)
    if recipe.factory == nil then return end
    local factory = recipe.factory
    local factory_prototype = EntityPrototype(factory)
    local recipe_prototype = RecipePrototype(recipe)
    --- apply base effect
    local effect_receiver = factory_prototype:getEffectReveiver()
    factory.effects = {
        speed = effect_receiver.base_effect["speed"] or 0,
        productivity = effect_receiver.base_effect["productivity"] or 0,
        consumption = effect_receiver.base_effect["consumption"] or 0,
        pollution = effect_receiver.base_effect["pollution"] or 0,
        quality = effect_receiver.base_effect["quality"] or 0
    }

    -- Launch rows are named after the payload; only the silo's part recipe is crafted.
    local part = recipe.type == "rocket" and recipe_prototype:native()
    local recipe_productivity = Player.getRecipeProductivityBonus(part and part.part_name or recipe.name)
    factory.effects.productivity = factory.effects.productivity + recipe_productivity

    if parameters ~= nil then
        factory.effects.speed = factory.effects.speed + (parameters.effects.speed or 0)
        factory.effects.productivity = factory.effects.productivity + (parameters.effects.productivity or 0)
        factory.effects.consumption = factory.effects.consumption + (parameters.effects.consumption or 0)
        factory.effects.pollution = factory.effects.pollution + (parameters.effects.pollution or 0)
        factory.effects.quality = factory.effects.quality + (parameters.effects.quality or 0)
    end
    factory.cap = { speed = 0, productivity = 0, consumption = 0, pollution = 0 }
    
    ---effet module factory
    if factory.modules ~= nil and effect_receiver.uses_module_effects then
        for _, module in pairs(factory.modules) do
            local module_effects = Player.getModuleEffects(module)
            local amount = module.amount
            factory.effects.speed = factory.effects.speed + amount * module_effects.speed
            factory.effects.productivity = factory.effects.productivity + amount * module_effects.productivity
            factory.effects.consumption = factory.effects.consumption + amount * module_effects.consumption
            factory.effects.pollution = factory.effects.pollution + amount * module_effects.pollution
            factory.effects.quality = factory.effects.quality + amount * module_effects.quality
        end
    end
    ---effet module beacon
    if recipe.beacons ~= nil and effect_receiver.uses_beacon_effects then
        local profile_total_count = 0
        local profile_type_count = {}
        local active = {}
        for _, beacon in pairs(recipe.beacons) do
            if (beacon.combo or 0) > 0 and Model.countModulesModel(beacon) > 0 then
                active[#active + 1] = beacon
                profile_total_count = profile_total_count + beacon.combo
                profile_type_count[beacon.name] = (profile_type_count[beacon.name] or 0) + beacon.combo
            end
        end
        for _, beacon in ipairs(active) do
            local prototype_beacon = EntityPrototype(beacon)
            local count = prototype_beacon:getProfileCount() == "same_type" and profile_type_count[beacon.name] or profile_total_count
            local final_effectivity = prototype_beacon:getDistributionEffectivity()
                * prototype_beacon:getProfileEffectivity(count) * beacon.combo
            if final_effectivity ~= 0 then
                for _, module in pairs(beacon.modules) do
                    local module_effects = Player.getModuleEffects(module)
                    local amount = module.amount
                    factory.effects.speed = factory.effects.speed + amount * module_effects.speed * final_effectivity
                    factory.effects.productivity = factory.effects.productivity + amount * module_effects.productivity * final_effectivity
                    factory.effects.consumption = factory.effects.consumption + amount * module_effects.consumption * final_effectivity
                    factory.effects.pollution = factory.effects.pollution + amount * module_effects.pollution * final_effectivity
                    factory.effects.quality = factory.effects.quality + amount * module_effects.quality * final_effectivity
                end
            end
        end
    end
    if recipe.type == "resource" then
        local mining_drill_productivity = Player.getForce().mining_drill_productivity_bonus
        factory.effects.productivity = factory.effects.productivity + mining_drill_productivity

        local quality = Player.getQualityPrototype(factory.quality)
        if quality ~= nil then
            local drain_modifier = quality.mining_drill_resource_drain_multiplier
            factory.drain_resource = factory_prototype:getResourceDrain() * drain_modifier
        end
    end
    if recipe.type == "technology" then
        local laboratory_speed_modifier = Player.getForce().laboratory_speed_modifier or 0
        factory.effects.speed = factory.effects.speed + laboratory_speed_modifier * (1 + factory.effects.speed)
        local laboratory_productivity = Player.getForce().laboratory_productivity_bonus or 0
        factory.effects.productivity = factory.effects.productivity + laboratory_productivity

        local machine = EntityPrototype(factory)
    	factory.drain_ingredient = machine:getSciencePackDrainRatePercent() / 100
    end
    ---nuclear reactor
    if factory_prototype:getType() == "reactor" then
        local bonus = factory_prototype:getNeighbourBonus()
        factory.effects.consumption = factory.effects.consumption + bonus
    end

    ---cap la productivite
    if factory.effects.productivity < 0 then
        factory.effects.productivity = 0
        factory.cap.productivity = bit32.bor(factory.cap.productivity, ModelCompute.cap_reason.productivity.module_low)
    end
    if recipe.type == "recipe" or recipe.type == "rocket" then
        local maximum_productivity = recipe_prototype:getMaximumProductivity()
        if factory.effects.productivity > maximum_productivity then
            factory.effects.productivity = maximum_productivity
            factory.cap.productivity = bit32.bor(factory.cap.productivity, ModelCompute.cap_reason.productivity.recipe_maximum)
        end
    end

    ---cap la vitesse a self.capSpeed
    if factory.effects.speed < ModelCompute.capSpeed then
        factory.effects.speed = ModelCompute.capSpeed
        factory.cap.speed = bit32.bor(factory.cap.speed, ModelCompute.cap_reason.speed.module_low)
    end
    ---cap short integer max for %
    ---@see https://fr.wikipedia.org/wiki/Entier_court
    if factory.effects.speed * 100 > 32767 then
        factory.effects.speed = 32767 / 100
        factory.cap.speed = bit32.bor(factory.cap.speed, ModelCompute.cap_reason.speed.module_high)
    end

    ---cap l'energy a self.capEnergy
    if factory.effects.consumption < ModelCompute.capEnergy then
        factory.effects.consumption = ModelCompute.capEnergy
        factory.cap.consumption = bit32.bor(factory.cap.consumption, ModelCompute.cap_reason.consumption.module_low)
    end

    ---cap la pollution a self.capPollution
    if factory.effects.pollution < ModelCompute.capPollution then
        factory.effects.pollution = ModelCompute.capPollution
        factory.cap.pollution = bit32.bor(factory.cap.pollution, ModelCompute.cap_reason.pollution.module_low)
    end
    return recipe
end

-------------------------------------------------------------------------------
---Compute energy, speed, number of factory for recipes
---@param recipe table
function ModelCompute.computeFactory(recipe)
    recipe.pollution_amount = 0
    recipe.energy_total = 0
    if recipe.factory == nil then return end
    local recipe_prototype = RecipePrototype(recipe)
    local factory_prototype = EntityPrototype(recipe.factory)
    recipe.time = recipe_prototype:getEnergy(recipe.factory)

    ---effet speed
    recipe.factory.speed_total = factory_prototype:speedFactory() * (1 + recipe.factory.effects.speed)
    -- if recipe.type == "rocket" then
    --     local speed_penalty = recipe_prototype:getRocketPenalty(recipe.factory)
    --     recipe.factory.speed_total = recipe.factory.speed_total * speed_penalty
    -- end
    recipe.factory.speed = recipe.factory.speed_total

    ---effet consumption
    local energy_type = factory_prototype:getEnergyType()
    recipe.factory.energy = factory_prototype:getEnergyConsumption() * (1 + recipe.factory.effects.consumption)

    ---effet pollution
    recipe.factory.pollution = factory_prototype:getPollution() * (1 + recipe.factory.effects.pollution) * (1 + recipe.factory.effects.consumption)

    ---compte le nombre de machines necessaires
    ---[ratio recipe] * [effort necessaire du recipe] / ([la vitesse de la factory] * [le temps en second])
    local capacity = recipe.factory.speed * recipe.base_time
    local count = capacity > 0 and recipe.time / capacity or 0
    recipe.factory.amount = count

    if energy_type ~= "electric" then
        recipe.factory.energy_total = 0
    else
        local drain = factory_prototype:getMinEnergyUsage()
        recipe.factory.energy = math.ceil(recipe.factory.energy + drain)
        recipe.factory.energy_total = recipe.factory.amount * recipe.factory.energy
    end
    recipe.factory.speed = recipe.factory.speed

    local beacons_energy_total = 0
    if recipe.beacons ~= nil then
        for _, beacon in pairs(recipe.beacons) do
            beacon.active = count > 0 and Model.countModulesModel(beacon) > 0
            beacon.amount = beacon.active and count * (beacon.per_factory or 0) or 0
            local beacon_prototype = EntityPrototype(beacon)
            beacon.energy = beacon_prototype:getEnergyUsage()
            -- Do not round a fractional cycle before multiplying by recipe.count.
            beacon.energy_total = beacon.amount * beacon.energy
            beacon.energy = math.ceil(beacon.energy)
            beacons_energy_total = beacons_energy_total + beacon.energy_total
        end
    end

    --- totaux
    recipe.factory.pollution_total = recipe.factory.pollution * recipe.factory.amount * recipe.base_time
    recipe.pollution_amount = recipe.factory.pollution_total * recipe_prototype:getEmissionsMultiplier()
    recipe.energy_total = recipe.factory.energy_total + beacons_energy_total
end

-------------------------------------------------------------------------------
---Compute energy factory for recipes
---@param recipe table
function ModelCompute.computeEnergyFactory(recipe)
    local recipe_prototype = RecipePrototype(recipe)
    local factory_prototype = EntityPrototype(recipe.factory)
    local recipe_energy = recipe_prototype:getEnergy(recipe.factory)
    ---effet speed
    recipe.factory.speed = factory_prototype:getSpeedModifier() * (1 + recipe.factory.effects.speed)
    ---cap speed creation maximum de 1 cycle par tick
    ---seulement sur les recipes normaux
    if recipe.type == "recipe" and recipe_energy / recipe.factory.speed < 1 / 60 then
        recipe.factory.speed = 60 * recipe_energy
    end

    if factory_prototype:getType() == "solar-panel" then
        recipe.factory.energy = factory_prototype:getEnergyProduction() 
    else
        recipe.factory.energy = factory_prototype:getEnergyConsumption() * (1 + recipe.factory.effects.consumption)
    end

    ---effet pollution
    recipe.factory.pollution_amount = factory_prototype:getPollution() * (1 + recipe.factory.effects.pollution)

    ---compte le nombre de machines necessaires
    ---[ratio recipe] * [effort necessaire du recipe] / ([la vitesse de la factory]
    local capacity = recipe.factory.speed * recipe.base_time
    recipe.factory.amount = capacity > 0 and recipe_energy / capacity or 0
    recipe.factory.energy_total = 0
    recipe.factory.pollution_total = recipe.factory.pollution_amount * recipe.factory.amount * recipe.base_time

    recipe.energy_total = recipe.factory.energy_total
    recipe.pollution_amount = recipe.factory.pollution_total * recipe_prototype:getEmissionsMultiplier()
    ---arrondi des valeurs
    recipe.factory.speed = recipe.factory.speed
    recipe.factory.energy = math.ceil(recipe.factory.energy)

    if recipe.beacons then
        for _, beacon in pairs(recipe.beacons) do
            beacon.active = false
            beacon.amount = 0
            beacon.energy_total = 0
            beacon.energy = 0
        end
    end
    
    recipe.time = 1
end

-------------------------------------------------------------------------------
---Compute resources
---@param model table
function ModelCompute.computeResources(model)
    local resources = {}

    ---calcul resource
    for k, ingredient in pairs(model.ingredients) do
        if ingredient.resource_category ~= nil or ingredient.name == "water" then
            local resource = model.resources[ingredient.name]
            if resource ~= nil then
                resource.count = ingredient.count
            else
                resource = Model.newResource(model, ingredient.name, ingredient.type, ingredient.count)
            end

            if ingredient.resource_category == "basic-solid" then
                resource.category = "basic-solid"
            end
            if ingredient.name == "water" then
                resource.category = "basic-fluid"
            end
            if ingredient.name == "crude-oil" then
                resource.category = "basic-fluid"
            end

            resource.blocks = 1
            resource.wagon = nil
            resource.storage = nil
            local ratio = 1

            ---compute storage
            if resource.category == "basic-solid" then
                resource.wagon = { type = "item", name = "cargo-wagon" }
                resource.wagon.count = math.ceil(resource.count / 2000)
                resource.wagon.limit_count = math.ceil(resource.wagon.count * ratio)

                resource.storage = { type = "item", name = "steel-chest" }
                resource.storage.count = math.ceil(resource.count / (48 * 50))
                resource.storage.limit_count = math.ceil(resource.storage.count * ratio)
            elseif resource.category == "basic-fluid" then
                --resource.wagon = {type="item", name="cargo-wagon"}
                --resource.wagon.count = math.ceil(resource.count/2000)

                resource.storage = { type = "item", name = "storage-tank" }
                resource.storage.count = math.ceil(resource.count / 2400)
                resource.storage.limit_count = math.ceil(resource.storage.count * ratio)
            end
            resources[resource.name] = resource
        end
    end
    model.resources = resources
end

-------------------------------------------------------------------------------
---Compute quality probality
---@param lua_quality LuaQualityPrototype
---@param quality_effect number
---@return table
function ModelCompute.computeQualityProbability(lua_quality, quality_effect)
    if lua_quality == nil then
        return nil
    end
    local results = {}
    local next_probability = lua_quality.next_probability or 0
    local current_probability = 1
    -- Paranoidal: the engine's first upgrade chance is quality effect x next_probability of the input quality.
    -- Factorio 2.1: quality_effect is the engine value as shown (2.0 showed engine value / 10 and this was
    -- quality_effect x 10 x next_probability); every further tier uses chain_probability of the tier reached.
    local upgrade_probability = math.min(1, quality_effect * next_probability)
    if next_probability > 0 and upgrade_probability > 0  then
        local next_result = ModelCompute.computeNextQualityProbability(lua_quality.next, upgrade_probability)
        if next_result ~= nil then
            results = next_result
            current_probability = 1 - upgrade_probability
        end
    end
    if current_probability < 0 then
        current_probability = 0
    end
    results[0] = {name = lua_quality.name, probability = current_probability}
    return results
end

-------------------------------------------------------------------------------
---Compute quality probality
---@param lua_quality LuaQualityPrototype
---@param quality_effect number
---@return table
function ModelCompute.computeNextQualityProbability(lua_quality, quality_effect)
    if lua_quality == nil then
        return nil
    end
    local results = {}
    local remaining = math.max(0, math.min(1, quality_effect))
    -- Factorio 2.1: split only the probability that reached this tier. Summing
    -- the entire tail at every step loses tiny residues on long quality chains.
    while lua_quality and remaining > 0 do
        local higher = lua_quality.next
        local share = higher and math.max(0, math.min(1, lua_quality.chain_probability or 0)) or 0
        local promoted = remaining * share
        results[#results + 1] = {name = lua_quality.name, probability = remaining - promoted}
        lua_quality, remaining = higher, promoted
    end
    return results
end

return ModelCompute