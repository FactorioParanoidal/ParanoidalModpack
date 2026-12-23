-- Filled-container fuel owner. Keep the three policies and their call sites distinct:
-- capacity-time initialization, explicit per-fluid assignments, then reciprocal recipe discovery.
-- Their selection, parsers, category handling and emissions defaults are intentionally different.
local M = {}

local ENERGY_UNITS = { J = 1, kJ = 1e3, MJ = 1e6, GJ = 1e9, TJ = 1e12, PJ = 1e15 }
local function energy_to_j(s)
    local n, u = tostring(s):match("^%s*([%d%.eE%+%-]+)%s*([kMGTP]?J)%s*$")
    local value = tonumber(n)
    return value and value * ENERGY_UNITS[u] or nil
end
local function rn(x) return x.name or x[1] end
-- A variable result cannot be assigned the energy of one guaranteed item.
-- Keep the three selection policies separate; only the quantity is shared.
local function fixed(row)
    if not row or row.amount_min or row.amount_max or row.shared_probability
        or (row.independent_probability or 1) ~= 1 or (row.probability or 1) ~= 1
        or (row.extra_count_fraction or 0) ~= 0 then return end
    local amount = row.amount or row[2]
    if type(amount) == "number" and amount > 0 then return amount end
end
M.fixed_amount = fixed

-- Called immediately after capacity scaling, not deferred to the late energy port.
function M.initialize_fill(raw, in_f, out_b)
    local bi, fl = raw.item[rn(out_b)], raw.fluid[rn(in_f)]
    if not (bi and fl and fl.fuel_value) then return end
    local ev, volume, count = energy_to_j(fl.fuel_value), fixed(in_f), fixed(out_b)
    if ev and ev > 0 and volume and count then
        bi.fuel_categories = bi.fuel_categories or {"chemical"}
        bi.fuel_value = (ev * volume / count) .. "J"
    end
end

-- Remains interleaved with each fluid's explicit settings; aliases need not have recipe pairs.
function M.apply_explicit(raw, barrel_names, fields, util)
    for _, barrel_name in ipairs(barrel_names or {}) do
        local barrel = assert(raw.item[barrel_name])
        barrel.fuel_categories = {"chemical"}
        barrel.fuel_value = tostring(util.parse_energy(fields.fuel_value) * 100) .. "J"
        barrel.fuel_emissions_multiplier = fields.emissions_multiplier
        -- Burning does not introduce a new return-container rule.
    end
end

-- Accept exactly one or two entries, as requested. Count actual entries, not # on a sparse table.
local function entries(list, wanted)
    if not list then return end
    local first, second
    for _, entry in pairs(list) do
        if not first then first = entry
        elseif wanted == 2 and not second then second = entry
        else return end
    end
    if wanted == 1 or second then return first, second end
end

-- Variant A: a fill has one fluid + one item -> one item, with an emptying recipe witness.
-- Energy = fluid fuel_value x fluid per item; emissions default to 1 only in this policy.
function M.apply_recipes(raw, util)
    local emptied, candidates = {}, {}
    for _, recipe in pairs(raw.recipe) do
        local first, second = entries(recipe.ingredients, 2)
        if second then
            local fluid_in = first.type == "fluid" and first or second.type == "fluid" and second
            local other = fluid_in == first and second or first
            local fluid = fluid_in and raw.fluid[rn(fluid_in)]
            if fluid and fluid.fuel_value and (other.type or "item") == "item" then
                local result = entries(recipe.results, 1)
                local barrel = result and (result.type or "item") == "item" and raw.item[rn(result)]
                local volume, count = fixed(fluid_in), fixed(result)
                if barrel and volume and count and fixed(other) == count and rn(other) ~= barrel.name then
                    candidates[#candidates + 1] = {barrel, fluid, volume / count, rn(other)}
                end
            end
        else
            local input = entries(recipe.ingredients, 1)
            local count = fixed(input)
            if count and (input.type or "item") == "item" then
                local left, right = entries(recipe.results, 2)
                if right then
                    local liquid = left.type == "fluid" and left or right.type == "fluid" and right
                    local tank = liquid == left and right or left
                    local volume = fixed(liquid)
                    if volume and (tank.type or "item") == "item" and fixed(tank) == count then
                        local name = rn(input)
                        local outputs = emptied[name] or {}
                        local fluid, container = rn(liquid), rn(tank)
                        local containers = outputs[fluid] or {}
                        local volumes = containers[container] or {}
                        volumes[volume / count] = true
                        containers[container], outputs[fluid], emptied[name] = volumes, containers, outputs
                    end
                end
            end
        end
    end
    -- Preserve the order of competing fills even if their emptying recipes
    -- were registered later. Item and fluid IDs are separate dictionary keys.
    for _, row in ipairs(candidates) do
        local barrel, fluid, per_item = row[1], row[2], row[3]
        -- A by-product in a disposal or cracking recipe is not evidence that
        -- this container releases the stated volume. Batch sizes may differ.
        local outputs = emptied[barrel.name]
        local containers = outputs and outputs[fluid.name]
        local volumes = containers and containers[row[4]]
        if volumes and volumes[per_item] then
            barrel.fuel_categories = barrel.fuel_categories or {"chemical"}
            barrel.fuel_value = tostring(util.parse_energy(fluid.fuel_value) * per_item) .. "J"
            barrel.fuel_emissions_multiplier = fluid.emissions_multiplier or 1
        end
    end
end

return M
