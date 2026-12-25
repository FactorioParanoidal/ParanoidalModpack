-- Only fuel-driven, local 150 °C MF is eligible. No dependency on Yuoki when absent.
local M = {fluid = "y-mechanical-force", industrial = "y-industrial-gas", dynamo = "y-industrial-mf"}
local engines = {"y-sfe", "y-ffe", "ye_gasmotor", M.industrial, "y-1stirling-engine"}
local source = {}
for _, name in ipairs(engines) do source[name] = true end
local converters = {
    ["y-emotor-s"] = true, ye_emotor_m = true, ye_mfheatmotor_m = true, ye_sturbine = true,
    ye_overheater = true, ye_rheinsberg = true, ["y-obninsk-reactor"] = true, y_obninsk_mc = true,
    ["y-quantrinum-reactor"] = true, ["angels-electric-boiler"] = true,
    ["angels-electric-boiler-2"] = true, ["angels-electric-boiler-3"] = true,
}
local modes = {["y-mf1a"] = true, ["y-mf1a1"] = true, ["y-mf1f"] = true,
    ["y-industrial-cycle"] = true, ["y-mf1c"] = true}

local scrubbers = {['y-electric-air-heater'] = true, ['y-electric-air-heater-ic-mode-careful'] = true,
    ['y-electric-air-heater-ic-mode-precise'] = true}
function M.scrubber(name) return scrubbers[name] end
function M.converter(name) return source[name] or converters[name] or scrubbers[name] end

local premium = {3, 6, 10}
function M.premium(fuel, power) return premium[math.min(fuel, power)] end

-- The active recipe assigns the two inputs. Never treat a water port as a shaft.
function M.load(entity)
    local recipe = entity.get_recipe()
    if not recipe or recipe.name ~= 'y-rmvpol' then return end
    for _, ingredient in ipairs(recipe.ingredients) do
        if ingredient.name == M.fluid then
            for i = 1, entity.fluids_count do
                local filter = entity.get_fluid_filter(i) or entity.get_fluid_segment_filter(i)
                if filter and filter.name == M.fluid then
                    return i, ingredient.amount * entity.crafting_speed / recipe.energy, ingredient.amount
                end
            end
        end
    end
end

function M.supplied(entity, recipe)
    if recipe.name ~= 'y-rmvpol' then return false end
    for _, ingredient in ipairs(recipe.ingredients) do
        local found = false
        for i = 1, entity.fluids_count do
            local fluid = entity.get_fluid(i)
            if fluid and fluid.name == ingredient.name and fluid.amount >= ingredient.amount
                and fluid.temperature >= (ingredient.minimum_temperature or 0) then found = true; break end
        end
        if not found then return false end
    end
    return true
end
function M.engine(name) return source[name] end
function M.present(surface, area, force)
    return script.active_mods.Yuoki and surface.count_entities_filtered {
        area = area, force = force, name = engines, limit = 1} > 0
end

-- Recipe and the active output storage are live state, never prototype cache keys alone.
function M.model(entity, pollution)
    local recipe = entity.get_recipe()
    if not recipe or not modes[recipe.name] then return end
    local product = recipe.products[1]
    if not (product and product.name == M.fluid and product.amount and product.temperature == 150) then return end
    local p = entity.prototype
    local fuel = p.burner_prototype or p.fluid_energy_source_prototype
    if not fuel then return end
    for i = 1, entity.fluids_count do
        local box = entity.get_fluid_box_prototype(i)
        if box and box.object_name == "LuaFluidBoxPrototype" and box.production_type == "output" then
            return {kind = "boiler", mechanical = true, box = i, temperature = product.temperature,
                rate = product.amount * p.get_crafting_speed(entity.quality) / recipe.energy,
                pollution = math.max(0, pollution(entity, fuel)), recipe = recipe.name, amount = product.amount}
        end
    end
end

