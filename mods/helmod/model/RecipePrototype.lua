---
---Description of the module.
---@class RecipePrototype : Prototype
---@field object_name string
---@field lua_type string
---@field is_voider any
---@field is_support_quality boolean
---@field is_support_burned_quality boolean
---@field is_support_factory boolean
---@field is_customized boolean

---Reading LuaRecipePrototype.ingredients builds a new table on every call.
---Prototypes are fixed for the session, so the quality support is memoized per recipe name.
local recipe_quality_support_cache = {}

---@param lua_recipe LuaRecipePrototype
---@return boolean
local function recipeSupportsQuality(lua_recipe)
    local recipe_name = lua_recipe.name
    local supported = recipe_quality_support_cache[recipe_name]
    if supported == nil then
        supported = false
        local ingredients = lua_recipe.ingredients
        if ingredients ~= nil then
            for _, ingredient in pairs(ingredients) do
                if ingredient.type == "item" then
                    supported = true
                    break
                end
            end
        end
        recipe_quality_support_cache[recipe_name] = supported
    end
    return supported
end

RecipePrototype = newclass(Prototype, function(base, object, object_type)
    base.classname = "HMRecipePrototype"
    base.is_voider = nil
    base.is_support_quality = false
    base.is_support_fuel_quality = false
    base.is_support_factory = true
    base.is_customized = RecipePrototype.isCustomized(object)
    if object ~= nil then
        if type(object) == "string" then
            base.object_name = object
            base.lua_type = object_type
        elseif object.name ~= nil then
            base.object_name = object.name
            base.lua_type = object_type or object.type
        end
        if base.lua_type == nil or base.lua_type == defines.mod.recipes.recipe.name then
            local recipe = nil
            ---true when recipe is a game prototype (not a customized lua table)
            local is_game_prototype = false
            if base.is_customized then
                recipe = Player.getCustomizedRecipe(base.object_name)
            else
                recipe = Player.getRecipe(base.object_name)
                is_game_prototype = recipe ~= nil
            end
            if recipe == nil and base.object_name ~= nil then
                -- if recipe is null try find 
                recipe = Player.findFirstRecipe(base.object_name)
                is_game_prototype = recipe ~= nil
            end
            if recipe == nil and base.object_name ~= nil then
                recipe = Player.getCustomizedRecipe(base.object_name)
                base.is_customized = true
            end
            Prototype.init(base, recipe)
            base.lua_type = defines.mod.recipes.recipe.name
            if Player.hasFeatureQuality() and base.lua_prototype ~= nil then
                if is_game_prototype then
                    base.is_support_quality = recipeSupportsQuality(base.lua_prototype)
                elseif base.lua_prototype.ingredients ~= nil then
                    for _, ingredient in pairs(base.lua_prototype.ingredients) do
                        if ingredient.type == "item" then
                            base.is_support_quality = true
                            break
                        end
                    end
                end
            end
        elseif base.lua_type == defines.mod.recipes.burnt.name then
            Prototype.init(base, Player.getBurntRecipe(base.object_name))
        elseif base.lua_type == defines.mod.recipes.energy.name then
            Prototype.init(base, Player.getEnergyRecipe(base.object_name))
        elseif base.lua_type == defines.mod.recipes.resource.name then
            Prototype.init(base, Player.getResourceRecipe(base.object_name))
        elseif base.lua_type == defines.mod.recipes.fluid.name then
            Prototype.init(base, Player.getFluidRecipe(base.object_name))
        elseif base.lua_type == defines.mod.recipes.boiler.name then
            local recipe = Player.getBoilerRecipe(base.object_name)
            Prototype.init(base, recipe)
            base.input_fluid_name = recipe.input_fluid_name
            base.output_fluid_temperature = recipe.output_fluid_temperature
            base.output_fluid_name = recipe.output_fluid_name
        elseif base.lua_type == defines.mod.recipes.technology.name then
            Prototype.init(base, Player.getTechnology(base.object_name))
        elseif base.lua_type == defines.mod.recipes.rocket.name then
            local recipe = Player.getRocketRecipe(base.object_name, type(object) == "table" and object.factory or nil)
            Prototype.init(base, recipe)
        elseif base.lua_type == defines.mod.recipes.agricultural.name then
            Prototype.init(base, Player.getAgriculturalRecipe(base.object_name))
        elseif base.lua_type == defines.mod.recipes.spoiling.name then
            Prototype.init(base, Player.getSpoilableRecipe(base.object_name))
            base.is_support_factory = false
            if Player.hasFeatureQuality() then
                base.is_support_quality = true
            end
        elseif base.lua_type == defines.mod.recipes.constant.name then
            Prototype.init(base, Player.getCustomizedRecipe(base.object_name))
            base.is_support_quality = false
            base.is_support_factory = false
        else
            Prototype.init(base, Player.getCustomizedRecipe(base.object_name))
            base.is_support_factory = false
            base.is_customized = true
        end
        if base.lua_prototype == nil then
            Logging:error("HMRecipePrototype", "recipe not found", type(object), object)
            Logging:line("HMRecipePrototype", 3)
            Logging:line("HMRecipePrototype", 4)
            Logging:line("HMRecipePrototype", 5)
            Logging:line("HMRecipePrototype", 6)
        end
    end
end)

