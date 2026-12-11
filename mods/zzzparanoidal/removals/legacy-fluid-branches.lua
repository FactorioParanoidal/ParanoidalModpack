-- The caller verifies that each complete branch is retired in this mod/settings profile.
-- No replacement is performed here: active fluids and machines already use canonical IDs.
return function(branch)
    for _, pair in ipairs({
        {"bob-carbon-dioxide", "angels-gas-carbon-dioxide"}, {"bob-dinitrogen-tetroxide", "angels-gas-dinitrogen-tetroxide"},
        {"bob-ferric-chloride-solution", "angels-liquid-ferric-chloride-solution"}, {"bob-hydrazine", "angels-gas-hydrazine"},
        {"bob-hydrogen-chloride", "angels-gas-hydrogen-chloride"}, {"bob-hydrogen-sulfide", "angels-gas-hydrogen-sulfide"},
        {"bob-nitric-oxide", "angels-gas-nitrogen-monoxide"},
        {"bob-brine", "angels-water-saline"}, {"bob-heavy-water", "angels-liquid-water-heavy"},
        {"bob-deuterium", "angels-gas-deuterium"},
    }) do
        local old, current = pair[1] .. "-barrel", pair[2] .. "-barrel"
        branch({old}, {old, "empty-" .. old}, current)
    end
    branch({"angels-paste-silver"}, {"angels-paste-silver"})

    -- Old Bob copies with only an Angels drain. Keep any copy a live branch still uses.
    for _, fluid in ipairs({"bob-brine", "bob-heavy-water", "bob-tungstic-acid"}) do
        local drain = "angels-water-void-" .. fluid
        branch({}, {drain}, nil, nil, {fluids = {fluid}, orphan_void = {[drain] = fluid}})
    end

    -- Old water fluids no longer made by the Bob pumps. Keep the fluid if a
    -- different producer still uses it (e.g. a configured lithia resource).
    branch({"bob-pure-water-barrel"}, {
        "bob-pure-water", "bob-pure-water-barrel", "empty-bob-pure-water-barrel", "angels-water-void-bob-pure-water",
    }, "angels-water-purified-barrel", nil, {fluids = {"bob-pure-water"}, orphan_void = {
        ["angels-water-void-bob-pure-water"] = "bob-pure-water",
    }})
    if not (data.raw.resource or {})["bob-lithia-water"] then
        branch({"bob-lithia-water-barrel"}, {"bob-lithia-water-barrel", "empty-bob-lithia-water-barrel", "bob-pure-water-from-lithia"},
            nil, nil, {fluids = {"bob-lithia-water"}})
    end

    -- Angel's Smelting already points the aluminium tier's recipes at brass.
    branch({"bob-aluminium-pipe"}, {"bob-aluminium-pipe"}, "bob-brass-pipe", nil,
        {entities = {pipe = {"bob-aluminium-pipe"}}})
    branch({"bob-aluminium-pipe-to-ground"}, {"bob-aluminium-pipe-to-ground"}, "bob-brass-pipe-to-ground", nil,
        {entities = {["pipe-to-ground"] = {"bob-aluminium-pipe-to-ground"}}})

    for _, fluid in ipairs({
        "bob-carbon-dioxide", "bob-chlorine", "bob-dinitrogen-tetroxide", "bob-ferric-chloride-solution",
        "bob-glycerol", "bob-hydrazine", "bob-hydrogen-chloride", "bob-hydrogen-sulfide", "bob-liquid-air",
        "bob-nitric-acid", "bob-nitric-oxide", "bob-nitrogen", "bob-nitrogen-dioxide", "bob-oxygen", "bob-sulfur-dioxide",
    }) do
        branch({}, {}, nil, nil, {fluids = {fluid}})
    end

    branch({"bob-sodium-bicarbonate", "bob-ammonium-chloride", "bob-ammoniated-brine-barrel"}, {
        "bob-sodium-bicarbonate", "bob-ammonium-chloride-reprocessing", "bob-ammoniated-brine",
        "bob-ammoniated-brine-barrel", "empty-bob-ammoniated-brine-barrel", "angels-water-void-bob-ammoniated-brine",
    }, nil, nil, {fluids = {"bob-ammoniated-brine"}, orphan_void = {
        ["angels-water-void-bob-ammoniated-brine"] = "bob-ammoniated-brine",
    }})
    branch({"bob-sulfuric-nitric-acid-barrel"}, {
        "bob-sulfuric-nitric-acid", "bob-sulfuric-nitric-acid-barrel", "empty-bob-sulfuric-nitric-acid-barrel",
        "angels-water-void-bob-sulfuric-nitric-acid",
    }, nil, nil, {fluids = {"bob-sulfuric-nitric-acid"}, orphan_void = {
        ["angels-water-void-bob-sulfuric-nitric-acid"] = "bob-sulfuric-nitric-acid",
    }})
    if not mods.angelsindustries then
        branch({"angels-gas-ethylene-oxide-barrel", "angels-liquid-ethylene-carbonate-barrel"}, {
            "angels-gas-ethylene-oxide", "angels-liquid-ethylene-carbonate", "angels-gas-ethylene-oxide-barrel",
            "empty-angels-gas-ethylene-oxide-barrel", "angels-liquid-ethylene-carbonate-barrel",
            "empty-angels-liquid-ethylene-carbonate-barrel", "angels-chemical-void-angels-gas-ethylene-oxide",
        }, nil, nil, {fluids = {"angels-gas-ethylene-oxide", "angels-liquid-ethylene-carbonate"}, orphan_void = {
            ["angels-chemical-void-angels-gas-ethylene-oxide"] = "angels-gas-ethylene-oxide",
        }})
    end

    local water = {"bob-water-pump", "bob-water-pump-2", "bob-water-pump-3", "bob-water-pump-4"}
    local water_recipes = {table.unpack(water)}
    for _, name in ipairs({"bob-pure-water-pump", "bob-ground-water"}) do
        if data.raw.recipe[name] then water_recipes[#water_recipes + 1] = name end
    end
    branch(water, water_recipes, nil, nil, {
        entities = {["assembling-machine"] = water}, categories = {"bob-water-pump"},
        technologies = {"bob-water-bore-1", "bob-water-bore-2", "bob-water-bore-3", "bob-water-bore-4"},
    })
    local air = {"bob-air-pump", "bob-air-pump-2", "bob-air-pump-3", "bob-air-pump-4"}
    branch({air[1], air[2], air[3], air[4], "bob-void-pump", "bob-hydrogen-peroxide-barrel"}, {
        air[1], air[2], air[3], air[4], "bob-void-pump", "bob-liquid-air",
        "void-bob-oxygen", "void-bob-hydrogen", "void-bob-nitrogen", "void-bob-chlorine", "void-bob-hydrogen-chloride",
        "void-bob-sulfur-dioxide", "void-steam", "void-petroleum-gas", "void-bob-deuterium", "void-bob-hydrogen-sulfide",
        "void-ammonia", "void-bob-carbon-dioxide", "bob-nitrogen", "bob-nitrogen-dioxide", "bob-nitric-acid",
        "bob-sulfuric-acid-2", "bob-hydrogen-peroxide", "bob-hydrazine", "bob-hydrogen-peroxide-barrel",
        "empty-bob-hydrogen-peroxide-barrel",
    }, nil, nil, {entities = {["assembling-machine"] = air, furnace = {"bob-void-pump"}},
        categories = {"bob-air-pump", "bob-void-fluid"}, fluids = {"bob-hydrogen-peroxide"},
        technologies = {"bob-air-compressor-1", "bob-air-compressor-2", "bob-air-compressor-3", "bob-air-compressor-4", "bob-void-fluid", "bob-nitrogen-processing"},
        exclusive_recipe = {['void-steam'] = 'bob-void-fluid'},
    })
    branch({"bob-electrolyser"}, {"bob-electrolyser", "bob-water-electrolysis", "bob-salt-water-electrolysis", "bob-deuterium", "bob-brine-electrolysis"},
        "angels-electrolyser", nil, {entities = {["assembling-machine"] = {"bob-electrolyser"}}, categories = {"bob-electrolysis"}})

    if mods.valves then
        for _, row in ipairs({
            {"one-way-valve", "bob-valve", "angels-valve-one-way", "valves-one_way"},
            {"overflow-valve", "bob-overflow-valve", "angels-valve-overflow", "valves-overflow"},
            {"top-up-valve", "bob-topup-valve", "angels-valve-top-up", "valves-top_up"},
        }) do
            local base, bob, angels, current = table.unpack(row)
            if data.raw.valve[current] and not data.raw.valve[current].hidden and data.raw.recipe[current] and not data.raw.recipe[current].hidden then
                branch({base}, {}, current, nil, {entities = {valve = {base}}})
                branch({bob}, {bob}, current, nil, {entities = {valve = {bob}}})
                branch({angels}, {angels}, current, nil, {entities = {valve = {angels}}, factoriopedia = true})
            end
        end
    end
end
