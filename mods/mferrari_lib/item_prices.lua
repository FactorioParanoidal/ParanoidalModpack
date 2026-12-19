-- ITEM PRICING ROUTINE by MFERRARI, used on market
-- 1.05–2.3: SE, IR3, Exotic Industries, Warp Drive Machine, 248k,
-- Space Age, Maraxsis, Cerys and minimum science pack availability.
-- The public names and the three storage dictionaries are used by other mods.
local excluded = {}
for i, name in ipairs({
    'angels-plate-iron', 'angels-plate-tin', 'player-port', 'loader', 'fast-loader', 'express-loader',
    'rocket-part', 'belt-immunity-equipment', 'small-plane', 'tc_import_chest', 'tc_export_chest',
    'artillery-targeting-remote', 'tc_portable_loader_coal_in', 'tc_portable_loader_in', 'tc_portable_loader_out'
}) do excluded[name] = i end

function is_excluded_recipe(name)
    return excluded[name]
end

local must_have_prices = {
    ['automation-science-pack'] = 39, ['logistic-science-pack'] = 115, ['military-science-pack'] = 182,
    ['chemical-science-pack'] = 486, ['production-science-pack'] = 1384, ['utility-science-pack'] = 1635,
    ['electromagnetic-science-pack'] = 2000, ['metallurgic-science-pack'] = 2000
}

