-------------------------------------------------------------------------------
---@class MatrixHeader
---@field index uint
---@field key string
---@field type string
---@field name string
---@field quality string
---@field sysname string
---@field tooltip string
---@field is_ingredient boolean
---@field product table
MatrixHeader = newclass(function(base, type, name, quality, tooltip)
  base.name = name
  base.type = type
  base.quality = quality
  base.tooltip = tooltip
end)

-------------------------------------------------------------------------------
---@return string
function MatrixHeader:get_column_key()
  if self.sysname ~= nil then
    return self.sysname
  end
  return string.format("%s#%s#%s", self.type, self.name, self.quality)
end

-------------------------------------------------------------------------------
---@param other MatrixHeader
---@return boolean
function MatrixHeader:equals(other)
  if other == nil then return false end
  return self.name == other.name and self.type == other.type and self.quality == other.quality
end

-------------------------------------------------------------------------------
---@class MatrixRow
---@field type string
---@field name string
---@field quality string
---@field tooltip string
---@field header MatrixHeader
---@field columns {[integer] : MatrixHeader}
---@field values {[integer] : number}
---@field columnIndex {[string] : integer}
MatrixRow = newclass(function(base, type, name, quality, tooltip)
  base.name = name
  base.type = type
  base.quality = quality
  base.tooltip = tooltip
  base.header = MatrixHeader(type, name, quality, tooltip)
  base.columns = {}
  base.values = {}
  base.columnIndex = {}
end)

-------------------------------------------------------------------------------
---@param header MatrixHeader
---@param value number
function MatrixRow:add_value(header, value)
  local key = header:get_column_key()
  if self.columnIndex[key] then
    local icol = self.columnIndex[key]
    self.values[icol] = value or 0
  else
    local icol = #self.columns + 1
    self.columnIndex[key] = icol
    self.values[icol] = value or 0
    self.columns[icol] = header
  end
end

-------------------------------------------------------------------------------
---@param header MatrixHeader
function MatrixRow:get_value(header)
  local key = header:get_column_key()
  local icol = self.columnIndex[key]
  return self.values[icol] or 0
end

-------------------------------------------------------------------------------
---@class MatrixRowParameters
---@field base string
---@field contraints table
---@field factory_count number
---@field factory_speed number
---@field recipe_count number
---@field recipe_production number
---@field recipe_energy number
---@field coefficient number
MatrixRowParameters = newclass(function(base)
  base.factory_count = 0
  base.factory_speed = 1
  base.recipe_count = 0
  base.recipe_production = 1
  base.recipe_energy = 1
  base.coefficient = 0
end)

-------------------------------------------------------------------------------
---@class Matrix
---@field columns {[integer] : MatrixHeader}
---@field headers {[integer] : MatrixHeader}
---@field rows {[integer] : {[integer] : number}}
---@field columnIndex {[string] : integer}
---@field parameters {[integer] : MatrixRowParameters}
---@field objectives {[string] : number}
---@field objective_values {[integer] : number}

Matrix = newclass(function(base)
  base.columns = {}
  base.headers = {}
  base.parameters = {}
  base.rows = {}
  base.columnIndex = {}
end)

-------------------------------------------------------------------------------
-- Resolve rolls, quality and lab drain before coalescing equal flows. Block
-- totals already include those effects. A constant rocket input scales like output.
function Matrix.collect_flows(elements, child, is_block, input)
  local flows = {}
  for _, element in pairs(elements) do
    local product = Product(element)
    local key = product:getTableKey()
    local amount
    if is_block then
      amount = element.amount or 0
    elseif input and child.type == "technology" then
      amount = product:getDrainedAmount(child)
    elseif input and not element.constant then
      amount = product:getAmount()
    else
      amount = product:getAmount(child)
    end
    local flow = flows[key]
    if flow then
      flow.amount = flow.amount + amount
    else
      flows[key] = {
        name = element.name, type = element.type, quality = element.quality, amount = amount,
        temperature = element.temperature, minimum_temperature = element.minimum_temperature,
        maximum_temperature = element.maximum_temperature
      }
    end
  end
  return flows
end

-- The driving side is positive in both solving directions. Keep an equal
-- return in a separate column, otherwise an entire catalyst can disappear.
local function add_side(matrix, row, parameters, side, opposite, indices, input)
  for key, flow in pairs(side) do
    local index = indices[key] or 1
    local other = opposite and opposite[key]
    if other and ((flow.amount > 0 and flow.amount == other.amount)
        or row.type == "resource" or row.type == "energy") then
      index = index + 1
    end
    indices[key] = index
    local header = MatrixHeader()
    header.sysname = key .. ":" .. index
    header.tooltip = header.sysname .. (input and "\nIngredient" or "\nProduit")
    header.index = index
    header.key = key
    header.is_ingredient = input
    header.product = flow
    local value = opposite and -flow.amount or flow.amount
    row:add_value(header, row:get_value(header) + value)
    matrix.column_sum[key] = (matrix.column_sum[key] or 0) + value
    if not opposite and parameters.contraint and parameters.contraint.name == key then
      parameters.contraint.name = header.sysname
    end
  end
end

function Matrix:add_production_row(row, parameters, child, is_block, products, ingredients, indices, by_product)
  local outputs = Matrix.collect_flows(products, child, is_block, false)
  local inputs = Matrix.collect_flows(ingredients, child, is_block, true)
  if by_product == false then
    add_side(self, row, parameters, inputs, nil, indices, true)
    add_side(self, row, parameters, outputs, inputs, indices, false)
  else
    add_side(self, row, parameters, outputs, nil, indices, false)
    add_side(self, row, parameters, inputs, outputs, indices, true)
    if #row.values == 1 and row.values[1] < 0 then parameters.voider = 1 end
  end
  if #row.columns > 0 then self:add_row(row, parameters) end
end

-------------------------------------------------------------------------------
---@param header MatrixHeader
---@return number
function Matrix:get_column_index(header)
  local key = header:get_column_key()
  if self.columnIndex[key] then
    return self.columnIndex[key]
  end
  return -1
end

-------------------------------------------------------------------------------
---@param header MatrixHeader
function Matrix:add_column(header)
  local key = header:get_column_key()
  if self.columnIndex[key] == nil then
    local icol = #self.columns + 1
    self.columns[icol] = header
    self.columnIndex[key] = icol
  end
end

-------------------------------------------------------------------------------
---@param row MatrixRow
---@param parameters MatrixRowParameters
function Matrix:add_row(row, parameters)
  local irow = #self.headers + 1
  self.headers[irow] = row.header
  self.parameters[irow] = parameters
  -- add new columns
  for _, header in pairs(row.columns) do
    self:add_column(header)
  end
  for icol, column in pairs(self.columns) do
    local cell_value = row:get_value(column) or 0
    if self.rows[irow] == nil then self.rows[irow]={} end
    self.rows[irow][icol] = cell_value
  end
end