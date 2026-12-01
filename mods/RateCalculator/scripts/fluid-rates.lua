-- Project stored fluid rates for display without changing any contributor snapshot.
local M = {}

local function row_with_empty_input(rates)
  return {
    type = rates.type, name = rates.name, quality = rates.quality,
    temperature = rates.temperature, minimum_temperature = rates.minimum_temperature,
    maximum_temperature = rates.maximum_temperature,
    output = rates.output, input = {rate = 0, machines = 0, machine_counts = {}},
  }
end

local function add_input(destination, source, amount)
  local fraction = amount / source.rate
  destination.rate = destination.rate + amount
  -- A consumer split across temperatures is represented by its effective share on each row.
  destination.machines = destination.machines + source.machines * fraction
  for name, count in pairs(source.machine_counts) do
    destination.machine_counts[name] = (destination.machine_counts[name] or 0) + count * fraction
  end
end

local function supply_order(a, b)
  local ta, tb = a.temperature or -math.huge, b.temperature or -math.huge
  return ta < tb or (ta == tb and a.path < b.path)
end

local function demand_order(a, b)
  return a.high < b.high or (a.high == b.high and a.path < b.path)
end

function M.match(rates)
  local result, groups = {}, {}
  for path, row in pairs(rates) do
    if row.type ~= "fluid" then
      result[path] = row
    else
      local key = row.name .. "/" .. row.quality
      local group = groups[key]
      if not group then
        group = {supplies = {}, demands = {}}
        groups[key] = group
      end
      if row.output.rate > 0 then
        result[path] = row_with_empty_input(row)
        group.supplies[#group.supplies + 1] = {path = path, temperature = row.temperature, remaining = row.output.rate}
      end
      if row.input.rate > 0 then
        local lo = row.temperature or row.minimum_temperature
        local hi = row.temperature or row.maximum_temperature
        group.demands[#group.demands + 1] = {
          path = path, row = row, constrained = lo ~= nil or hi ~= nil,
          low = lo or -math.huge, high = hi or math.huge,
        }
      end
    end
  end

  for _, group in pairs(groups) do
    table.sort(group.supplies, supply_order)
    table.sort(group.demands, demand_order)
    for _, demand in ipairs(group.demands) do
      local source = demand.row.input
      local remaining = source.rate
      -- Take the coldest eligible supply for the tightest upper bound first. This leaves
      -- hotter supply for demands that need it and does not count a supply twice.
      for _, supply in ipairs(group.supplies) do
        local t = supply.temperature
        if (not demand.constrained or (t and t >= demand.low and t <= demand.high)) and supply.remaining > 0 then
          local taken = math.min(supply.remaining, remaining)
          add_input(result[supply.path].input, source, taken)
          remaining = remaining - taken
          supply.remaining = supply.remaining - taken
          if remaining <= 0 then break end
        end
      end
      if remaining > 0 then
        local row = result[demand.path] or row_with_empty_input(demand.row)
        result[demand.path] = row
        add_input(row.input, source, remaining)
      end
    end
  end
  return result
end

return M