local function fluid_rows(rows)
    local fluids = {}
    for _, row in ipairs(rows or {}) do
        if row.type == "fluid" then fluids[#fluids + 1] = row end
    end
    return fluids
end

local function fits_fluid_role(rows, boxes, filters_apply)
    if #rows > #boxes then return false end
    local assigned = {}
    local function assign(row, seen)
        local index = row.fluidbox_index or 0
        for i, box in ipairs(boxes) do
            if not seen[i] and (index == 0 or index == i)
                and (not filters_apply or not box.filter or box.filter.name == row.name) then
                seen[i] = true
                if not assigned[i] or assign(assigned[i], seen) then
                    assigned[i] = row
                    return true
                end
            end
        end
        return false
    end
    for _, row in ipairs(rows) do
        if not assign(row, {}) then return false end
    end
    return true
end

-- Runtime fluidbox prototypes carry roles and entity indices. Fuel boxes do not serve recipes.
local function fits_recipe(machine, recipe_name, inputs, outputs)
    local fixed_recipe = machine.fixed_recipe
    if fixed_recipe and fixed_recipe.name ~= recipe_name then return false end
    if #inputs == 0 and #outputs == 0 then return true end

    local energy_source = machine.fluid_energy_source_prototype
    local fuel = energy_source and energy_source.fluid_box
    local spent = energy_source and energy_source.output_fluid_box
    local in_boxes, out_boxes = {}, {}
    for _, box in ipairs(machine.fluidbox_prototypes or {}) do
        if (not fuel or box.index ~= fuel.index) and (not spent or box.index ~= spent.index) then
            if box.production_type == "input" then in_boxes[#in_boxes + 1] = box end
            if box.production_type == "output" then out_boxes[#out_boxes + 1] = box end
        end
    end
    -- The API explicitly ignores prototype filters on assembling machines.
    local filters_apply = machine.type ~= "assembling-machine"
    return fits_fluid_role(inputs, in_boxes, filters_apply) and fits_fluid_role(outputs, out_boxes, filters_apply)
end

--- Return allowed machines
---@return table
function RecipePrototype:getAllowedMachines()
    local all_productions = {}
    if self.lua_type == defines.mod.recipes.energy.name then
        all_productions[self.lua_prototype.name] = self.lua_prototype
    elseif self.lua_type == defines.mod.recipes.boiler.name then
        all_productions = Player.getBoilersForRecipe(self)
    elseif self.lua_type == defines.mod.recipes.fluid.name then
        all_productions = Player.getOffshorePumps(self.lua_prototype.name)
    else
        local recipe_ingredient_count = self:getIngredientCount()
        local recipe_native = self.lua_type == defines.mod.recipes.recipe.name
            and self.lua_prototype ~= nil and self.lua_prototype.object_name == "LuaRecipePrototype"
        local fluid_inputs = recipe_native and fluid_rows(self:getRawIngredients())
        local fluid_outputs = recipe_native and fluid_rows(self:getRawProducts())
        local all_ready = {}
        local categories = self:getAllCategories()
        local categories_machines = Player.getCategoriesMachines()
        for _, category in pairs(categories) do
            local productions = categories_machines[category]
            if productions ~= nil then
                for _, production in pairs(productions) do
                    if all_ready[production.name] == nil  then
                        local is_valid = false
                        local factory_prototype = EntityPrototype(production)
                        local factory_ingredient_count = factory_prototype:getIngredientCount()
                        --- check ingredient limitation
                        if factory_ingredient_count >= recipe_ingredient_count then
                            is_valid = not recipe_native
                                or fits_recipe(factory_prototype:native(), self.lua_prototype.name, fluid_inputs, fluid_outputs)
                        end
                        -- Also filter previously cached machine lists when opening an old plan.
                        if self.lua_type == defines.mod.recipes.rocket.name and not Player.getRocketPartRecipe(production) then
                            is_valid = false
                        end
                        --- check mineable require
                        if self.lua_prototype.name ~= nil and self.lua_type == defines.mod.recipes.resource.name then
                            local lua_entity_filter = Player.getEntityPrototype(self.lua_prototype.name)
                            if lua_entity_filter ~= nil then
                                if production.resource_categories ~= nil and not (production.resource_categories[lua_entity_filter.resource_category]) then
                                    is_valid = false
                                elseif lua_entity_filter.mineable_properties and lua_entity_filter.mineable_properties.required_fluid then
                                    local fluidboxes = factory_prototype:getFluidboxPrototypes()
                                    if #fluidboxes == 0 then
                                        is_valid = false
                                    end
                                end
                            end
                        end
                        if is_valid == true then
                            table.insert(all_productions, production)
                            all_ready[production.name] = true
                        end
                    end
                end
            end
        end
    end
    return all_productions
end

-------------------------------------------------------------------------------
---Check customized
---@param object table --prototype
---@return boolean
function RecipePrototype.isCustomized(object)
    return object.name ~= nil and string.find(object.name, defines.mod.recipe_customized_prefix, 0, true)
end

-------------------------------------------------------------------------------
---Try to find prototype
---@param object table --prototype
---@return RecipePrototype
function RecipePrototype.find(object)
    local object_name = nil
    if type(object) == "string" then
        object_name = object
    elseif object.name ~= nil then
        object_name = object.name
    end
    local lua_prototype = Player.getPlayerRecipe(object_name)
    local lua_type = defines.mod.recipes.recipe.name
    if lua_prototype == nil then
        lua_prototype = Player.getPlayerTechnology(object_name)
        lua_type = defines.mod.recipes.technology.name
    end
    if lua_prototype == nil then
        lua_prototype = Player.getEntityPrototype(object_name)
        lua_type = defines.mod.recipes.resource.name
    end
    if lua_prototype == nil then
        lua_prototype = Player.getFluidPrototype(object_name)
        lua_type = defines.mod.recipes.fluid.name
    end
    return RecipePrototype(lua_prototype, lua_type)
end

-------------------------------------------------------------------------------
---Return support factory
---@return boolean
function RecipePrototype:isSupportFactory()
    return self.is_support_factory
end

-------------------------------------------------------------------------------
---Return type Prototype
---@return string
function RecipePrototype:getType()
    return self.lua_type
end

-------------------------------------------------------------------------------
---Return Allowed Effects
---@return table
function RecipePrototype:getAllowedEffects()
    if self.lua_prototype == nil then return {} end
    if self.lua_prototype.object_name == "LuaTechnologyPrototype" then return {} end
    return self.lua_prototype.allowed_effects
end

-------------------------------------------------------------------------------
---Return Allowed Effects
---@return table | nil
function RecipePrototype:getAllowedEffectMessage(effect_name)
    if self.lua_prototype == nil then return nil end
    if self.lua_prototype.object_name == "LuaTechnologyPrototype" then return nil end
    if self.lua_prototype.effect_limitation_messages ~= nil then
        local message_name = string.format("allow_%s_message", effect_name)
        local effect_limitation_messages = self.lua_prototype.effect_limitation_messages
        return effect_limitation_messages[message_name]
    else
        local message_name = string.format("item-limitation.%s-effect", effect_name)
        return {message_name}
    end
end

-------------------------------------------------------------------------------
---Return Allowed Module Categories
---@return table
function RecipePrototype:getAllowedModuleCategories()
    if self.lua_prototype == nil then return nil end
    if self.lua_prototype.object_name == "LuaTechnologyPrototype" then return nil end
    return self.lua_prototype.allowed_module_categories
  end

  -------------------------------------------------------------------------------
---Return if recipe void ingredient
---for flare stack/clarifier ect...
---@return boolean
function RecipePrototype:isVoid()
    if self.is_voider == nil then self:getProducts() end
    return self.is_voider
end

-------------------------------------------------------------------------------
---Return category of Prototype
---@return string
function RecipePrototype:getCategory()
    if defines.mod.recipes[self.lua_type] ~= nil and defines.mod.recipes[self.lua_type].category ~= nil then
        return defines.mod.recipes[self.lua_type].category
    end
    local lua_prototype = self.lua_prototype
    if lua_prototype ~= nil then
        if lua_prototype.object_name ~= nil then
            -- Factorio 2.1: game recipes list their categories; the first one is the main category.
            local categories = lua_prototype.categories
            return categories and categories[1] or "crafting"
        end
        -- Helmod's own recipe tables (boiler, customized, ...) keep a single category field.
        return lua_prototype.category or "crafting"
    end
    return nil
end

-------------------------------------------------------------------------------
---Return additonnal categories of Prototype
---@return {[uint]:string}
function RecipePrototype:getAdditionnalCategories()
    if self.lua_type == defines.mod.recipes.technology.name then
        return {}
    end
    if self.lua_prototype ~= nil then
        -- Factorio 2.1: additional_categories were merged into categories (after the main one).
        local categories = self.lua_prototype.categories or {}
        local additional = {}
        for i = 2, #categories do additional[#additional + 1] = categories[i] end
        return additional
    end
    return {}
end

-------------------------------------------------------------------------------
---Return additonnal categories of Prototype
---@return {[uint]:string}
function RecipePrototype:getAllCategories()
    if self.lua_prototype ~= nil then
        local categories = self:getAdditionnalCategories()
        local category = self:getCategory()
        table.insert(categories, 1, category)
        return categories
    end
    return {}
end

local function quality_name(id)
    if type(id) == "string" then return id end
    return id and id.name
end

-- A fixed grade wins even over the selected recipe grade. Disabling just the
-- roll still lets a higher-quality input determine the result.
local function fixed_grade(product)
    local minimum = quality_name(product.quality_min)
    if minimum and minimum == quality_name(product.quality_max) then return minimum end
end

-- Combine expected yields only after applying each row's own exclusion. When
-- two different rolls reach the same grade, include their shares exactly once.
local function combined_product(left, right)
    local a, b = Product(left), Product(right)
    local amount = a:getAmount() + b:getAmount()
    local eligible = a:getBonusAmount() * (left.quality_probality or 1)
        + b:getBonusAmount() * (right.quality_probality or 1)
    return {
        type = right.type, name = right.name, quality = right.quality,
        temperature = right.temperature, minimum_temperature = right.minimum_temperature,
        maximum_temperature = right.maximum_temperature, amount = amount,
        ignored_by_productivity = math.max(0, amount - eligible)
    }
end

-------------------------------------------------------------------------------
---Return products array of Prototype (duplicates are combined into one entry)
---@param factory table
---@param defer_grades boolean? Keep differently graded rolls apart for getQualityProducts.
---@return table
function RecipePrototype:getProducts(factory, defer_grades)
    local raw_products = self:getRawProducts(factory)
    ---if recipe is a voider
    if #raw_products == 1 and Product(raw_products[1]):getElementAmount() == 0 then
        self.is_voider = true
        return {}
    else
        self.is_voider = false
    end
    local factory_prototype = EntityPrototype(factory)
    local lua_products = {}
    for r, raw_product in pairs(raw_products) do
        local product = Product(raw_product)
        local product_id = raw_product.type .. "/" .. product:getTableKey()
        if defer_grades and raw_product.type == "item"
                and (raw_product.affected_by_quality == false or fixed_grade(raw_product)) then
            product_id = r -- numeric roll index, separate from the string keys of ordinary products
        end
        if lua_products[product_id] ~= nil then
            lua_products[product_id] = combined_product(lua_products[product_id], raw_product)
        else
            lua_products[product_id] = raw_product
        end
        if self.lua_type == defines.mod.recipes.burnt.name and raw_product.type == "item" then
            local item = ItemPrototype(raw_product.name)
            local burnt_result = item:getBurntResult()
            if burnt_result ~= nil then
                local burnt_id = burnt_result.type .. "/" .. burnt_result.name
                lua_products[burnt_id] = { type = burnt_result.type, name = burnt_result.name,
                    amount = lua_products[product_id].amount }
            end
        end
        if factory ~= nil and factory_prototype:getType() == defines.mod.recipes.boiler.name then
            local fluid_name = "steam"
            local fluid_production = factory_prototype:getFluidProductionFilter()
            if fluid_production ~= nil and fluid_production.name ~= nil then
                fluid_name = fluid_production.name
            end
            if lua_products[product_id] ~= nil and fluid_name == raw_product.name then
                local amount = factory_prototype:getFluidProductionOfBoiler()
                lua_products[product_id].amount = amount
                lua_products[product_id].temperature = factory_prototype:getTargetTemperature()
            end
        end
    end

    ---convert map to array
    local raw_products = {}
    for _, lua_product in pairs(lua_products) do
        table.insert(raw_products, lua_product)
    end

    if self.lua_type == defines.mod.recipes.energy.name then
        if factory_prototype:getType() == "reactor" then
            local bonus = factory_prototype:getNeighbourBonus()
            for _, raw_product in pairs(raw_products) do
                if raw_product.name == "steam-heat" then
                    raw_product.amount = raw_product.amount * (1 + bonus)
                end
            end
        end
    end

    ---insert burnt
    if factory ~= nil and factory_prototype:getEnergyType() == "burner" then
        local energy_prototype = factory_prototype:getEnergySource()
        local fuel_count = energy_prototype and energy_prototype:getFuelCount()
        if fuel_count then
            if fuel_count.type == "item" then
                local item = ItemPrototype(fuel_count.name)
                local burnt_result = item:getBurntResult()
                if burnt_result ~= nil then
                    local factor = 1
                    if self.lua_type ~= defines.mod.recipes.energy.name then
                        local consumption_effect = 1
                        if factory.effects ~= nil then
                            consumption_effect = 1 + (factory.effects.consumption or 0)
                        end
                        local speed = factory.speed or 1
                        factor = self:getEnergy(factory) * consumption_effect / (speed > 0 and speed or 1)
                    end
                    table.insert(raw_products,
                        { type = "item", name = burnt_result.name, amount = fuel_count.count * factor,
                            catalyst_amount = fuel_count.count * factor, burnt = true,
                            quality = factory.fuel_quality or "normal" })
                end
            end
        end
    end
    return raw_products
end

-------------------------------------------------------------------------------
---Return products array of Prototype
---@param factory table
---@param quality string
---@return table
function RecipePrototype:getQualityProducts(factory, quality)
    local raw_products = self:getProducts(factory, true)
    if quality == nil then
        quality = "normal"
    end
    -- can't do use greater quality
    if self.is_support_quality == false then
        quality = "normal"
    end
    local lua_quality = Player.getQualityPrototype(quality)
    local quality_effect = 0 
    if factory ~= nil and factory.effects ~= nil then
        quality_effect = factory.effects.quality or 0
    end

    if quality_effect > 0 and self.lua_type == defines.mod.recipes.recipe.name then
        local allowed = self:getAllowedEffects()
        if allowed and allowed.quality == false then quality_effect = 0 end
    end
    local probability_results = ModelCompute.computeQualityProbability(lua_quality, quality_effect)
    if probability_results == nil then return raw_products end
    local quality_products, indices = {}, {}
    local function add_grade(raw_product, grade, probability)
        if probability <= 0 then return end -- a guaranteed upgrade has no base-grade flow
        local result = table.deepcopy(raw_product)
        result.quality, result.quality_probality = grade, probability
        local grades = indices[result.name]
        if not grades then grades = {}; indices[result.name] = grades end
        local index = grades[grade]
        if index then
            quality_products[index] = combined_product(quality_products[index], result)
        else
            grades[grade] = #quality_products + 1
            quality_products[#quality_products + 1] = result
        end
    end
    for _, raw_product in ipairs(raw_products) do
        if raw_product.type == "item" and not raw_product.burnt then
            local fixed = fixed_grade(raw_product)
            if fixed or raw_product.affected_by_quality == false then
                add_grade(raw_product, fixed or quality, 1)
            else
                for i = 0, #probability_results do
                    local roll = probability_results[i]
                    add_grade(raw_product, roll.name, roll.probability)
                end
            end
        else
            quality_products[#quality_products + 1] = raw_product
        end
    end
    return quality_products
end

-------------------------------------------------------------------------------
---Return ingredients array of Prototype
---@param factory table
---@param quality string
---@return table
function RecipePrototype:getQualityIngredients(factory, quality)
    local raw_ingredients = self:getIngredients(factory)
    for _, raw_ingredient in pairs(raw_ingredients) do
        if raw_ingredient.type == "item" then
            if raw_ingredient.burnt then
                raw_ingredient.quality = factory and factory.fuel_quality or "normal"
            elseif self.is_support_quality == true then
                raw_ingredient.quality = quality
            end
        end
    end
    return raw_ingredients
end

-------------------------------------------------------------------------------
---Return products array of Prototype (may contain duplicate products)
---@param factory table
---@return table
function RecipePrototype:getRawProducts(factory)
    if self.lua_prototype ~= nil then
        if self.lua_type == defines.mod.recipes.energy.name then
            return self:getEnergyProducts(factory)
        elseif self.lua_type == defines.mod.recipes.technology.name then
            return { { name = self.lua_prototype.name, type = "technology", amount = 1 } }
        else
            return self.lua_prototype.products
        end
    end
    return {}
end

-------------------------------------------------------------------------------
---Return products array of Prototype (may contain duplicate products)
---@param factory table
---@return table
function RecipePrototype:getEnergyProducts(factory)
    if self.lua_prototype ~= nil then
        local products = {}
        local prototype
        if factory ~= nil then
            prototype = EntityPrototype(factory)
        else
            prototype = EntityPrototype(self.lua_prototype.name)
        end
        local prototype_type = prototype:getType()
        if prototype_type == "solar-panel" or prototype_type == "electric-energy-interface" then
            local amount = prototype:getEnergyProduction()
            if amount > 0 then
                local product = { name = "energy", type = "energy", amount = amount }
                table.insert(products, product)
            end
        elseif prototype_type == "accumulator" then
            local energy_prototype = prototype:getEnergySource()
            local capacity = energy_prototype:getBufferCapacity()
            ---vanilla day=25000,dusk=5000,night=2500,dawn=5000
            local day, dusk, night, dawn = Player.getGameDay()
            local t1 = day - dusk - night - dawn
            local t2 = night
            local t3 = (dusk + dawn) / 2
            local T = day
            ---E_acc = P * (t2 + t2 + 2 * (t3 * P/P')) / 2 = P * (t2 + t3*P/P')
            ---P' = P * T / (t1 + t3)
            ---@see https://forums.factorio.com/viewtopic.php?f=5&t=5594
            local R = 60 / (t2 + t3 * (t1 + t3) / T)
            local amount = capacity * R

            local product = { name = "energy", type = "energy", amount = amount }
            table.insert(products, product)
        elseif prototype_type == "generator" or prototype_type == "burner-generator" then
            local amount = prototype:getEnergyProduction()
            local product = { name = "energy", type = "energy", amount = amount }
            table.insert(products, product)
        elseif prototype_type == "reactor" then
            local amount = prototype:getEnergyProduction()
            local product = { name = "steam-heat", type = "energy", amount = amount }
            table.insert(products, product)
        elseif prototype_type == "fusion-reactor" then
            local fluid_name = "fusion-plasma"
            local fluid_production = prototype:getFluidProductionFilter()
            if fluid_production ~= nil and fluid_production.name ~= nil then
                fluid_name = fluid_production.name
            end
            if fluid_name ~= nil then
                local amount = prototype:getFluidProductionFusionReactor()
                local product = { name = fluid_name, type = "fluid", amount = amount }
                table.insert(products, product)
            end
        elseif prototype_type == "fusion-generator" then
            -- value per tick
            local amount = prototype:getMaxEnergyProduction() * 60
            local product = { name = "energy", type = "energy", amount = amount }
            table.insert(products, product)

            if prototype_type == "fusion-generator" then
                local fluid_name = "fluoroketone-hot"
                local fluid_consumption = prototype:getFluidProductionFilter()
                if fluid_consumption ~= nil and fluid_consumption.name ~= nil then
                    fluid_name = fluid_consumption.name
                end
                if fluid_name ~= nil then
                    local amount = prototype:getFluidConsumptionFusionGenerator()
                    local ingredient = { name = fluid_name, type = "fluid", amount = amount }
                    table.insert(products, ingredient)
                end
            end
        end
        return products
    end
    return {}
end

-------------------------------------------------------------------------------
---Return products array of Prototype (may contain duplicate products)
---@param factory table
---@return table
function RecipePrototype:getRawIngredients(factory)
    if self.lua_prototype ~= nil then
        if self.lua_type == defines.mod.recipes.technology.name then
            return self.lua_prototype.research_unit_ingredients
        elseif self.lua_type == defines.mod.recipes.energy.name then
            local ingredients = {}
            local prototype
            if factory ~= nil then
                prototype = EntityPrototype(factory)
            else
                prototype = EntityPrototype(self.lua_prototype.name)
            end
            local prototype_type = prototype:getType()

            if prototype_type == "accumulator" then
                local energy_prototype = prototype:getEnergySource()
                local capacity = energy_prototype:getBufferCapacity()
                ---vanilla day=25000,dusk=5000,night=2500,dawn=5000
                local day, dusk, night, dawn = Player.getGameDay()
                local t1 = day - dusk - night - dawn
                local t2 = night
                local t3 = (dusk + dawn) / 2
                local T = day
                ---E_acc = P * (t2 + t2 + 2 * (t3 * P/P')) / 2 = P * (t2 + t3*P/P')
                ---P' = P * T / (t1 + t3)
                ---@see https://forums.factorio.com/viewtopic.php?f=5&t=5594
                local R = 60 / (t2 + t3 * (t1 + t3) / T)
                local amount = capacity * R * T / (t1 + t3)
                local ingredient = { name = "energy", type = "energy", amount = amount }
                table.insert(ingredients, ingredient)
            end

            local energy_type = prototype:getEnergyTypeInput()
            if prototype_type  ~= "accumulator" and energy_type == "electric" then
                local amount = prototype:getEnergyConsumption()
                if amount > 0 then
                    local ingredient = { name = "energy", type = "energy", amount = amount }
                    table.insert(ingredients, ingredient)
                end
            elseif energy_type == "heat" then
                local amount = prototype:getEnergyConsumption()
                local ingredient = { name = "steam-heat", type = "energy", amount = amount }
                table.insert(ingredients, ingredient)
            end

            if prototype_type == "fusion-reactor" then
                local fluid_name = "fluoroketone-cold"
                local fluid_production = prototype:getFluidConsumptionFilter()
                if fluid_production ~= nil and fluid_production.name ~= nil then
                    fluid_name = fluid_production.name
                end
                if fluid_name ~= nil then
                    local amount = prototype:getFluidProductionFusionReactor()
                    local product = { name = fluid_name, type = "fluid", amount = amount }
                    table.insert(ingredients, product)
                end
                local amount = prototype:getEnergyConsumption()
                if amount > 0 then
                    local ingredient = { name = "energy", type = "energy", amount = amount }
                    table.insert(ingredients, ingredient)
                end
            end

            if prototype_type == "fusion-generator" then
                local fluid_name = "fusion-plasma"
                local fluid_consumption = prototype:getFluidConsumptionFilter()
                if fluid_consumption ~= nil and fluid_consumption.name ~= nil then
                    fluid_name = fluid_consumption.name
                end
                if fluid_name ~= nil then
                    local amount = prototype:getFluidConsumptionFusionGenerator()
                    local ingredient = { name = fluid_name, type = "fluid", amount = amount }
                    table.insert(ingredients, ingredient)
                end
            end

            return ingredients
        else
            return self.lua_prototype.ingredients
        end
    end
    return {}
end

-------------------------------------------------------------------------------
---Return solid ingredient number of Prototype
---@return number
function RecipePrototype:getIngredientCount()
    local count = 0
    local ingredients = self:getIngredients()
    if self.lua_prototype ~= nil and ingredients ~= nil then
        for _, lua_ingredient in pairs(ingredients) do
            if Product(lua_ingredient):getType() == "item" then
                count = count + 1
            end
        end
    end
    return count
end

function RecipePrototype:getRocketPenalty(factory)
    local factory_prototype = EntityPrototype(factory)
    local rocket_prototype = factory_prototype:native()
    local part = rocket_prototype and rocket_prototype.fixed_recipe
    local factory_speed = factory and factory.speed_total or 0
    if not part or factory_speed <= 0 then return 1 end
    local cycles_time = part.energy * rocket_prototype.rocket_parts_required / factory_speed
    cycles_time = cycles_time / (1 + factory.effects.productivity)
    local total_time = defines.constant.rocket_deploy_delay + cycles_time 
    local factor = cycles_time / total_time
    return factor
end

function RecipePrototype:getRocketEnergy(factory)
    local silo = factory and EntityPrototype(factory):native()
    local part = silo and silo.fixed_recipe
    if not part then return 0 end
    return part.energy * silo.rocket_parts_required
end

-------------------------------------------------------------------------------
---Return ingredients array of Prototype
---@param factory table
---@return table
function RecipePrototype:getIngredients(factory)
    local raw_ingredients = self:getRawIngredients(factory) or {}
    -- Synthetic recipes own their lists, unlike the fresh array returned by
    -- LuaRecipePrototype. Never retain one machine's fuel/parts on the next call.
    if self.lua_type ~= defines.mod.recipes.recipe.name or self.is_customized then
        raw_ingredients = table.deepcopy(raw_ingredients)
    end
    if self.lua_prototype ~= nil and factory ~= nil then
        local factory_prototype = EntityPrototype(factory)
        local energy_prototype = factory_prototype:getEnergySource()
        local energy_type = factory_prototype:getEnergyTypeInput()

        if factory_prototype:getType() == "offshore-pump" then
            return {}
        end

        if self.lua_type == defines.mod.recipes.boiler.name then
            local fluid_name = "water"
            local fluid_consumption = factory_prototype:getFluidConsumptionFilter()
            if fluid_consumption ~= nil and fluid_consumption.name ~= nil then
                fluid_name = fluid_consumption.name
            end
            if fluid_name ~= nil then
                local amount = factory_prototype:getFluidConsumptionOfBoiler()
                local ingredient = { name = fluid_name, type = "fluid", amount = amount }
                raw_ingredients = {}
                table.insert(raw_ingredients, ingredient)
            end
        end

        if self.lua_type == defines.mod.recipes.rocket.name then
            local silo = factory_prototype:native()
            local part = silo and silo.fixed_recipe
            if part then
                for _, ingredient in pairs(part.ingredients) do
                    ingredient.amount = ingredient.amount * silo.rocket_parts_required
                    table.insert(raw_ingredients, ingredient)
                end
            end
        elseif self.lua_type ~= defines.mod.recipes.energy.name then
            local consumption_effect = 1
            local factory_speed = 1
            if factory ~= nil then
                if factory.effects ~= nil then
                    consumption_effect = 1 + (factory.effects.consumption or 0)
                end
                factory_speed = factory.speed or 1
                if factory_speed == 0 then
                    factory_speed = 1
                end
            end
            ---recipe
            if energy_type == "burner" then
                local fuel_count = energy_prototype and energy_prototype:getFuelCount()
                if fuel_count then
                    local factor = self:getEnergy(factory) * consumption_effect / factory_speed
                    local burner_ingredient = { name = fuel_count.name, type = fuel_count.type,
                        amount = fuel_count.count * factor, burnt = true }
                    table.insert(raw_ingredients, burner_ingredient)
                    if fuel_count.type == "item" then
                        self.is_support_fuel_quality = true
                    end
                end
            elseif energy_type == "heat" then
                local amount = factory_prototype:getEnergyConsumption()
                local factor = self:getEnergy() * consumption_effect / factory_speed
                local ingredient = { name = "steam-heat", type = "energy", amount = amount * factor }
                table.insert(raw_ingredients, ingredient)
            elseif energy_type == "fluid" then
                local fluid_fuel = factory_prototype:getFluidFuelPrototype()
                if fluid_fuel ~= nil and fluid_fuel:native() ~= nil then
                    local amount = factory_prototype:getFluidConsumption()
                    local factor = self:getEnergy() * consumption_effect / factory_speed
                    local burner_ingredient = { name = fluid_fuel:native().name, type = "fluid", amount = amount * factor,
                        burnt = true, temperature = fluid_fuel.temperature }
                    table.insert(raw_ingredients, burner_ingredient)
                end
            end

        else
            ---recipe energy
            if energy_type == "burner" then
                local fuel_count = energy_prototype and energy_prototype:getFuelCount()
                if fuel_count then
                    local factor = self:getEnergy(factory)
                    local burner_ingredient = { name = fuel_count.name, type = fuel_count.type,
                        amount = fuel_count.count * factor, burnt = true }
                    table.insert(raw_ingredients, burner_ingredient)
                end
            elseif energy_type == "fluid" then
                local fluid_fuel = factory_prototype:getFluidFuelPrototype()
                if fluid_fuel ~= nil and fluid_fuel:native() ~= nil then
                    local amount = factory_prototype:getFluidConsumption()
                    local factor = self:getEnergy()
                    local burner_ingredient = { name = fluid_fuel:native().name, type = "fluid", amount = amount * factor,
                        burnt = true, temperature = fluid_fuel.temperature }
                    table.insert(raw_ingredients, burner_ingredient)
                end
            end
        end
    end
    return raw_ingredients
end

-------------------------------------------------------------------------------
---Return energy of Prototype
---@param factory? table
---@return number
function RecipePrototype:getEnergy(factory)
    if self.lua_prototype ~= nil then
        if self.lua_type == defines.mod.recipes.energy.name then
            return 1
        elseif self.lua_type == defines.mod.recipes.technology.name then
            return self.lua_prototype.research_unit_energy / 60
        elseif self.lua_type == defines.mod.recipes.rocket.name then
            return self:getRocketEnergy(factory)
        elseif self.lua_type == defines.mod.recipes.resource.name then
            local recipe_prototype = EntityPrototype(self.lua_prototype.name)
            local mining_time = recipe_prototype:getMineableMiningTime()
            return mining_time
        else
            return self.lua_prototype.energy
        end
    end
    return 0
end

-------------------------------------------------------------------------------
---Return maximum_productivity of Prototype
---@return number
function RecipePrototype:getMaximumProductivity()
    if self.lua_type == defines.mod.recipes.technology.name then
        return 3
    end
    if self.lua_prototype ~= nil then
        return self.lua_prototype.maximum_productivity or 3
    end
    return 3
end

-------------------------------------------------------------------------------
---Return enable of Prototype
---@return boolean
function RecipePrototype:getEnabled()
    if self.lua_prototype ~= nil then
        if self.lua_type == defines.mod.recipes.recipe.name or self.lua_type == defines.mod.recipes.burnt.name then
            local lua_recipe = Player.getPlayerRecipe(self.lua_prototype.name)
            if lua_recipe == nil then return false end
            return lua_recipe.enabled
        elseif self.lua_type == defines.mod.recipes.resource.name or self.lua_type == defines.mod.recipes.fluid.name then
            return self.lua_prototype.enabled
        elseif self.lua_type == defines.mod.recipes.technology.name then
            return true
        end
    end
    return true
end

-------------------------------------------------------------------------------
---Return unlock of Prototype
---@return boolean
function RecipePrototype:getUnlock()
    if self.lua_prototype ~= nil then
        if self.lua_type == defines.mod.recipes.recipe.name or self.lua_type == defines.mod.recipes.burnt.name then
            local unlock_recipes = Cache.getData("other", "unlock_recipes") or {}
            return unlock_recipes[self.lua_prototype.name]
        end
        return true
    end
    return false
end

-------------------------------------------------------------------------------
---Return hidden of Prototype
---@return boolean
function RecipePrototype:getHidden()
    if self.lua_prototype ~= nil then
        if self.lua_type == defines.mod.recipes.recipe.name or self.lua_type == defines.mod.recipes.burnt.name 
        or self.lua_type == defines.mod.recipes.resource.name or self.lua_type == defines.mod.recipes.energy.name
        or self.lua_type == defines.mod.recipes.rocket.name then
            return self.lua_prototype.hidden
        elseif self.lua_type == defines.mod.recipes.technology.name then
            return false
        elseif self.lua_type == defines.mod.recipes.fluid.name then
            local fluid = Player.getFluidPrototype(self.lua_prototype.name)
            if fluid ~= nil then
                return fluid.hidden
            end
            return false
        elseif self.lua_type == defines.mod.recipes.boiler.name then
            ---boiler recipes are never hidden (the former boiler scan returned false in every case)
            return false
        end
    end
    return false
end

-------------------------------------------------------------------------------
---Return hidden player crafting of Prototype
---@return boolean
function RecipePrototype:getHiddenPlayerCrafting()
    if self.lua_prototype ~= nil then
        if self.lua_type == defines.mod.recipes.recipe.name or self.lua_type == defines.mod.recipes.burnt.name then
            return self.lua_prototype.hidden_from_player_crafting
        else
            return false
        end
    end
    return false
end

-------------------------------------------------------------------------------
---Return emissions multiplier of Prototype
---@return number
function RecipePrototype:getEmissionsMultiplier()
    if self.lua_prototype ~= nil then
        local prototype = Player.getRecipe(self.lua_prototype.name)
        if prototype == nil then return 1 end
        return prototype.emissions_multiplier or 1
    end
    return 1
end

-------------------------------------------------------------------------------
---Return true if result item has a burnt result
---@return boolean
function RecipePrototype:getHasBurntResult()
    if self.lua_prototype ~= nil then
        for key, raw_product in pairs(self:getRawProducts(self.lua_prototype)) do
            local product = Product(raw_product)
            if product:hasBurntResult() == true then
                return true
            end
        end
    end
    return false
end

---@return any, string
function RecipePrototype:getCustomizedIcon()
    local icon_name = {type="virtual", name="signal-no-entry"}
    local icon_type = "signal"
    if self.lua_prototype ~= nil then
        local _,product = next(self.lua_prototype.products)
        local _,ingredient = next(self.lua_prototype.ingredients)
        if product ~= nil then
            icon_name = product.name
            icon_type = product.type
        elseif ingredient ~= nil  then
            icon_name = ingredient.name
            icon_type = ingredient.type
        end
    end
    return icon_name, icon_type
end

---@return string, string
function RecipePrototype:getIcon()
    if self.lua_prototype == nil then return "utility","warning_icon" end
    local icon_name = self.lua_prototype.name
    local icon_type = self.lua_type
    
    if self.lua_type == defines.mod.recipes.recipe.name then
        if self.is_customized then
            icon_name, icon_type = self:getCustomizedIcon()
        else
            icon_type = "recipe"
        end
    elseif self.lua_type == defines.mod.recipes.burnt.name then
        if self.is_customized then
            icon_name, icon_type = self:getCustomizedIcon()
        else
            icon_type = "recipe"
        end
    elseif self.lua_type == defines.mod.recipes.resource.name then
        icon_type = "entity"
    elseif self.lua_type == defines.mod.recipes.rocket.name then
        icon_type = "item"
    elseif self.lua_type == defines.mod.recipes.energy.name then
        icon_type = "entity"
    elseif self.lua_type == defines.mod.recipes.boiler.name then
        icon_type = "fluid"
        icon_name = self.output_fluid_name
    elseif self.lua_type == defines.mod.recipes.agricultural.name then
        icon_type = "item"
    elseif self.lua_type == defines.mod.recipes.spoiling.name then
        icon_type = "item"
    elseif self.lua_type == defines.mod.recipes.constant.name then
        icon_name, icon_type = self:getCustomizedIcon()
    elseif self.is_customized then
        icon_name, icon_type = self:getCustomizedIcon()
    end

    return icon_type, icon_name
end