local base = {
    ['raw-fish'] = 2, wood = 2, coal = 3, stone = 3, ['copper-ore'] = 4, ['iron-ore'] = 4,
    ['uranium-ore'] = 20, ['uranium-235'] = 60000, ['uranium-238'] = 1000, ['solid-fuel'] = 30,
    water = 0.1, steam = 0.5, ['crude-oil'] = 10, ['petroleum-gas'] = 4, ['heavy-oil'] = 7,
    ['light-oil'] = 5, lubricant = 8,

    -- Space Age
    calcite = 3, jelly = 2, ['jellynut-seed'] = 1, jellynut = 1, ['tree-seed'] = 0.5, yumako = 1,
    ['yumako-mash'] = 1, ['yumako-seed'] = 1, ice = 1, scrap = 2, spoilage = 0.2,
    ['copper-bacteria'] = 0.1, ['iron-bacteria'] = 0.1, ['biter-egg'] = 1, ['holmium-ore'] = 50,
    ['ammoniacal-solution'] = 0.2, ammonia = 0.3, nutrients = 0.2, ['lithium-brine'] = 0.3,
    ['metallic-asteroid-chunk'] = 60, ['carbonic-asteroid-chunk'] = 50, ['oxide-asteroid-chunk'] = 5,
    ['promethium-asteroid-chunk'] = 10000, ['fluoroketone-cold'] = 20, ['fluoroketone-hot'] = 50,
    ['space-science-pack'] = 1500, ['agricultural-science-pack'] = 2000, ['cryogenic-science-pack'] = 3000,

    -- Warp Drive / Industrial Revolution 3
    ['wdm-ore-warponium'] = 20, ['helium-gas'] = 5, ['air-gas'] = 2, ['nitrogen-fluid'] = 2,
    ['rubber-wood'] = 3, charcoal = 3, bitumen = 3, ['lead-pure'] = 15, ['nickel-pure'] = 19,
    ['chromium-pure'] = 15, ['platinum-pure'] = 27, ['chromium-ingot'] = 20, ['nickel-ingot'] = 19,
    ['platinum-ingot'] = 27, ['rubber-natural'] = 3, ['carbon-plate'] = 40, ['tin-ore'] = 3,
    ['glass-ingot'] = 5, ['gold-ore'] = 20, ['iron-ingot'] = 5, ['copper-ingot'] = 5, ['tin-ingot'] = 6,
    ['gold-ingot'] = 23, ['steel-ingot'] = 30, ['bronze-ingot'] = 15, ['titanium-powder'] = 12,
    ['titanium-ingot'] = 25, ['lead-ingot'] = 15, ['ruby-gem'] = 80, ['diamond-gem'] = 200, sulfur = 50,

    -- Space Exploration, with additions by dOOm
    sand = 2, glass = 10, ['se-cryonite'] = 9, ['se-vulcanite'] = 8, ['se-beryllium-ore'] = 10,
    ['se-holmium-ore'] = 10, ['se-iridium-ore'] = 10, ['se-vitamelange'] = 10, ['se-naquium-ore'] = 30,
    ['se-satellite-telemetry'] = 1000, ['se-deep-space-transport-belt'] = 1800, ['se-deep-space-belt-black'] = 1800,
    ['se-observation-frame-gammaray'] = 1800, ['se-observation-frame-infrared'] = 1500,
    ['se-observation-frame-microwave'] = 1500, ['se-observation-frame-radio'] = 1500,
    ['se-observation-frame-uv'] = 1500, ['se-observation-frame-visible'] = 1500, ['se-observation-frame-xray'] = 1800,
    ['se-astrometric-data'] = 20000, ['se-conductivity-data'] = 5000, ['se-electromagnetic-field-data'] = 5000,
    ['se-quantum-phenomenon-data'] = 4000, ['se-atomic-data'] = 4000, ['se-significant-data'] = 115000,
    ['se-biological-insight'] = 2000, ['se-astronomic-insight'] = 30000, ['se-energy-insight'] = 30000,
    ['se-material-insight'] = 22000, ['se-space-water'] = 13, ['se-bio-sludge'] = 20,
    ['se-space-coolant-hot'] = 35, ['se-space-coolant-supercooled'] = 90, ['se-space-coolant-warm'] = 50,
    ['se-space-coolant-cold'] = 65, ['se-nutrient-gel'] = 25, ['se-methane-gas'] = 15,
    ['se-star-probe-data'] = 2000, ['se-void-probe-data'] = 5500,

    -- Bob's / Angel's, including names used by older integrations
    slag = 0.5, ['crushed-stone'] = 1, ['lead-ore'] = 2, quartz = 3, ['nickel-ore'] = 2,
    ['ingot-tin'] = 5, ['tin-plate'] = 25, solder = 25, ['silver-ore'] = 2, ['tungsten-ore'] = 3,
    ['zinc-ore'] = 3, ['bauxite-or'] = 3, ['bauxite-ore'] = 3, ['rutile-ore'] = 2, ['cobalt-ore'] = 4,
    ['nickel-plate'] = 8, ['gold-plate'] = 10, ['zinc-plate'] = 11, ['aluminium-plate'] = 7,
    silicon = 7, ['cobalt-plate'] = 70, alumina = 5, ['lithium-perchlorate'] = 60, ['gem-ore'] = 3,
    salt = 2, ['sodium-hydroxide'] = 1, resin = 2, rubber = 3, ['ruby-ore'] = 3, ['sapphire-ore'] = 3,
    ['emerald-ore'] = 3, ['amethyst-ore'] = 3, ['topaz-ore'] = 3, ['diamond-ore'] = 3,
    hydrogen = 1, deuterium = 4, oxygen = 0.5, chlorine = 1, ['hydrogen-chloride'] = 2,
    ['sulfur-dioxide'] = 2, ['hydrogen-sulfide'] = 2, ['nitrogen-dioxide'] = 2, ['nitric-acid'] = 2,
    ['tungstic-acid'] = 2, ['ferric-chloride-solution'] = 2, ['liquid-fuel'] = 3, ['lithia-water'] = 2,
    ['pure-water'] = 1, ['heavy-water'] = 1, ['enriched-fuel'] = 6,

    -- Krastorio 2, Yuoki, Bio Industries
    biomass = 10, ['raw-rare-metals'] = 10, ['raw-imersite'] = 25, ['mineral-water'] = 1,
    ['y-res1'] = 2, ['y-res2'] = 2, ['y-crush-yres1'] = 3, ['y-crush-yres2'] = 3, ['y-unicomp-a2'] = 5,
    ['stone-crushed'] = 1, ['wood-charcoal'] = 3, ['bi-seed'] = 3, ['bi-ash'] = 3, ['liquid-air'] = 0.1, nitrogen = 0.2,

    -- Exotic Industries
    ['ei_iron-chunk'] = 2, ['ei_copper-chunk'] = 2, ['ei_coal-chunk'] = 2, ['ei_gold-chunk'] = 10,
    ['ei_lead-chunk'] = 2, ['ei_neodym-chunk'] = 6, ['ei_sulfur-chunk'] = 10, ['ei_uranium-chunk'] = 14,
    ['ei_poor-iron-chunk'] = 2, ['ei_poor-copper-chunk'] = 2, ['ei_moon-rock'] = 10,
    ['ei_sulf-rock'] = 5, ['ei_mars-rock'] = 15, ['ei_uran-rock'] = 18, ['ei_exotic-rock'] = 20,
    ['ei_fluorite'] = 3, ['ei_glass'] = 5, ['ei_iron-ingot'] = 5,
    ['ei_copper-ingot'] = 5, ['ei_gold-ingot'] = 23, ['ei_steel-ingot'] = 30, ['ei_lead-ingot'] = 15,
    ['ei_neodym-ingot'] = 30, ['ei_energy-crystal'] = 100, ['ei_high-energy-crystal'] = 3000,
    ['ei_alien-seed'] = 10, ['ei_alien-resin'] = 10, ei_hydrogen = 0.2, ['ei_oxigen-gas'] = 0.2,
    ['ei_nitrogen-gas'] = 1, ['ei_ammonia-gas'] = 2, ['ei_dinitrogen-tetroxide-gas'] = 2,
    ['ei_space-data'] = 3000, ['ei_sun-data'] = 5000, ['ei_gas-giant-data'] = 4000, ['ei_black-hole-data'] = 10000,

    -- 248k, Maraxsis, Palus, Cerys
    el_materials_ceramic = 23, el_dirty_water = 0.05, el_aluminium_item = 8, el_materials_ALK = 100,
    fi_materials_gold = 20, fi_materials_neodym = 30, fi_materials_GFK = 28, fi_materials_titan = 25,
    el_acidic_water = 3, el_energy_crystal_item = 120, fi_acid_gas = 2, ['maraxsis-sand'] = 1, ['maraxsis-salt'] = 2,
    ['maraxsis-limestone'] = 2, ['maraxsis-saline-water'] = 0.1, ['maraxsis-coral'] = 2,
    ['maraxsis-atmosphere'] = 0.01, ['maraxsis-tropical-fish'] = 4, ['maraxsis-salted-fish'] = 4,
    ['maraxsis-hydrogen'] = 0.5, ['maraxsis-oxygen'] = 0.5, ['palusium-ore'] = 1,
    ['palusium-powder'] = 1000, ['palusium-plate'] = 50, ['nuclear-waste-solution'] = 30,
    ['plutonium-238'] = 1200, ['plutonium-239'] = 60000, ['cerys-nuclear-scrap'] = 3,
    ['methane-ice'] = 5, methane = 15, ['cerys-nitrogen-rich-minerals'] = 5
}