-- A wall connector on a water, lubricant or fuel pipe is harmless. Mark individual
-- nodes, not the entire room; the graph rejects links only on a power shaft.
function M.boundary(entity)
    local name = entity.name
    return name:find("^factory%-inside%-pump%-") or name:find("^factory%-fluid%-terminal%-")
        or name:find("^factory%-outside%-pump%-") or entity.type == "infinity-pipe"
        or entity.type == "offshore-pump" or entity.type == "fluid-wagon"
end

-- Node numbers and enumeration order are transient. Preserve a meter only for
-- exactly the same sources, modes and directed set of reachable consumers.
local function same_meter(meter, circuit)
    if not meter or meter.count ~= #circuit.sources then return false end
    for _, row in ipairs(circuit.sources) do
        local old = meter.inputs[row.entity.unit_number]
        if not old or old.recipe ~= row.model.recipe or old.amount ~= row.model.amount then return false end
    end
    return true
end

local function started(entity)
    return entity.products_finished + (entity.is_crafting() and 1 or 0)
end

function M.bind(state, circuits, tick)
    local meters, prices, loads = {}, {}, {}
    for _, circuit in ipairs(circuits) do
        local key = circuit.key
        local meter = state.meters and state.meters[key]
        if not same_meter(meter, circuit) then
            meter = {inputs = {}, count = #circuit.sources, width = #circuit.sinks, balance = 0, sample = tick}
            local batch = 0
            for _, row in ipairs(circuit.sources) do
                local e, model = row.entity, row.model
                meter.inputs[e.unit_number] = {entity = e, recipe = model.recipe, amount = model.amount, count = e.products_finished}
                batch = batch + model.amount
            end
            meter.limit = math.max(batch, circuit.flow * 2)
        end
        meters[key] = meter
        for _, row in ipairs(circuit.sinks) do
            local id = row.entity.unit_number
            local price = prices[id]
            if not price then
                price = {joules = row.model.joules}
                prices[id] = price
                if row.auxiliary then
                    local old = state.prices and state.prices[id]
                    price.count = old and old.count or started(row.entity)
                    price.entity, price.amount = row.entity, row.amount
                    loads[#loads + 1] = price
                end
            end
            -- Spend the least flexible supply first, once, even at a junction.
            local at = #price + 1
            while at > 1 and price[at - 1].width > meter.width do at = at - 1 end
            table.insert(price, at, meter)
        end
    end
    state.meters, state.prices, state.loads = meters, prices, loads
end

-- Only completed local batches can fund measured output. No ticking room query,
-- no carry from before qualification, and no debt from an idle or imported tank.
local function collect(meter, tick)
    local produced = 0
    for _, input in pairs(meter.inputs) do
        local e = input.entity
        local recipe = e.valid and e.get_recipe()
        if not recipe or recipe.name ~= input.recipe then return false end
        local count = e.products_finished
        produced = produced + math.max(0, count - input.count) * input.amount
        input.count = count
    end
    meter.sample = tick
    meter.balance = math.min(meter.limit, meter.balance + produced)
    return true
end

local function spend(price, amount, tick)
    local left = amount
    for _, meter in ipairs(price) do
        -- Do not leave an unsampled batch for later credit after it has burned.
        if meter.balance < left and meter.sample ~= tick and not collect(meter, tick) then return nil end
        local used = math.min(left, meter.balance)
        meter.balance, left = meter.balance - used, left - used
        if left <= 0 then break end
    end
    return amount - left
end

function M.sample(state, tick)
    if not state.loads then return false end -- pre-route save: rebuild on the ordinary dirty queue
    for _, meter in pairs(state.meters) do
        if tick - meter.sample >= 15 and not collect(meter, tick) then return false end
    end
    for _, load in ipairs(state.loads) do
        if not load.entity.valid then return false end
        local count = started(load.entity)
        if count > load.count and not spend(load, (count - load.count) * load.amount, tick) then return false end
        load.count = count
    end
    return true
end

function M.debit(prices, generator, generated, tick)
    local price = prices[generator.unit_number]
    if not price then return 0 end
    local used = spend(price, generated / price.joules, tick)
    return used and used * price.joules
end

return M
