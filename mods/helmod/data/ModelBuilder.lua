------------------------------------------------------------------------------
---Description of the module.
---@class ModelBuilder
local ModelBuilder = {
    ---single-line comment
    classname = "HMModelBuilder"
}

-------------------------------------------------------------------------------
---Add a recipe into production block
---@param model ModelData
---@param block BlockData
---@param recipe_name string
---@param recipe_type string
---@param index? number
---@return BlockData, RecipeData
function ModelBuilder.addRecipeIntoProductionBlock(model, block, recipe_name, recipe_type, index)
    local recipe_prototype = RecipePrototype(recipe_name, recipe_type)
    local lua_recipe = recipe_prototype:native()

    if lua_recipe ~= nil then
        -- add recipe
        ---@type RecipeData
        local ModelRecipe = Model.newRecipe(model, lua_recipe.name, recipe_type)
        
        if index == nil then
            local child_index = table.size(block.children)
            ModelRecipe.index = child_index
        else
            ModelRecipe.index = index
            for _, child in pairs(block.children) do
                if child.index >= index then
                    child.index = child.index + 1
                end
            end
        end
        
        ModelRecipe.parent_id = block.id
        ModelRecipe.count = 1

        if recipe_prototype:isSupportFactory() then
            if recipe_type ~= "energy" then
                local default_factory = User.getDefaultFactory(ModelRecipe)
                local is_match = false
                if default_factory ~= nil then
                    -- Paranoidal: match against the machines allowed for this recipe; crafting_categories
                    -- exist only on crafting machines, so drills/pumps never matched and fell back to the slowest machine.
                    for _, allowed_machine in pairs(recipe_prototype:getAllowedMachines()) do
                        if allowed_machine.name == default_factory.name then
                            is_match = true
                            break
                        end
                    end
                    if is_match == true then
                        Model.setFactory(ModelRecipe, default_factory.name, default_factory.quality, default_factory.fuel, default_factory.fuel_quality)
                        ModelBuilder.setFactoryModulePriority(ModelRecipe, default_factory.module_priority)
                    end
                end

                if is_match == false then
                    local default_factory_name = Model.getDefaultPrototypeFactory(recipe_prototype)
                    if default_factory_name ~= nil then
                        Model.setFactory(ModelRecipe, default_factory_name)
                    end
                end

                local default_beacons = User.getDefaultBeacons(ModelRecipe)
                if default_beacons ~= nil then
                    ModelRecipe.beacons = {}
                    for _, default_beacon in pairs(default_beacons) do
                        local beacon = Model.addBeacon(ModelRecipe, default_beacon.name, default_beacon.quality, default_beacon.combo, default_beacon.per_factory, default_beacon.per_factory_constant)
                        ModelBuilder.setBeaconModulePriority(beacon, ModelRecipe, default_beacon.module_priority)
                    end
                end
            else
                Model.setFactory(ModelRecipe, recipe_name)
                ModelRecipe.time = recipe_prototype:getEnergy(ModelRecipe.factory)
            end
        end


        ModelCompute.prepareBlockElements(block)
        
        block.children[ModelRecipe.id] = ModelRecipe
        
        if ModelRecipe.index == 0 then
            ModelBuilder.blockUpdateIcon(block)
        end

        return block, ModelRecipe
    end
end

-------------------------------------------------------------------------------
---Add a recipe into production block
---@param model ModelData
---@param block BlockData
---@param recipe RecipeData
---@param mode number
---@param index? number
function ModelBuilder.addRecipeCopyIntoProductionBlock(model, block, recipe, mode, index)
    if not recipe or block.children[recipe.id] ~= recipe then return end
    local new_recipe = ModelBuilder.copyRecipe(model, block, recipe)
    if not new_recipe then return end
    local recipe_prototype = RecipePrototype(recipe)
    if Player.hasFeatureQuality() and recipe_prototype.is_support_quality then
        if mode == 1 then
            -- quality up
            local next_quality = Player.getNextQualityPrototype(recipe.quality)
            if next_quality ~= nil then
                new_recipe.quality = next_quality.name
            end
        end
        if mode == 2 then
            -- quality down
            local previous_quality = Player.getPreviousQualityPrototype(recipe.quality)
            if previous_quality ~= nil then
                new_recipe.quality = previous_quality.name
            end
        end
    end
end

-------------------------------------------------------------------------------
---Move down block in the tree
---@param model ModelData
---@param parent BlockData
---@param block BlockData
---@param with_below boolean
function ModelBuilder.updateTreeBlockDown(model, parent, block, with_below)
    ModelBuilder.updateTreeChildDown(model, parent, block, with_below)
end