base['se-arcosphere'] = 1500000
for letter in ('abcdefgh'):gmatch('.') do base['se-arcosphere-' .. letter] = base['se-arcosphere'] end
for i = 1, 6 do
    base['angels-ore' .. i] = 2
    base['angels-ore' .. i .. '-crushed'] = 1
end
base['angels-slag'] = base.slag
base['angels-stone-crushed'] = base['crushed-stone']
for _, name in ipairs({
    'lead-ore', 'tin-ore', 'quartz', 'silver-ore', 'gold-ore', 'zinc-ore', 'bauxite-ore', 'nickel-ore',
    'rutile-ore', 'cobalt-ore', 'gem-ore', 'tin-plate', 'aluminium-plate', 'nickel-plate', 'gold-plate',
    'zinc-plate', 'cobalt-plate', 'solder', 'alumina', 'salt', 'sodium-hydroxide', 'resin', 'rubber',
    'ruby-ore', 'sapphire-ore', 'emerald-ore', 'amethyst-ore', 'topaz-ore', 'diamond-ore', 'hydrogen',
    'deuterium', 'oxygen', 'chlorine', 'hydrogen-chloride', 'sulfur-dioxide', 'hydrogen-sulfide',
    'nitrogen-dioxide', 'nitric-acid', 'tungstic-acid', 'ferric-chloride-solution', 'liquid-fuel',
    'lithia-water', 'pure-water', 'heavy-water', 'enriched-fuel', 'lithium-perchlorate'
}) do base['bob-' .. name] = base[name] end
for _, fluid in ipairs({'crude-oil', 'heavy-oil', 'light-oil', 'lubricant', 'petroleum-gas', 'sulfuric-acid'}) do
    base[fluid .. '-barrel'] = 30 + 50 * (base[fluid] or 7)
