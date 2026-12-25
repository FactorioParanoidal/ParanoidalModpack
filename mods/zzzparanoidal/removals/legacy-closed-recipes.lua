-- Only closed routes. Homonymous items and fluids may still be in production.
return function(branch)
    for _, name in ipairs({
        -- Petrochem replaces these base/Bob routes. Keep basic-oil-processing and sulfur:
        -- Tight Spot enables those exact recipe IDs.
        "advanced-oil-processing", "coal-liquefaction", "heavy-oil-cracking", "light-oil-cracking",
        "solid-fuel-from-heavy-oil", "solid-fuel-from-light-oil", "solid-fuel-from-petroleum-gas",
        "ammonia", "bob-oil-processing", "bob-coal-cracking", "bob-petroleum-gas-cracking",
        "bob-carbon-dioxide-oil-processing", "bob-carbon-dioxide", "bob-dinitrogen-tetroxide",
        "bob-ferric-chloride-solution", "bob-glycerol", "bob-heavy-water", "bob-hydrogen-chloride",
        "bob-hydrogen-sulfide", "bob-nitric-oxide", "bob-sulfur-2", "bob-sulfur-3", "bob-sulfur-dioxide",
        "bob-sulfuric-acid-3", "bob-sodium-hydroxide-sink", "bob-tungstic-acid", "bob-brine",
        "bob-enriched-fuel-from-hydrazine", "bob-solid-fuel-from-hydrogen", "bob-carbon-from-wood",
        "bob-resin-oil", "bob-resin-wood", "bob-synthetic-wood",
        -- Keep the products and their active Angels casting/refining routes.
        "angels-concrete", "angels-ore5-smelting", "angels-ore6-smelting", "angels-powder-silicon",
        "angels-rod-iron", "angels-solid-manganese-oxide", "angels-solid-zinc-oxide",
        "angels-liquid-molten-chrome", "angels-liquid-molten-manganese",
        "bob-alumina", "bob-aluminium-plate", "bob-cobalt-oxide", "bob-cobalt-oxide-from-copper",
        "bob-cobalt-plate", "bob-gold-plate", "bob-lead-oxide", "bob-lead-oxide-2", "bob-lead-plate-2",
        "bob-nickel-plate", "bob-powdered-tungsten", "bob-silver-from-lead", "bob-silver-nitrate",
        "bob-silver-plate", "bob-titanium-plate", "bob-tungsten-oxide", "bob-zinc-plate", "tungsten-plate",
        "bob-brass-alloy", "bob-bronze-alloy", "bob-cobalt-steel-alloy", "bob-copper-tungsten-alloy",
        "bob-gunmetal-alloy", "bob-invar-alloy", "bob-nitinol-alloy", "bob-solder", "bob-solder-alloy",
        "bob-solder-alloy-lead", "bob-tinned-copper-cable", "bob-gilded-copper-cable", "bob-fibreglass-board",
        "tungsten-carbide", "bobingabout-enrichment-process", "bob-plutonium-nucleosynthesis",
        -- Disabled BI alternatives. The arboretum recipes are read by its control script.
        "bi-liquid-air", "bi-nitrogen", "bi-resin-wood", "bi-stone-brick", "bi-sulfur",
        "angels-solid-sodium-hypochlorite-decomposition", "angels-thermal-water-purification",
    }) do
        branch({}, {name})
    end

    for _, name in ipairs({"bi-acid", "angels-gas-nitrogen-monoxide-2"}) do
        branch({}, {name}, nil, nil, {locked_recipe = name})
    end
    local oil = data.raw.technology["advanced-oil-processing"]
    if oil and oil.enabled == false then
        local name = "oil-processing-heavy"
        branch({}, {name}, nil, nil, {locked_recipe = name})
    end

    -- Unassigned sorting slots have no ore output. Keep any slot reused by another integration.
    for _, name in ipairs({"angels-ore-chunk-mix7-processing", "angels-ore-crystal-mix4-processing",
        "angels-ore-pure-mix3-processing"}) do
        local recipe = data.raw.recipe[name]
        if recipe and recipe.results and #recipe.results == 1 and recipe.results[1].type == "item"
            and recipe.results[1].name == "angels-void" then
            branch({}, {name})
        end
    end

    -- ERP's thorium alternative lost its unlock; keep the uranium recipe and the generator.
    local rtg, thorium = "radioisotope-thermoelectric-generator", "radioisotope-thermoelectric-generator-thorium"
    local recipe, alternate = data.raw.recipe[rtg], data.raw.recipe[thorium]
    local function produces_generator(definition)
        local results = definition and definition.results
        return results and #results == 1 and results[1].type == "item" and results[1].name == rtg
    end
    if recipe and not recipe.hidden and produces_generator(recipe) and produces_generator(alternate) then
        branch({}, {thorium}, rtg, nil, {locked_recipe = thorium})
    end

    -- Keep the Angels fuel and spent cell. Surviving Bob-cell consumers retain the old loop.
    if data.raw.item["angels-depleted-thorium-fuel-cell"] then
        branch({"bob-thorium-fuel-cell", "bob-thorium-plutonium-fuel-cell", "bob-depleted-thorium-fuel-cell"},
            {"bob-thorium-fuel-cell", "bob-thorium-plutonium-fuel-cell", "bob-thorium-fuel-reprocessing"},
            "angels-thorium-fuel-cell")
    end
    branch({}, {"bob-thorium-processing"}, "bob-thorium-232")

    -- These plate-to-melt loops are disabled by anti-exploit. Chrome and manganese
    -- use the similar IDs for a working primary smelt; do not include them here.
    for _, metal in ipairs({
        "aluminium", "brass", "bronze", "cobalt", "cobalt-steel", "copper", "glass", "gold",
        "gunmetal", "invar", "iron", "lead", "magnesium", "nickel", "nitinol", "platinum",
        "silicon", "silver", "solder", "steel", "tin", "titanium", "zinc",
    }) do
        branch({}, {"molten-" .. metal .. "-remelting"})
    end

    -- Achievements and simulations still name these fish. IC derives its control-post
    -- exclusions from producing recipes, even hidden ones: keep one registered source.
    local normal = (data.raw["mod-data"] or {})["ic-normal-result"]
    for i = 0, 2 do
        local breeding, keeping = "angels-alien-fish-" .. i .. "-raw", "angels-fish-keeping-" .. i
        if not normal then
            branch({}, {breeding})
            branch({}, {keeping})
        elseif data.raw.recipe[breeding] and normal.data.recipes[breeding] and normal.data.recipes[keeping] then
            branch({}, {keeping})
        end
        branch({}, {"angels-fish-butchery-" .. i})
        branch({}, {"angels-fish-pressing-" .. i})
    end

    local ovens = {"angels-sintering-oven", "angels-sintering-oven-2", "angels-sintering-oven-3"}
    branch(ovens, ovens, "angels-sintering-oven-4", nil, {entities = {["assembling-machine"] = ovens}})
    branch({"bob-distillery"}, {"bob-distillery"}, "chemical-plant", nil,
        {entities = {furnace = {"bob-distillery"}}})
    for _, tier in ipairs({"stone", "steel", "electric"}) do
        local name = "bob-" .. tier .. "-chemical-furnace"
        branch({name}, {name}, tier .. "-furnace", nil, {
            entities = {["assembling-machine"] = {name}},
            technologies = data.raw.technology[name] and {name} or nil,
        })
    end
    -- These are the retired AAI features, not Bob's working area-drill tiers.
    branch({"area-mining-drill"}, {"area-mining-drill"}, "electric-mining-drill", nil, {
        entities = {["mining-drill"] = {"area-mining-drill"}}, technologies = {"area-mining-drill"},
    })
    branch({"fuel-processor", "processed-fuel"}, {"fuel-processor", "processed-fuel"}, nil, nil, {
        entities = {["assembling-machine"] = {"fuel-processor"}}, technologies = {"fuel-processing"},
        categories = {"fuel-processing"},
    })
    branch({"angels-ground-water-pump"}, {"angels-ground-water-pump"}, "offshore-pump", nil,
        {entities = {["offshore-pump"] = {"angels-ground-water-pump"}}})

    -- Each unique projectile and its wave are owned by one hidden ammo recipe.
    for tier, variant in ipairs({"basic", "standard", "advanced"}) do
        local name = "bi-seed-bomb-" .. variant
        branch({name}, {name}, nil, nil, {item_type = "ammo", projectiles = {
            "seed-bomb-projectile-" .. tier, "seed-bomb-wave-" .. tier,
        }})
    end
end
