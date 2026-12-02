-- Filled-container fuel owner. Keep the three policies and their call sites distinct:
-- capacity-time initialization, explicit per-fluid assignments, then reciprocal recipe discovery.
-- Their selection, parsers, category handling and emissions defaults are intentionally different.
local M = {}

local ENERGY_UNITS = { J = 1, kJ = 1e3, MJ = 1e6, GJ = 1e9, TJ = 1e12, PJ = 1e15 }
local function energy_to_j(s)
    local n, u = tostring(s):match("([%d%.]+)%s*([kMGTP]?J)")
    return n and tonumber(n) * (ENERGY_UNITS[u] or 1) or nil
end
local function rn(x) return x.name or x[1] end
local function ra(x) return x.amount or x[2] or 1 end

-- Called immediately after capacity scaling, not deferred to the late energy port.
function M.initialize_fill(raw, in_f, out_b)
    local bi = raw.item[rn(out_b)]
    if bi then
        local fl = raw.fluid[rn(in_f)]
        if fl and fl.fuel_value then
            local ev = energy_to_j(fl.fuel_value)
            if ev and ev > 0 then
                bi.fuel_categories = bi.fuel_categories or {"chemical"}
                bi.fuel_value = (ev * ra(in_f) / ra(out_b)) .. "J"
            end
        end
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
    local emptied = {}
    for _, recipe in pairs(raw.recipe) do
        local input = entries(recipe.ingredients, 1)
        if input and (input.type or "item") == "item" and recipe.results then
            for _, result in pairs(recipe.results) do
                if result.type == "fluid" then emptied[rn(input) .. "|" .. rn(result)] = true end
            end
        end
    end
    for _, recipe in pairs(raw.recipe) do
        local first, second = entries(recipe.ingredients, 2)
        local result = second and entries(recipe.results, 1)
        if result and (result.type or "item") == "item" then
            local fluid_in = first.type == "fluid" and first or second.type == "fluid" and second
            local other = fluid_in == first and second or first
            local fluid = fluid_in and raw.fluid[rn(fluid_in)]
            local barrel = raw.item[rn(result)]
            if fluid and fluid.fuel_value and (other.type or "item") == "item" and barrel
                and emptied[barrel.name .. "|" .. fluid.name] then
                local per_item = ra(fluid_in) / ra(result)
                barrel.fuel_categories = barrel.fuel_categories or {"chemical"}
                barrel.fuel_value = tostring(util.parse_energy(fluid.fuel_value) * per_item) .. "J"
                barrel.fuel_emissions_multiplier = fluid.emissions_multiplier or 1
            end
        end
    end
end

return M