-------------------------------------------------------------------------------
---Move down block in the tree
---@param model ModelData
---@param parent BlockData
---@param block BlockData
---@param with_below boolean
function ModelBuilder.updateTreeBlockUp(model, parent, block, with_below)
    ModelBuilder.updateTreeChildUp(model, parent, block, with_below)
end

-------------------------------------------------------------------------------
---Move down child in the tree
---@param model ModelData
---@param block BlockData
---@param child RecipeData | BlockData
---@param with_below boolean
function ModelBuilder.updateTreeChildDown(model, block, child, with_below)
    if not child or block == model.block_root or block.children[child.id] ~= child then return end
    local parent = model.blocks[block.parent_id] or model.block_root
    if parent.children[block.id] ~= block then
        -- A legacy copy may have missing or stale parent IDs.
        ModelBuilder.rebuildParentBlockOfModel(model)
        parent = model.blocks[block.parent_id] or model.block_root
        if parent.children[block.id] ~= block then return end
    end
    local sorter = block.by_product == false and defines.sorters.block.reverse or defines.sorters.block.sort
    local moving = {}
    for _, entry in spairs(block.children, sorter) do
        if entry == child or #moving > 0 then
            if parent.children[entry.id] then return end
            moving[#moving + 1] = entry
            if not with_below then break end
        end
    end
    local offset = table.size(parent.children)
    for i, entry in ipairs(moving) do
        block.children[entry.id] = nil
        entry.index = offset + (parent.by_product == false and (#moving - i) or (i - 1))
        entry.parent_id = parent.id
        parent.children[entry.id] = entry
    end
    if not next(block.children) then
        ModelBuilder.blockChildRemove(model, parent, block)
    else
        table.reindex_list(block.children)
        ModelBuilder.blockUpdateIcon(block)
        ModelCompute.prepareBlockElements(block)
    end
    ModelCompute.prepareBlockElements(parent)
    
end

-------------------------------------------------------------------------------
---Move up child in the tree
---@param model ModelData
---@param block BlockData
---@param child RecipeData | BlockData
---@param with_below boolean
function ModelBuilder.updateTreeChildUp(model, block, child, with_below)
    if not child or block.children[child.id] ~= child then return end
    local new_block = Model.newBlock(model, child)
    new_block.index = child.index
    new_block.quality = child.quality
    new_block.parent_id = block.id
    new_block.unlinked = block.by_factory and true or false
    new_block.by_factory = block.by_factory
    new_block.by_product = block.by_product
    new_block.by_limit = block.by_limit
    model.blocks[new_block.id] = new_block
    local sorter = block.by_product == false and defines.sorters.block.reverse or defines.sorters.block.sort
    local moving = false
    for _, entry in spairs(block.children, sorter) do
        if entry == child then moving = true end
        if moving then
            block.children[entry.id] = nil
            new_block.children[entry.id] = entry
            entry.parent_id = new_block.id
            if not with_below then break end
        end
    end
    block.children[new_block.id] = new_block
    table.reindex_list(new_block.children)
    table.reindex_list(block.children)

    ModelCompute.prepareBlockElements(new_block)
    ---check si le block est independant
    ModelCompute.checkUnlinkedBlock(model, new_block)
end

-------------------------------------------------------------------------------
---Remove a model
---@param model_id string
function ModelBuilder.removeModel(model_id)
    storage.models[model_id] = nil
end

-------------------------------------------------------------------------------
---Update recipe production
---@param recipe table
---@param production number
function ModelBuilder.updateRecipeProduction(recipe, production)
    if recipe ~= nil then
        recipe.production = production
    end
end

-------------------------------------------------------------------------------
---Update recipe production
---@param recipe table
---@param spoilage number
function ModelBuilder.updateRecipeSpoilage(recipe, spoilage)
    if recipe ~= nil then
        recipe.spoilage_factor = spoilage
    end
end

-------------------------------------------------------------------------------
---Update recipe production
---@param block BlockData
---@param production number
function ModelBuilder.updateBlockChildrenProduction(block, production)
    if block ~= nil then
        for _, child in pairs(block.children) do
            child.production = production
        end
    end
end

-------------------------------------------------------------------------------
---Update a factory number
---@param recipe table
---@param value any
function ModelBuilder.updateFactoryNumber(recipe, value)
    if recipe ~= nil then
        if value == 0 then
            recipe.factory.input = nil
        else
            recipe.factory.input = value
        end
    end
end

-------------------------------------------------------------------------------
---Update a factory limit
---@param recipe table
---@param value any
function ModelBuilder.updateFactoryLimit(recipe, value)
    if recipe ~= nil then
        if value == 0 then
            recipe.factory.limit = nil
        else
            recipe.factory.limit = value
        end
    end
end

-------------------------------------------------------------------------------
---Update a factory
---@param recipe RecipeData
---@param fuel string | FuelData
function ModelBuilder.updateFuelFactory(recipe, fuel)
    if recipe ~= nil and fuel ~= nil then
        recipe.factory.fuel = fuel
    end
end

-------------------------------------------------------------------------------
---Convert factory modules to a prority module
---@param factory FactoryData
---@return ModuleData
function ModelBuilder.convertModuleToPriority(factory)
    return table.deepcopy(factory.modules or {})
end

-------------------------------------------------------------------------------
---Add a module to prority module
---@param factory FactoryData
---@param module_name string
---@param module_quality string
---@param module_max number
---@return ModuleData
function ModelBuilder.addModulePriority(factory, module_name, module_quality, module_max)
    local module_priority = ModelBuilder.convertModuleToPriority(factory)
    local free = EntityPrototype(factory):getModuleInventorySize() - Model.countModulesModel(factory)
    if free > 0 then
        local count = module_max and free or 1
        for _, priority in ipairs(module_priority) do
            if priority.name == module_name and (priority.quality or "normal") == (module_quality or "normal") then
                priority.amount = priority.amount + count
                return module_priority
            end
        end
        table.insert(module_priority, { name = module_name, quality = module_quality, amount = count })
    end
    return module_priority
end

-------------------------------------------------------------------------------
---Remove module priority
---@param factory table
---@param module_name string
---@param module_quality string
---@param module_max number
---@return table
function ModelBuilder.removeModulePriority(factory, module_name, module_quality, module_max)
    local module_priority = ModelBuilder.convertModuleToPriority(factory)
    for i = #module_priority, 1, -1 do
        local priority = module_priority[i]
        if priority.name == module_name and (priority.quality or "normal") == (module_quality or "normal") then
            if priority.amount > 1 and not module_max then
                priority.amount = priority.amount - 1
            else
                table.remove(module_priority, i)
            end
            if not module_max then break end
        end
    end
    return module_priority
end

-------------------------------------------------------------------------------
---Add a module in factory
---@param recipe RecipeData
---@param module_name string
---@param module_quality string
---@param module_max number
function ModelBuilder.addFactoryModule(recipe, module_name, module_quality, module_max)
    local module = ItemPrototype(module_name)
    if recipe ~= nil and module:native() ~= nil then
        if Player.checkFactoryLimitationModule(module:native(), recipe) == true then
            local module_priority = ModelBuilder.addModulePriority(recipe.factory, module_name, module_quality, module_max or false)
            ModelBuilder.setFactoryModulePriority(recipe, module_priority)
        end
    end
end

-------------------------------------------------------------------------------
---Set a module in factory
---@param recipe RecipeData
---@param module_name string
---@param module_value number
---@return boolean
function ModelBuilder.setFactoryModule(recipe, module_name, module_value)
    if recipe ~= nil then
        return ModelBuilder.setModuleModel(recipe.factory, { name = module_name, amount = module_value })
    end
    return false
end

-------------------------------------------------------------------------------
---Set a module priority
---@param element table
---@param module_priority ModuleData
function ModelBuilder.setModulePriority(element, module_priority)
    if element ~= nil then
        element.modules = {}
        for _, priority in pairs(module_priority or {}) do
            ModelBuilder.appendModuleModel(element, priority)
        end
    end
end

-------------------------------------------------------------------------------
---Set a module priority in factory
---@param module_priorities {[uint] : ModuleData}
---@param module_quality string
function ModelBuilder.setQualityModulePriority(module_priorities, module_quality)
    for _, module_priority in pairs(module_priorities) do
        module_priority.quality = module_quality
    end
end

-------------------------------------------------------------------------------
---Set a module priority in factory
---@param recipe RecipeData
---@param module_priority ModuleData
function ModelBuilder.setFactoryModulePriority(recipe, module_priority)
    if recipe ~= nil then
        recipe.factory.modules = {}
        if module_priority == nil then
            recipe.factory.module_priority = nil
        else
            recipe.factory.module_priority = table.deepcopy(module_priority)
            for _, priority in pairs(module_priority) do
                local module = ItemPrototype(priority.name):native()
                if module and Player.checkFactoryLimitationModule(module, recipe) then
                    ModelBuilder.appendModuleModel(recipe.factory, priority)
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
---Apply a module priority in factory
---@param recipe RecipeData
function ModelBuilder.applyFactoryModulePriority(recipe)
    if recipe ~= nil then
        local module_priority = recipe.factory.module_priority
        ModelBuilder.setFactoryModulePriority(recipe, module_priority)
    end
end

-------------------------------------------------------------------------------
---Apply a module priority in factory
---@param recipe RecipeData
function ModelBuilder.applyBeaconModulePriority(recipe)
    if recipe ~= nil then
        local beacons = recipe.beacons
        for index, beacon in ipairs(beacons) do
            local module_priority = beacon.module_priority
            ModelBuilder.setBeaconModulePriority(beacon, recipe, module_priority)
        end
    end
end

-------------------------------------------------------------------------------
---Set a module priority in beacon
---@param beacon FactoryData
---@param recipe RecipeData
---@param module_priorities {[uint] : ModulePriorityData}
function ModelBuilder.setBeaconModulePriority(beacon, recipe, module_priorities)
    if beacon ~= nil then
        beacon.modules = {}
        if module_priorities == nil then
            beacon.module_priority = nil
        else
            beacon.module_priority = table.deepcopy(module_priorities)
            for _, priority in pairs(module_priorities) do
                local module = ItemPrototype(priority.name):native()
                if module and Player.checkBeaconLimitationModule(beacon, recipe, module) then
                    ModelBuilder.appendModuleModel(beacon, priority)
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
---Set factory block
---@param block BlockData
---@param current_recipe RecipeData
function ModelBuilder.setFactoryBlock(block, current_recipe)
    if current_recipe ~= nil then
        local default_factory_mode = User.getParameter("default_factory_mode")
        local factory_name = current_recipe.factory.name
        for _, child in pairs(block.children) do
            if child.children == nil then -- not a block
                local recipe = child
                if recipe ~= current_recipe then
                    local prototype_recipe = RecipePrototype(recipe)
                    if default_factory_mode ~= "category" or prototype_recipe:getCategory() == RecipePrototype(current_recipe):getCategory() then
                        -- Paranoidal: match against the machines allowed for this recipe (they already pass the
                        -- ingredient limit); crafting_categories exist only on crafting machines, so drills/pumps never matched.
                        local is_match = false
                        for _, allowed_machine in pairs(prototype_recipe:getAllowedMachines()) do
                            if allowed_machine.name == factory_name then
                                is_match = true
                                break
                            end
                        end
                        if is_match == true then
                            local source = current_recipe.factory
                            Model.setFactory(recipe, source.name, source.quality, table.deepcopy(source.fuel), source.fuel_quality)
                            ModelBuilder.setFactoryModulePriority(recipe, current_recipe.factory.module_priority)
                        end
                    end
                end
            end
        end
    end
end

-- The block index excludes the root. Apply each whole-plan action to the
-- same tree that ModelCompute updates, including recipes directly on the root.
local function apply_to_line(block, current_recipe, apply)
    if not block or not current_recipe then return end
    apply(block, current_recipe)
    for _, child in pairs(block.children) do
        if Model.isBlock(child) then apply_to_line(child, current_recipe, apply) end
    end
end

-------------------------------------------------------------------------------
---Set factory line
---@param model ModelData
---@param current_recipe RecipeData
function ModelBuilder.setFactoryLine(model, current_recipe)
    apply_to_line(model.block_root, current_recipe, ModelBuilder.setFactoryBlock)
end

-------------------------------------------------------------------------------
---Set factory module block
---@param block BlockData
---@param current_recipe RecipeData
function ModelBuilder.setFactoryModuleBlock(block, current_recipe)
    if current_recipe ~= nil then
        for key, child in pairs(block.children) do
            if child.children == nil then
                local recipe = child
                if recipe ~= current_recipe then
                    local prototype_recipe = RecipePrototype(recipe)
                    if prototype_recipe:getCategory() == RecipePrototype(current_recipe):getCategory() then
                        ModelBuilder.setFactoryModulePriority(recipe, current_recipe.factory.module_priority)
                    end
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
---Set factory module line
---@param model ModelData
---@param current_recipe RecipeData
function ModelBuilder.setFactoryModuleLine(model, current_recipe)
    apply_to_line(model.block_root, current_recipe, ModelBuilder.setFactoryModuleBlock)
end

-------------------------------------------------------------------------------
---Set beacon block
---@param block BlockData
---@param current_recipe RecipeData
function ModelBuilder.setBeaconBlock(block, current_recipe)
    if current_recipe ~= nil then
        local default_beacon_mode = User.getParameter("default_beacon_mode")
        for key, child in pairs(block.children) do
            if child.children == nil then
                local recipe = child
                if recipe ~= current_recipe then
                    local prototype_recipe = RecipePrototype(recipe)
                    if default_beacon_mode ~= "category" or prototype_recipe:getCategory() == RecipePrototype(current_recipe):getCategory() then
                        recipe.beacons = {}
                        if current_recipe.beacons ~= nil then
                            for key, current_beacon in pairs(current_recipe.beacons) do
                                local beacon = Model.addBeacon(recipe, current_beacon.name, current_beacon.quality, current_beacon.combo,current_beacon.per_factory, current_beacon.per_factory_constant)
                                -- ! apply on child recipe not the current recipe
                                ModelBuilder.setBeaconModulePriority(beacon, recipe, current_beacon.module_priority)
                            end
                        end
                    end
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
---Set beacon line
---@param model ModelData
---@param current_recipe RecipeData
function ModelBuilder.setBeaconLine(model, current_recipe)
    apply_to_line(model.block_root, current_recipe, ModelBuilder.setBeaconBlock)
end

-------------------------------------------------------------------------------
---Set beacon module block
---@param block BlockData
---@param current_recipe RecipeData
function ModelBuilder.setBeaconModuleBlock(block, current_recipe)
    if current_recipe ~= nil and current_recipe.beacons ~= nil then
        for key, child in pairs(block.children) do
            if child.children == nil then
                local recipe = child
                if recipe ~= current_recipe and recipe.beacons ~= nil then
                    local prototype_recipe = RecipePrototype(recipe)
                    if prototype_recipe:getCategory() == RecipePrototype(current_recipe):getCategory()
                        and #recipe.beacons == #current_recipe.beacons then
                        for index, current_beacon in pairs(current_recipe.beacons) do
                            local beacon = recipe.beacons[index]
                            ModelBuilder.setBeaconModulePriority(beacon, recipe, current_beacon.module_priority)
                        end
                    end
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
---Set beacon module line
---@param model ModelData
---@param current_recipe RecipeData
function ModelBuilder.setBeaconModuleLine(model, current_recipe)
    apply_to_line(model.block_root, current_recipe, ModelBuilder.setBeaconModuleBlock)
end

-------------------------------------------------------------------------------
---Remove a module from factory
---@param recipe RecipeData
---@param module_name string
---@param module_quality string
---@param module_max number
function ModelBuilder.removeFactoryModule(recipe, module_name, module_quality, module_max)
    local module = ItemPrototype(module_name)
    if recipe ~= nil and module:native() ~= nil then
        local module_priority = ModelBuilder.removeModulePriority(recipe.factory, module_name, module_quality, module_max or false)
        ModelBuilder.setFactoryModulePriority(recipe, module_priority)
    end
end

-------------------------------------------------------------------------------
---Past model
---@param into_model ModelData
---@param into_block BlockData
---@param from_data ModelData | BlockData
function ModelBuilder.pastModel(into_model, into_block, from_data)
    if Model.isBlock(from_data) then
        ModelBuilder.copyBlock(into_model, into_block, from_data)
    else
        ModelBuilder.copyModel(into_model, from_data)
    end
end

-------------------------------------------------------------------------------
---Copy model
---@param into_model ModelData
---@param from_model ModelData
function ModelBuilder.copyModel(into_model, from_model)
    if from_model ~= nil then
        if from_model.parameters ~= nil then
            into_model.parameters = table.deepcopy(from_model.parameters)
        end
        into_model.block_root.name = from_model.block_root.name
        into_model.block_root.type = from_model.block_root.type
        into_model.group = from_model.group
        ModelBuilder.copyBlock(into_model, into_model.block_root, from_model.block_root)
    end
end

-- Pasting appends recipes, so keep explicit targets on the existing flows.
-- An explicit incoming target (even zero) still wins on the same descriptor.
local function copy_flows(previous, incoming)
    local copied = table.deepcopy(incoming)
    if not previous or not next(previous) then return copied end
    local pending = {}
    for _, flow in pairs(previous) do
        if flow.input ~= nil then pending[Product(flow):getTableKey()] = flow end
    end
    if next(pending) then
        for _, flow in pairs(copied) do
            if flow.input ~= nil then pending[Product(flow):getTableKey()] = nil end
        end
        -- saved_inputs re-keys these descriptors before solving. Don't use
        -- the old map key: legacy temperature ranges could share a bare name.
        for _, flow in pairs(pending) do table.insert(copied, flow) end
    end
    return copied
end

-------------------------------------------------------------------------------
---Copy block
---@param into_model ModelData
---@param into_block BlockData
---@param from_block BlockData
function ModelBuilder.copyBlock(into_model, into_block, from_block)
    if from_block ~= nil then
        local from_child_ids = {}
        for child_id, child in spairs(from_block.children, defines.sorters.block.sort) do
            table.insert(from_child_ids, child_id)
        end
        local child_index = table.size(into_block.children)
        for _, child_id in ipairs(from_child_ids) do
            child_index = child_index + 1
            local child = from_block.children[child_id]
            local is_block = Model.isBlock(child)
            if is_block then
                local new_block = Model.newBlock(into_model, child)
                new_block.index = child_index
                new_block.parent_id = into_block.id
                into_model.blocks[new_block.id] = new_block
                ModelBuilder.copyBlock(into_model, new_block, child)
                into_block.children[new_block.id] = new_block
            else
                -- Imports are staged: reject an unavailable recipe instead of
                -- committing the rest of a silently truncated graph.
                if not ModelBuilder.copyRecipe(into_model, into_block, child, child_index) then
                    error("Cannot copy missing recipe: " .. child.name)
                end
            end
        end
        if into_block ~= nil then
            table.reindex_list(into_block.children)
            into_block.infos = table.deepcopy(from_block.infos or {})
            into_block.quality = from_block.quality
            into_block.unlinked = from_block.unlinked
            into_block.by_factory = from_block.by_factory
            into_block.by_product = from_block.by_product
            into_block.by_limit = from_block.by_limit
            into_block.solver = from_block.solver
            into_block.consumer = from_block.consumer
            if from_block.products ~= nil then
                into_block.products = copy_flows(into_block.products, from_block.products)
            end
            if from_block.ingredients ~= nil then
                into_block.ingredients = copy_flows(into_block.ingredients, from_block.ingredients)
            end
            if from_block.products_linked ~= nil then
                into_block.products_linked = table.deepcopy(from_block.products_linked)
            end
            if from_block.contraints ~= nil then
                into_block.contraints = table.deepcopy(from_block.contraints)
            end
            
        end
    end
end

---Copy recipe
---@param model ModelData
---@param block BlockData
---@param recipe RecipeData
---@return RecipeData
function ModelBuilder.copyRecipe(model, block, recipe, child_index)
    local recipe_prototype = RecipePrototype(recipe)
    if recipe_prototype:native() ~= nil then
        local recipe_model = Model.newRecipe(model, recipe.name, recipe_prototype:getType())
        if child_index == nil then
            child_index = table.size(block.children)
        end
        recipe_model.index = child_index
        recipe_model.parent_id = block.id
        recipe_model.production = recipe.production or 1
        recipe_model.quality = recipe.quality
        recipe_model.consumer = recipe.consumer
        recipe_model.spoilage_factor = recipe.spoilage_factor
        if recipe.factory ~= nil then
            recipe_model.factory = ModelBuilder.copyFactory(recipe.factory)
        end
        if recipe.beacons ~= nil then
            recipe_model.beacons = {}
            for _, beacon in pairs(recipe.beacons) do
                table.insert(recipe_model.beacons, ModelBuilder.copyBeacon(beacon))
            end
        end

        if recipe.contraints ~= nil then
            recipe_model.contraints = table.deepcopy(recipe.contraints)
        end
        -- A direct copy appends at the next index. Bulk copying normalises
        -- the complete sibling list once, after all children have been added.
        block.children[recipe_model.id] = recipe_model
        return recipe_model
    end
    return nil
end

-- ImportValidator and appendModuleModel also accept a value or an implicit
-- single module. The effect, inventory and summary paths require amount.
local function copy_modules(entries)
    local modules = {}
    for _, entry in pairs(entries or {}) do
        local module = table.deepcopy(entry)
        module.amount = module.amount or module.value or 1
        modules[#modules + 1] = module
    end
    return modules
end

---Copy factory
---@param factory FactoryData
---@return FactoryData
function ModelBuilder.copyFactory(factory)
    local new_factory = Model.newFactory(factory.name)
    new_factory.quality = factory.quality
    new_factory.limit = factory.limit
    new_factory.fuel = table.deepcopy(factory.fuel)
    new_factory.fuel_quality = factory.fuel_quality
    new_factory.neighbour_bonus = factory.neighbour_bonus
    new_factory.input = factory.input
    new_factory.modules = copy_modules(factory.modules)
    if factory.module_priority ~= nil then
        new_factory.module_priority = copy_modules(factory.module_priority)
    end
    return new_factory
end

---Copy beacon
---@param beacon FactoryData
---@return FactoryData
function ModelBuilder.copyBeacon(beacon)
    local new_beacon = Model.newBeacon(beacon.name)
    new_beacon.quality = beacon.quality
    new_beacon.combo = beacon.combo or new_beacon.combo
    new_beacon.per_factory = beacon.per_factory or new_beacon.per_factory
    new_beacon.per_factory_constant = beacon.per_factory_constant or new_beacon.per_factory_constant
    new_beacon.modules = copy_modules(beacon.modules)
    if beacon.module_priority ~= nil then
        new_beacon.module_priority = copy_modules(beacon.module_priority)
    end
    return new_beacon
end

-------------------------------------------------------------------------------
---Set module model
---@param factory FactoryData
---@param new_module ModuleData
---@return boolean
function ModelBuilder.setModuleModel(factory, new_module)
    local previous = factory.modules
    factory.modules = {}
    if not ModelBuilder.appendModuleModel(factory, new_module) then
        factory.modules = previous
        return false
    end
    return not (previous and #previous == 1 and Model.compareModules(previous[1], factory.modules[1], true))
end

-------------------------------------------------------------------------------
---Append module model
---@param factory FactoryData
---@param new_module ModuleData
---@return boolean
function ModelBuilder.appendModuleModel(factory, new_module)
    local free = EntityPrototype(factory):getModuleInventorySize() - Model.countModulesModel(factory)
    local delta = math.min(free, new_module.amount or new_module.value or 1)
    if delta <= 0 then return false end
    factory.modules = factory.modules or {}
    for _, module in pairs(factory.modules) do
        if module.name == new_module.name and (module.quality or "normal") == (new_module.quality or "normal") then
            module.amount = module.amount + delta
            return true
        end
    end
    local copy = table.deepcopy(new_module)
    copy.amount = delta
    table.insert(factory.modules, copy)
    return true
end

-------------------------------------------------------------------------------
---Return current beacon if not exist initialise
---@param recipe RecipeData
---@return BeaconData
function ModelBuilder.getCurrentBeacon(recipe)
    if recipe.beacons == nil or #recipe.beacons == 0 then
        recipe.beacons = {}
        if recipe.beacon ~= nil then
            table.insert(recipe.beacons, recipe.beacon)
        else
            local new_beacon = Model.newBeacon()
            table.insert(recipe.beacons, new_beacon)
        end
    end
    local beacons = recipe.beacons
    local current_beacon_selection = User.getParameter("current_beacon_selection") or 1
    local beacon = nil
    if #beacons >= current_beacon_selection then
        beacon = beacons[current_beacon_selection]
    else
        User.setParameter("current_beacon_selection", 1)
        beacon = beacons[1]
    end
    return beacon
end

-------------------------------------------------------------------------------
---Update a beacon
---@param beacon BeaconData
---@param recipe RecipeData
---@param options table
function ModelBuilder.updateBeacon(beacon, recipe, options)
    if recipe ~= nil then
        if options.combo ~= nil then
            beacon.combo = options.combo
        end
        if options.per_factory ~= nil then
            beacon.per_factory = options.per_factory
        end
        if options.per_factory_constant ~= nil then
            beacon.per_factory_constant = options.per_factory_constant
        end
    end
end

-------------------------------------------------------------------------------
---Add a module in beacon
---@param beacon BeaconData
---@param recipe RecipeData
---@param module_name string
---@param module_quality string
---@param module_max number
function ModelBuilder.addBeaconModule(beacon, recipe, module_name, module_quality, module_max)
    local module = ItemPrototype(module_name)
    if recipe ~= nil and module:native() ~= nil then
        if Player.checkBeaconLimitationModule(beacon, recipe, module:native()) == true then
            local module_priority = ModelBuilder.addModulePriority(beacon, module_name, module_quality, module_max or false)
            ModelBuilder.setBeaconModulePriority(beacon, recipe, module_priority)
        end
    end
end

-------------------------------------------------------------------------------
---Remove a module in beacon
---@param beacon BeaconData
---@param recipe RecipeData
---@param module_name string
---@param module_quality string
---@param module_max number
function ModelBuilder.removeBeaconModule(beacon, recipe, module_name, module_quality, module_max)
    local module = ItemPrototype(module_name)
    if recipe ~= nil and module:native() ~= nil then
        local module_priority = ModelBuilder.removeModulePriority(beacon, module_name, module_quality, module_max or false)
        ModelBuilder.setBeaconModulePriority(beacon, recipe, module_priority)
    end
end

-------------------------------------------------------------------------------
---Update a product
---@param block BlockData
---@param product_name string
---@param quantity number
function ModelBuilder.updateProduct(block, product_name, quantity)
    if block ~= nil then
        local block_elements = block.products
        if block.by_product == false then
            block_elements = block.ingredients
        end
        if block_elements ~= nil and block_elements[product_name] ~= nil then
            block_elements[product_name].input = quantity
        end
    end
end

-------------------------------------------------------------------------------
---Update a production block option
---@param block BlockData
---@param option string
---@param value any
function ModelBuilder.updateProductionBlockOption(block, option, value)
    if block ~= nil then
        block[option] = value
        ---reset states
        for _, product in pairs(block.products) do
            product.state = 1
        end
        for _, ingredient in pairs(block.ingredients) do
            ingredient.state = 1
        end
    end
end

-------------------------------------------------------------------------------
---Rebuild parent of block
---@param model ModelData
function ModelBuilder.rebuildParentBlockOfModel(model)
    if model.block_root ~= nil then
        if model.block_root.children ~= nil then
            model.block_root.parent_id = model.id
            for _, subChild in pairs(model.block_root.children) do
                ModelBuilder.rebuildParentBlockOfBlock(model.block_root, subChild)
            end        
        end
    end
end

-------------------------------------------------------------------------------
---Rebuild parent of block
---@param parent BlockData
---@param child BlockData | RecipeData
function ModelBuilder.rebuildParentBlockOfBlock(parent, child)
    child.parent_id = parent.id
    if child.children ~= nil then
        for _, subChild in pairs(child.children) do
            ModelBuilder.rebuildParentBlockOfBlock(child, subChild)
        end        
    end
end

-------------------------------------------------------------------------------
---Remove a child of block
---@param model ModelData
---@param block BlockData
---@param child RecipeData | BlockData
function ModelBuilder.blockChildRemove(model, block, child)
    if child and block and block.children and block.children[child.id] == child then
        ModelBuilder.blockChildDeepRemove(model, child)
        block.children[child.id] = nil
        table.reindex_list(block.children)
        ---change block name
        ModelBuilder.blockUpdateIcon(block)
    end
end

-------------------------------------------------------------------------------
---Remove all child block of block
---@param model ModelData
---@param child RecipeData | BlockData
function ModelBuilder.blockChildDeepRemove(model, child)
    local is_block = Model.isBlock(child)
    if is_block and child ~= nil and child.children ~= nil then
        for _, subChild in pairs(child.children) do
            ModelBuilder.blockChildDeepRemove(model, subChild)
        end
    end
    model.blocks[child.id] = nil
end

-------------------------------------------------------------------------------
---Up a production recipe
---@param block BlockData
---@param recipe RecipeData
---@param step number
function ModelBuilder.blockChildUp(block, recipe, step)
    if block ~= nil and block.children ~= nil and recipe ~= nil then
        table.up_indexed_list(block.children, recipe.index, step)
        ---change block name
        ModelBuilder.blockUpdateIcon(block)
    end
end

-------------------------------------------------------------------------------
---Down a production recipe
---@param block BlockData
---@param recipe RecipeData
---@param step number
function ModelBuilder.blockChildDown(block, recipe, step)
    if block ~= nil and block.children ~= nil and recipe ~= nil then
        table.down_indexed_list(block.children, recipe.index, step)
        ---change block name
        ModelBuilder.blockUpdateIcon(block)
    end
end

-------------------------------------------------------------------------------
---Update block icon
---@param block BlockData
function ModelBuilder.blockUpdateIcon(block)
    if block ~= nil and block.children ~= nil then
        local first_recipe = Model.firstChild(block.children)
        if first_recipe ~= nil then
            block.name = first_recipe.name
            block.type = first_recipe.type
            block.quality = first_recipe.quality
        end
    end
end

-------------------------------------------------------------------------------
---Unlink a block
---@param block BlockData
function ModelBuilder.blockUnlink(block)
    if block ~= nil then
        block.unlinked = not (block.unlinked)
        -- TODO delete ?
        -- if not block.unlinked then
        --     for i, ingredient in pairs(block.ingredients) do
        --         ingredient.input = 0
        --         ingredient.count = 0
        --     end
        --     for i, product in pairs(block.products) do
        --         product.input = 0
        --         product.count = 0
        --     end
        -- end
    end
end

-------------------------------------------------------------------------------
---Update child contraint
---@param child RecipeData | BlockData
---@param contraint ContraintData
function ModelBuilder.updateChildContraint(child, contraint)
    if child ~= nil then
        if child.contraints == nil then child.contraints = {} end
        local product_key = Product(contraint.item):getTableKey()
        if child.contraints[product_key] ~= nil then
            if child.contraints[product_key].type == contraint.type then
                child.contraints[product_key] = nil
            else
                child.contraints[product_key] = contraint
            end
        else
            child.contraints[product_key] = contraint
        end
    end
end

-------------------------------------------------------------------------------
---Update recipe Neighbour Bonus
---@param recipe table
---@param value number
function ModelBuilder.updateRecipeNeighbourBonus(recipe, value)
    if recipe ~= nil then
        recipe.factory.neighbour_bonus = value
    end
end

return ModelBuilder
