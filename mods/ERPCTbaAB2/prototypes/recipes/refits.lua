-- Each refit consumes a flown hull. Its return probability does not govern
-- the science, ore or factory component brought home by that hull.
local raw, startup = data.raw, settings.startup
local recipes, items = raw.recipe, raw.item
local tile = mods.bobrevamp and startup['ERPCTbaAB2-use-heat-shield-tile'].value and items['bob-heat-shield-tile']
local probability = startup['ERPCTbaAB2-refurbish-not-guaranteed'].value and startup['ERPCTbaAB2-refurbish-chance'].value or 1
local applied = {}
local function stack(name, count) return {type = 'item', name = name, amount = count} end
local function shield(inputs, count, bricks)
    if tile then inputs[#inputs + 1] = stack('bob-heat-shield-tile', count)
    elseif bricks then inputs[#inputs + 1] = stack('stone-brick', bricks) end
end
local function available(entries)
    for _, part in ipairs(entries) do
        if part.type == 'fluid' then
            if not raw.fluid[part.name] then return false end
        elseif not (items[part.name] or raw.tool[part.name]) then return false end
    end
    return true
end

local hull = {
    stack('satellite-battery', 40), stack('satellite-bus', 70), stack('satellite-communications', 20),
    stack('satellite-flight-computer', 50), stack('satellite-radar', 30), stack('satellite-solar-array', 50),
    stack('plastic-bar', 10000),
}
shield(hull, 25000, 50000)
if recipes['shuttle-hull-recipe'] and available(hull) then recipes['shuttle-hull-recipe'].ingredients = hull end

-- A second row with the same name can be a separate roll, a quality-bound
-- reward or a fluid. Only consume unambiguous, plain ERP product rows.
local function base_product(results, name, amount)
    local found
    for i, product in ipairs(results) do
        if (product.type or 'item') == 'item' and (product.name or product[1]) == name
            and (product.amount or product[2]) == amount then
            local plain = true
            for key in pairs(product) do
                if key ~= 'type' and key ~= 'name' and key ~= 'amount' and key ~= 1 and key ~= 2 then
                    plain = false
                    break
                end
            end
            if plain then
                if found then return end
                found = i
            end
        end
    end
    return found
end

local function consumes_one(recipe, name)
    local found = false
    for _, part in ipairs(recipe.ingredients or {}) do
        if (part.type or 'item') == 'item' and (part.name or part[1]) == name then
            if found or (part.amount or part[2]) ~= 1 then return false end
            found = true
        end
    end
    return found
end

local function refit(kind, spec)
    local shuttle = kind .. '-shuttle'
    local target = recipes['refurbish-' .. shuttle]
    local payload = items[shuttle]
    if not (target and not target.hidden and payload and consumes_one(target, spec.landed)) then return end
    local landed = false
    for _, product in ipairs(payload.rocket_launch_products or {}) do
        if product.name == spec.landed then landed = true; break end
    end
    if not landed then return end
    local original = target.results or {}
    local hull_row = base_product(original, shuttle, 1)
    if not hull_row then return end
    local replaced = {[hull_row] = true}
    if kind == 'mining' then
        local unbox, tech = recipes['random-dropship-unboxing'], raw.technology['asteroid-mining']
        if not (tech and unbox and not unbox.hidden and consumes_one(unbox, spec.cargo)
            and unbox.results and #unbox.results > 0) then return end
        local copper = base_product(original, 'copper-dropship', 7500)
        local iron = base_product(original, 'iron-dropship', 10000)
        if not (copper and iron) then return end
        replaced[copper], replaced[iron] = true, true
    else
        local cargo_row = base_product(original, spec.cargo, spec.amount)
        if not cargo_row then return end
        replaced[cargo_row] = true
    end

    local inputs = {{type = 'fluid', name = 'water', amount = 20000}, stack(spec.landed, 1)}
    if spec.component then inputs[#inputs + 1] = stack(spec.component, 1) end
    inputs[#inputs + 1] = stack('rocket-fuel', spec.fuel)
    if spec.payload then inputs[#inputs + 1] = stack(spec.payload, 1) end
    shield(inputs, spec.tiles, spec.bricks)
    local returning, goods = stack(shuttle, 1), stack(spec.cargo, spec.amount)
    returning.independent_probability = probability
    local results = spec.cargo_first and {goods, returning} or {returning, goods}
    if not (available(inputs) and available(results)) then return end

    -- Leave additional rewards in their original relative order, including
    -- the Space Age composite dropship and any independent bonus rolls.
    for i, product in ipairs(original) do
        if not replaced[i] then results[#results + 1] = table.deepcopy(product) end
    end
    if kind == 'mining' and (target.main_product == 'copper-dropship' or target.main_product == 'iron-dropship') then
        target.main_product = spec.cargo
    end
    target.ingredients, target.results = inputs, results
    applied[kind] = true
end

-- The fabricator has no brick surcharge when thermal tiles are disabled.
refit('fabricator', {landed = 'landed-fabricator-shuttle', fuel = 2000, tiles = 2500,
    component = 'orbital-fabricator-component', cargo = 'ground-fabricator-component', amount = 1})
refit('mining', {landed = 'landed-mining-shuttle', fuel = 2000, tiles = 1000, bricks = 2000,
    cargo = 'random-dropship', amount = 20000})
refit('space', {landed = 'landed-shuttle', fuel = 1000, tiles = 250, bricks = 500,
    payload = 'space-lab-payload', cargo = 'station-science', amount = 2, cargo_first = true})
refit('spy', {landed = 'landed-spy-shuttle', fuel = 1000, tiles = 500, bricks = 1000,
    cargo = 'planetary-data', amount = 2})
return applied
