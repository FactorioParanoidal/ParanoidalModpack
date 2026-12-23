-------------------------------------------------------------------------------
---Description of the module.
---@class SolverLinkedMatrix
SolverLinkedMatrix = newclass(function(base)
end)

-------------------------------------------------------------------------------
---Clone la matrice
---@param matrix Matrix
---@return Matrix
function SolverLinkedMatrix:clone(matrix)
    local matrix_clone = table.deepcopy(matrix)
    return matrix_clone
end

-------------------------------------------------------------------------------
---Prepare la matrice
---@param matrix Matrix
---@return Matrix
function SolverLinkedMatrix:prepare(matrix)
    local matrix_clone = self:clone(matrix)
    self:prepare_z_and_objectives(matrix_clone, false)
    return matrix_clone
end

-------------------------------------------------------------------------------
---Prepare Z et objectives
---@param matrix Matrix
---@param reverse boolean reverse objective sign
function SolverLinkedMatrix:prepare_z_and_objectives(matrix, reverse)
    local row = {}
    local objective_values = {}
    ---ajoute la ligne Z avec Z=-input
    for _, column in pairs(matrix.columns) do
        local objective = matrix.objectives[column.key]
        local objective_value = 0
        if objective ~= nil and objective.used ~= true then
            objective_value = objective.value
            objective.used = true
        end
        if reverse then
            objective_value = -objective_value
        end
        local value = 0 - objective_value
        table.insert(row, value)
        table.insert(objective_values, objective_value)
    end
    matrix.objective_values = objective_values
    table.insert(matrix.rows, row)