end

function Pricing_create_all_items_list(only_item_plus_recipe)
    local list = {}
    storage.Priced_Items = storage.Priced_Items or {}
    for name in pairs(prototypes.item) do
        if not excluded[name] and (not only_item_plus_recipe or prototypes.recipe[name]) then
            list[#list + 1] = name
            if base[name] then storage.Priced_Items[name] = base[name] end
        end
    end
    return list
end

-- Use only the named recipe's matching output. Both rolls gate each product;
-- summing expectations here does not merge or replace the actual rolls.
local function output(recipe, kind, name)
    local total = 0
    for _, product in ipairs(recipe.products) do
        if product.name == name and product.type == kind then
            local amount = product.amount or (product.amount_min + product.amount_max) / 2
            local interval = product.shared_probability
            local probability = product.independent_probability * (interval.max - interval.min)
            total = total + (amount + (product.extra_count_fraction or 0)) * probability
        end
    end
    return total
end

-- A frame resumes at the unresolved ingredient. Pending and failed are local
-- to this pass: neither cycles nor missing leaves trigger full rescans.
local function solver(prices)
    local values = {item = prices, fluid = {}}
    local failed = {item = {}, fluid = {}}
    local pending = {item = {}, fluid = {}}
    local stack = {}
    local function push(kind, name)
        local recipe = prototypes.recipe[name]
        if not recipe or excluded[name] or name:find('_expensive', 1, true) then return false end
        local ingredients = recipe.ingredients
        if #ingredients == 0 then return false end
        local amount = output(recipe, kind, name)
        if amount <= 0 then return false end
        pending[kind][name] = true
        stack[#stack + 1] = {kind = kind, name = name, ingredients = ingredients, index = 1,
            amount = amount, cost = 0, energy = recipe.energy / 3}
        return true
    end
    local function finish(node, price)
        stack[#stack] = nil
        pending[node.kind][node.name] = nil
        if price then values[node.kind][node.name] = price
        else failed[node.kind][node.name] = true end
    end
    return function(name)
        if prices[name] or failed.item[name] then return end
        if base[name] then prices[name] = base[name]; return end
        if not push('item', name) then failed.item[name] = true; return end
        while #stack > 0 do
            local node = stack[#stack]
            local ingredient = node.ingredients[node.index]
            if not ingredient then
                finish(node, node.cost > 0 and math.ceil(node.cost / node.amount) or nil)
            elseif ingredient.amount <= 0 then node.index = node.index + 1
            else
                local kind, id = ingredient.type, ingredient.name
                local price = values[kind][id] or base[id]
                if price then
                    -- Preserve the market's per-line markup and rounding.
                    node.cost = math.ceil(node.cost + price * ingredient.amount + 2 * #node.ingredients + node.energy)
                    node.index = node.index + 1
                elseif failed[kind][id] or pending[kind][id] or not push(kind, id) then
                    if not pending[kind][id] then failed[kind][id] = true end
                    finish(node, nil)
                end
            end
        end
    end
end

function Pricing_Add_Item_Price(name)
    storage.Priced_Items = storage.Priced_Items or {}
    local add = solver(storage.Priced_Items)
    add(name)
end

function Pricing_Create_Prices_List(only_item_plus_recipe)
    storage.Priced_Items = {}
    local names = Pricing_create_all_items_list(only_item_plus_recipe)
    local prices = storage.Priced_Items
    local add = solver(prices)
    for _, name in ipairs(names) do add(name) end
    local fallback = false
    for name, price in pairs(must_have_prices) do
        if prototypes.item[name] and not prices[name] then prices[name], fallback = price, true end
    end
    if fallback then
        -- Reconsider unresolved descendants now that missing packs have prices.
        add = solver(prices)
        for _, name in ipairs(names) do if not prices[name] then add(name) end end
    end
    local sorted = {}
    for name, price in pairs(prices) do
        if prototypes.item[name] and not excluded[name] then
            sorted[#sorted + 1] = {name = name, price = price}
        else prices[name] = nil end
    end
    table.sort(sorted, function(a, b)
        if a.price == b.price then return a.name < b.name end
        return a.price < b.price
    end)
    storage.Sorted_Item_Prices = sorted
end

function Pricing_Reset_Market_initial_prices()
    local actual = {}
    for _, row in ipairs(storage.Sorted_Item_Prices) do actual[row.name] = row.price end
    storage.Actual_Market_Prices = actual
end

function get_itens_to_pay_for_price(force, price, quant, except)
    if price <= 0 or quant < 1 then return {} end
    local never = {['uranium-fuel-cell'] = true, satellite = true}
    if ship_tiles then for _, name in pairs(ship_tiles) do never[name] = true end end
    if type(except) == 'string' then except = {except} end
    local function blocked(name)
        if never[name] or name:find('parameter', 1, true) then return true end
        if except then
            for _, part in ipairs(except) do if name:find(part, 1, true) then return true end end
        end
    end
    local minimum = math.floor(price / (quant < 2 and 10 or 500))
    local choices, fallback, recipes = {}, {}, force.recipes
    for _, row in ipairs(storage.Sorted_Item_Prices) do
        local name, p = row.name, row.price
        local recipe, item = recipes[name], prototypes.item[name]
        if p > 0 and p <= price and item and recipe and recipe.enabled and not recipe.hidden and not blocked(name) then
            local option = {name = name, price = p, cap = math.min(400, item.stack_size * 6)}
            fallback[#fallback + 1] = option
            if p >= minimum and not name:find('barrel', 1, true) then choices[#choices + 1] = option end
        end
    end
    if #choices < 5 then choices = fallback end
    if #choices == 0 then return {} end
    local best, highest = {}, 0
    for _ = 1, 20 do
        local items, cost, remaining = {}, 0, #choices
        while #items < quant and remaining > 0 and cost < price do
            local index = math.random(remaining)
            local choice = choices[index]
            choices[index], choices[remaining] = choices[remaining], choice
            remaining = remaining - 1
            local affordable = math.floor((price - cost) / choice.price)
            if affordable > 0 then
                local count = math.min(choice.cap, affordable)
                if #items + 1 < quant and remaining > 0 then
                    local q = math.min(choice.cap, (price - cost) / choice.price / 2)
                    count = math.min(count, math.random(math.ceil(q / 2), math.ceil(q)))
                end
                cost = cost + count * choice.price
                items[#items + 1] = {name = choice.name, count = count}
            end
        end
        if cost > highest then best, highest = items, cost end
        if highest >= price * 0.7 or #choices == 1 then break end
    end
    return best
end

function get_market_itens_for_force(force, forb_items, minimum_value, allow_disabled)
    minimum_value = minimum_value or 1
    local opt, forbidden = {}, {}
    if forb_items then for _, name in pairs(forb_items) do forbidden[name] = true end end
    local recipes = force.recipes
    for _, row in ipairs(storage.Sorted_Item_Prices) do
        local name, price = row.name, row.price
        local recipe = recipes[name]
        if recipe and prototypes.item[name] and ((recipe.enabled and not recipe.hidden) or (allow_disabled and not recipe.enabled))
            and price <= 65500 and price >= minimum_value and not name:find('barrel', 1, true) and not forbidden[name] then
            opt[#opt + 1] = {name = name, price = price}
        end
    end
    return opt
end

function IP_check_reset_prices(only_item_plus_recipe)
    if storage.Sorted_Item_Prices and storage.Priced_Items then
        for _, row in ipairs(storage.Sorted_Item_Prices) do
            if not prototypes.item[row.name] or excluded[row.name] then
                Pricing_Create_Prices_List(only_item_plus_recipe)
                return true
            end
        end
        return
    end
    Pricing_Create_Prices_List(only_item_plus_recipe)
    return true
end