end
-------------------------------------------------------------------------------
---Finalise la matrice
---@param matrix Matrix
---@return Matrix
function SolverLinkedMatrix:finalize(matrix)
    ---finalize la ligne Z reinject le input Z=Z+input
    local zrow = matrix.rows[#matrix.rows]
    for icol, column in pairs(matrix.columns) do
        local objective = matrix.objective_values[icol] or 0
        zrow[icol] = zrow[icol] + objective
    end
    return matrix
end

-------------------------------------------------------------------------------
---Add runtime
---@param debug boolean
---@param runtime table
---@param name string
---@param matrix Matrix
---@param pivot? table
function SolverLinkedMatrix:add_runtime(debug, runtime, name, matrix, pivot)
    if debug == true then
        local clone = table.deepcopy(matrix)
        table.insert(runtime, { name = name, matrix = clone, pivot = pivot })
    end
end

-------------------------------------------------------------------------------
---Ajoute la ligne State
---state = 0 => produit
---state = 1 => produit pilotant
---state = 2 => produit restant
---state = 3 => produit surplus
---@param matrix Matrix
---@return Matrix
function SolverLinkedMatrix:apply_state(matrix)
    local states = {}
    for irow, row in pairs(matrix.rows) do
        if irow < #matrix.rows then
            for icol, column in pairs(matrix.columns) do
                local cell_value = row[icol] or 0
                if states[icol] == nil then
                    table.insert(states, 0)
                end
                if cell_value < 0 then
                    states[icol] = 2
                end
                if cell_value > 0 and states[icol] ~= 2 then
                    states[icol] = 1
                end
            end
        end
    end
    local zrow = matrix.rows[#matrix.rows]
    for icol, cell in pairs(zrow) do
        if cell > 0 and states[icol] == 2 then
            states[icol] = 3
        end
    end
    matrix.states = states
    return matrix
end

-------------------------------------------------------------------------------
---Abstract Resoud la matrice
---@param matrix_base Matrix
---@param debug boolean
---@param by_factory boolean
---@param time number
---@return Matrix, table
function SolverLinkedMatrix:solve_matrix(matrix_base, debug, by_factory, time)
end
-------------------------------------------------------------------------------
---Return a matrix of block
---@param block BlockData
---@param parameters ParametersData
---@param debug boolean
---@return BlockData
function SolverLinkedMatrix:solve(block, parameters, debug, prepared)
    block.blocks_linked = nil
    if block.products_linked ~= nil then
        local input = block.by_product == false
        local side = input and block.ingredients or block.products
        local pending, remaining = {}, 0
        for key, linked in pairs(block.products_linked) do
            if linked and side[key] then
                pending[key] = true
                remaining = remaining + 1
            elseif not linked or not (block.ingredients[key] or block.products[key]) then
                block.products_linked[key] = nil
            end
        end
        -- Resolve every selected key in one traversal. Do not copy or solve a
        -- block for a missing grade, temperature, or empty objective.
        local targets = {}
        if remaining > 0 then
            local sorter = input and defines.sorters.block.reverse or defines.sorters.block.sort
            for _, child in spairs(block.children, sorter) do
                local is_block = Model.isBlock(child)
                local elements
                local flows = is_block and child or (prepared and prepared[child.id])
                if flows then
                    elements = input and flows.ingredients or flows.products
                else
                    local prototype = RecipePrototype(child)
                    if prototype:native() ~= nil then
                        if input then
                            elements = prototype:getQualityIngredients(child.factory, child.quality)
                        else
                            elements = prototype:getQualityProducts(child.factory, child.quality)
                        end
                    end
                end
                if elements then
                    for key, flow in pairs(Matrix.collect_flows(elements, child, is_block, input)) do
                        if pending[key] and flow.amount > 0 then
                            targets[key], pending[key] = flow, nil
                            remaining = remaining - 1
                        end
                    end
                end
                if remaining == 0 then break end
            end
        end
        local linked_blocks = {}
        for key in pairs(block.products_linked) do
            local flow = targets[key]
            if flow then
                local linked = table.deepcopy(block)
                linked.contraint = nil
                linked.objectives = { [key] = { key = key, value = flow.amount } }
                linked.product_linked = flow
                linked_blocks[key] = self:solve_block(linked, parameters, debug, prepared)
            end
        end
        if next(linked_blocks) then block.blocks_linked = linked_blocks end
    end
    return self:solve_block(block, parameters, debug, prepared)
end
-------------------------------------------------------------------------------
---Return a matrix of block
---@param block BlockData
---@param parameters ParametersData
---@param debug boolean
---@return BlockData
function SolverLinkedMatrix:solve_block(block, parameters, debug, prepared)
    local mC, runtimes

    local ok, err = pcall(function()
        local mA = self:get_block_matrix(block, parameters, prepared)
        if mA ~= nil then
            mC, runtimes = self:solve_matrix(mA, debug, block.by_factory, block.time)
        end
    end)
    if prepared and prepared.strict then
        if not ok then error(err, 0) end
        if not mC then error("No solution for imported block " .. block.id) end
    end
    if not (ok) then
        Player.repportError(err)
    end
    block.runtimes = nil
    if debug then
        block.runtimes = runtimes
    end

    if mC ~= nil then
        -- remove temperature convert lines
        -- necessary to retieve the right value
        for i = #mC.headers, 1, -1 do
            if mC.headers[i].name == "helmod-temperature-convert" then
                table.remove(mC.rows, i)
                table.remove(mC.headers, i)
                table.remove(mC.parameters, i)
            end
        end

        local sorter = defines.sorters.block.sort
        if block.by_product == false then
            sorter = defines.sorters.block.reverse
        end

        -- build map to find parameter index by key
        local parameters_index = {}
        for index, header in pairs(mC.headers) do
            local key = header.child_id
            if header.product_linked ~= nil then
                key = header.child_id .. ":" .. Product(header.product_linked):getTableKey()
            end
            if key and parameters_index[key] == nil then
                parameters_index[key] = index
            end
        end

        local children = block.children
        for _, child in spairs(children, sorter) do
            local is_block = Model.isBlock(child)
            local row_index = parameters_index[child.id]
            local parameters = mC.parameters[row_index]
            -- A removed or unsolved row has no pivot in this calculation.
            child.pivot = nil
            if parameters ~= nil and parameters.pivot ~= nil then
                local xcol = parameters.pivot
                local colum_pivot = mC.columns[xcol]
                if colum_pivot ~= nil  then
                    child.pivot = {type=colum_pivot.product.type, name=colum_pivot.product.name, quality=colum_pivot.product.quality}
                else
                    child.pivot = nil       
                end
            end
            if is_block and block.by_factory == true then
                child.count = 1
            elseif parameters ~= nil and parameters.recipe_count > 0 then
                child.count = parameters.recipe_count
                child.production = parameters.recipe_production
            else
                child.count = 0
            end
            
            if is_block then
                self:solve_block_append(child, mC, parameters_index)
            end
        end

        
    end
    self:solve_block_finalize(block, mC)
    return block
end

---Append linked block values
---@param block BlockData
---@param matrix Matrix
---@param parameters_index any
function SolverLinkedMatrix:solve_block_append(block, matrix, parameters_index)
    -- append linked block values
    if block.blocks_linked ~= nil then
        for key, linked_block in pairs(block.blocks_linked) do
            -- search the count of linked block
            local row_index = parameters_index[block.id .. ":" .. key]
            local parameters = matrix.parameters[row_index]
            if not parameters or parameters.recipe_count <= 0 then goto next_link end
            -- A link can be the only active row. Use it as the basis instead of
            -- multiplying the unused base solution by infinity.
            if block.count == 0 then
                block.count = parameters.recipe_count
                for _, child in pairs(block.children) do child.count = 0 end
                for _, product in pairs(block.products) do product.amount = 0 end
                for _, ingredient in pairs(block.ingredients) do ingredient.amount = 0 end
            end
            local count = parameters.recipe_count / block.count
            local linked_children = linked_block.children
            local sorter = defines.sorters.block.sort
            if block.by_product == false then
                sorter = defines.sorters.block.reverse
            end
            -- Set count on each child
            for key, child_linked in spairs(linked_children, sorter) do
                local child = block.children[key]
                if child ~= nil then
                    child.count = child.count + child_linked.count * count
                end
            end
            -- Append values
            for product_key, product in pairs(linked_block.products) do
                block.products[product_key].amount = block.products[product_key].amount + product.amount * count
                if block.by_product ~= false then
                    if block.products[product_key].amount > 0 and block.products[product_key].state == 2 then
                        block.products[product_key].state = 3
                    end
                end
            end
            for product_key, ingredient in pairs(linked_block.ingredients) do
                block.ingredients[product_key].amount = block.ingredients[product_key].amount + ingredient.amount * count
                if block.by_product == false then
                    if block.ingredients[product_key].amount > 0 and block.ingredients[product_key].state == 2 then
                        block.ingredients[product_key].state = 3
                    end
                end
            end
            ::next_link::
        end
    end
end

---Finalize the block
---@param block any
---@param matrix any
function SolverLinkedMatrix:solve_block_finalize(block, matrix)
    if matrix == nil or matrix.states == nil then
        return
    end
    -- state = 0 => produit
    -- state = 1 => produit pilotant
    -- state = 2 => produit restant
    -- state = 3 => produit surplus
    for icol, state in pairs(matrix.states) do
        if icol > 0 then
            local rows = matrix.rows
            local zrow = rows[#matrix.rows]
            local Z = math.abs(zrow[icol])
            local product_header = matrix.columns[icol]
            local product_key = product_header.key
            local product = Product(product_header.product):clone()
            product.amount = Z
            if math.abs(product.amount) < 1e-10 then
                product.amount = 0
            end
            product.state = state
            if block.by_product == false then
                if state == 1 or state == 3 then
                    -- element produit
                    if block.ingredients[product_key] ~= nil then
                        block.ingredients[product_key].amount = block.ingredients[product_key].amount + product.amount
                        block.ingredients[product_key].state = state
                    end
                    if block.products[product_key] ~= nil then
                        block.products[product_key].state = 0
                    end
                else
                    -- element ingredient
                    if block.products[product_key] ~= nil then
                        block.products[product_key].amount = block.products[product_key].amount + product.amount
                        block.products[product_key].state = state
                    end
                    if block.ingredients[product_key] ~= nil then
                        block.ingredients[product_key].state = state
                    end
                end
            else
                if state == 1 or state == 3 then
                    -- element produit
                    if block.products[product_key] ~= nil then
                        block.products[product_key].amount = block.products[product_key].amount + product.amount
                        block.products[product_key].state = state
                    end
                    if block.ingredients[product_key] ~= nil then
                        block.ingredients[product_key].state = 0
                    end
                else
                    -- element ingredient
                    if block.ingredients[product_key] ~= nil then
                        block.ingredients[product_key].amount = block.ingredients[product_key].amount + product.amount
                        block.ingredients[product_key].state = state
                    end
                    if block.products[product_key] ~= nil then
                        block.products[product_key].state = state
                    end
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
---Return a matrix of block
---@param block BlockData
---@param parameters ParametersData
---@return table
function SolverLinkedMatrix:get_block_matrix(block, parameters, prepared)
    local children = block.children
    if children ~= nil then
        local matrix = Matrix()
        matrix.column_sum = {}

        local col_index = {}
        local sorter = block.by_product == false and defines.sorters.block.reverse or defines.sorters.block.sort

        ---begin loop children
        for _, child in spairs(children, sorter) do
            local is_block = Model.isBlock(child)
            local child_info = {}
            child_info.recipe_energy = 1
            child_info.factory_count = 0
            child_info.factory_speed = 1

            -- prepare production %
            local production = 1
            if not (block.solver == true) and child.production ~= nil then production = child.production end

            if is_block then
                child_info.name = child.name
                child_info.type = child.type
                child_info.tooltip = child.name .. "\nBlock"

                child_info.factory_count = 1

                child_info.products = child.products
                child_info.ingredients = child.ingredients
                child_info.consumer = child.consumer

                self:add_matrix_row(matrix, child, child_info, is_block, col_index, block.by_product, production)

                if child.blocks_linked ~= nil then
                    -- add virtual row of linked blocks
                    for key, child_linked in pairs(child.blocks_linked) do
                        local child_linked_info = {}
                        child_linked_info.name = child.name
                        child_linked_info.type = child.type
                        child_linked_info.tooltip = child.name .. "\nLinked Block"
                        child_linked_info.recipe_energy = 1
                        child_linked_info.factory_count = 1
                        child_linked_info.factory_speed = 1
                        child_linked_info.consumer = child.consumer

                        child_linked_info.products = child_linked.products
                        child_linked_info.ingredients = child_linked.ingredients
                        self:add_matrix_row(matrix, child_linked, child_linked_info, is_block, col_index, block.by_product, production)
                    end
                end
            else
                local recipe = child
                -- check recipe doesn't exist
                local recipe_prototype = RecipePrototype(recipe)
                if recipe_prototype:native() == nil then return end

                child_info.name = recipe.name
                child_info.type = recipe.type
                child_info.quality = recipe.quality or "normal"
                child_info.tooltip = recipe.name .. "\nRecette"
                child_info.factory = recipe.factory
                child_info.recipe_energy = recipe_prototype:getEnergy(recipe.factory)
                child_info.factory_count = 0
                if recipe.factory ~= nil then
                    child_info.factory_count = recipe.factory.input or 0
                end
                child_info.consumer = recipe.consumer

                local flows = prepared and prepared[child.id]
                if not flows then
                    recipe.base_time = block.time
                    ModelCompute.computeModuleEffects(recipe, parameters)
                    if recipe.type == "energy" then
                        ModelCompute.computeEnergyFactory(recipe)
                    else
                        ModelCompute.computeFactory(recipe)
                    end
                end
                
                child_info.factory_speed = 0
                if recipe.factory ~= nil then
                    child_info.factory_speed = recipe.factory.speed or 0
                end
                child_info.is_technology = recipe.type == "technology"

                child_info.products = flows and flows.products or recipe_prototype:getQualityProducts(recipe.factory, recipe.quality)
                child_info.ingredients = flows and flows.ingredients or recipe_prototype:getQualityIngredients(recipe.factory, recipe.quality)
                self:add_matrix_row(matrix, child, child_info, is_block, col_index, block.by_product, production)
            end

        end

        ---end loop recipes

        matrix = self:linkTemperatureFluid(matrix, block.by_product)
        matrix.objectives = block.objectives
        return matrix
    end
    return nil
end

-------------------------------------------------------------------------------
---Add matrix row
---@param matrix table
---@param child table
---@param child_info table
---@param is_block boolean
---@param col_index table
---@param by_product boolean
---@param production number
function SolverLinkedMatrix:add_matrix_row(matrix, child, child_info, is_block, col_index, by_product, production)
    local rowParameters = MatrixRowParameters()
    local row = MatrixRow(child_info.type, child_info.name, child_info.quality, child_info.tooltip)
    row.header.child_id = child.id
    if child.product_linked then
        row.header.product_linked = child.product_linked
    end

    rowParameters.base = row.header
    if child.contraints ~= nil then
        rowParameters.contraints = table.deepcopy(child.contraints)
    end
    rowParameters.name = child_info.name
    rowParameters.factory_count = child_info.factory_count
    rowParameters.factory_speed = child_info.factory_speed
    rowParameters.recipe_count = 0
    rowParameters.recipe_production = production
    rowParameters.recipe_energy = child_info.recipe_energy
    rowParameters.coefficient = 0
    rowParameters.voider = 0
    rowParameters.unlinked = 0
    rowParameters.consumer = 0
    if child_info.consumer == true then
        rowParameters.consumer = 1
    end
    if Model.isUnlinkedBlock(child) then
        rowParameters.unlinked = 1
    end
    rowParameters.by_product = 0
    if not (child.by_product == false) then
        rowParameters.by_product = 1
    end

    matrix:add_production_row(row, rowParameters, child, is_block, child_info.products,
        child_info.ingredients, col_index, by_product)
end
-------------------------------------------------------------------------------
---Link Temperature Fluid
---@param matrix table
---@param by_product boolean
---@return table
function SolverLinkedMatrix:linkTemperatureFluid(matrix, by_product)
    ---Create blank parameters
    local template_parameters = MatrixRowParameters()
    template_parameters.factory_count = 0
    template_parameters.factory_speed = 1
    template_parameters.recipe_count = 0
    template_parameters.recipe_production = 1
    template_parameters.recipe_energy = 1
    template_parameters.coefficient = 0

    ---Create blank row
    local template_row = {}
    for _, column in pairs(matrix.columns) do
        table.insert(template_row, 0)
    end

    local mA2 = Matrix()
    mA2.column_sum = matrix.column_sum
    local block_ingredient_fluids = {}
    local block_product_fluids = {}

    for irow, row in pairs(matrix.rows) do
        local rowParameters = matrix.parameters[irow]
        local rowHeader = matrix.headers[irow]
        local rowMatrix = MatrixRow(rowHeader.type, rowHeader.name, rowHeader.quality, rowHeader.tooltip)
        rowMatrix.header.child_id = rowHeader.child_id
        rowMatrix.header.product_linked = rowHeader.product_linked
        rowMatrix.columns = matrix.columns
        rowMatrix.columnIndex = matrix.columnIndex
        rowMatrix.values = row
        

        local ingredient_fluids = {}
        local product_fluids = {}

        for icol, column in pairs(matrix.columns) do
            local cell_value = row[icol] or 0
            local product = column.product
            if (column.key ~= nil) and (product.type == "fluid") then
                if cell_value > 0 then
                    block_product_fluids[product.name] = block_product_fluids[product.name] or {}
                    block_product_fluids[product.name][column.key] = column
                    product_fluids[column.key] = column
                elseif cell_value < 0 then
                    ingredient_fluids[column.key] = column
                end
            end
        end

        local coefficient = 0
        ---Convert any Z into product
        for _, product_fluid in pairs(product_fluids) do
            local product = product_fluid.product
            local linked_fluids = block_ingredient_fluids[product.name] or {}
            for _, linked_fluid in pairs(linked_fluids) do
                if self:checkLinkedTemperatureFluid(product_fluid, linked_fluid, by_product) then
                    local parameters = MatrixRowParameters()
                    parameters.coefficient = coefficient
                    local new_row = MatrixRow("recipe", "helmod-temperature-convert", "")
                    new_row.header.is_ingredient = false
                    new_row.header.primary = product_fluid.product
                    new_row.header.secondary = linked_fluid.product
                    new_row:add_value(product_fluid, -1)
                    new_row:add_value(linked_fluid, 1)
                    mA2:add_row(new_row, parameters)
                end
            end
        end

        -- Insert the row
        mA2:add_row(rowMatrix, rowParameters)

        ---Convert any overflow product back into Z
        for _, product_fluid in pairs(product_fluids) do
            local product = product_fluid.product
            local linked_fluids = block_ingredient_fluids[product.name] or {}
            for _, linked_fluid in pairs(linked_fluids) do
                if self:checkLinkedTemperatureFluid(product_fluid, linked_fluid, by_product) then
                    local parameters = MatrixRowParameters()
                    parameters.coefficient = coefficient
                    local new_row = MatrixRow("recipe", "helmod-temperature-convert", "")
                    new_row.header.is_ingredient = false
                    new_row.header.primary = linked_fluid.product
                    new_row.header.secondary = product_fluid.product
                    new_row:add_value(product_fluid, 1)
                    new_row:add_value(linked_fluid, -1)
                    mA2:add_row(new_row, parameters)
                end
            end
        end

        ---If an ingredient has already been made in this block
        ---Convert any Z into ingredient
        ---Convert any unmet ingredient back into Z
        for _, ingredient_fluid in pairs(ingredient_fluids) do
            local product = ingredient_fluid.product
            block_ingredient_fluids[product.name] = block_ingredient_fluids[product.name] or {}
            block_ingredient_fluids[product.name][ingredient_fluid.key] = ingredient_fluid

            local linked_fluids = block_product_fluids[product.name] or {}
            for _, linked_fluid in pairs(linked_fluids) do
                if self:checkLinkedTemperatureFluid(linked_fluid, ingredient_fluid, by_product) then
                    local parameters = MatrixRowParameters()
                    parameters.coefficient = coefficient
                    local new_row = MatrixRow("recipe", "helmod-temperature-convert", "")
                    new_row.header.is_ingredient = true
                    new_row.header.primary = linked_fluid.product
                    new_row.header.secondary = ingredient_fluid.product
                    new_row:add_value(linked_fluid, -1)
                    new_row:add_value(ingredient_fluid, 1)
                    mA2:add_row(new_row, parameters)

                    local parameters = MatrixRowParameters()
                    parameters.coefficient = coefficient
                    local new_row = MatrixRow("recipe", "helmod-temperature-convert", "")
                    new_row.header.is_ingredient = true
                    new_row.header.primary = ingredient_fluid.product
                    new_row.header.secondary = linked_fluid.product
                    new_row:add_value(linked_fluid, 1)
                    new_row:add_value(ingredient_fluid, -1)
                    mA2:add_row(new_row, parameters)
                end
            end
        end
    end

    return mA2
end

-------------------------------------------------------------------------------
---Translate signed columns to physical roles before checking compatibility.
function SolverLinkedMatrix:checkLinkedTemperatureFluid(positive, negative, by_product)
    -- get_block_matrix negates all recipe rows for an ingredient solve.
    local product, ingredient = positive, negative
    if by_product == false then product, ingredient = negative, positive end
    return product.key ~= ingredient.key and Product.acceptsFluid(product.product, ingredient.product)
end