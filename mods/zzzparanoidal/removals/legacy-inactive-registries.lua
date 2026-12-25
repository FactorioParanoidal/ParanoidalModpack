-- Named leftovers only. The shared pass still checks live recipe/machine uses and prerequisites.
return function(branch)
    for _, name in ipairs({
        "angels-barreling", "angels-bio-fuel", "barrelling", "bob-void",
        "yrcat-eg1", "yrcat-eg2", "yrcat-eg3", "yrcat-mf1b", "yrcat-mf1gm", "yrcat-mf2", "yrcat-mf2b",
        "yrcat-pump", "yrcat_pump_2", "yrcat_refine_a", "yrcat_refine_b", "yrcat_refine_c", "yrcat_refine_d",
        "yrcat_smoker", "yrcat_transform", "yuoki-archaeology", "yuoki-defense", "yuoki-energy", "yuoki-pipe",
        "yuoki-watergen", "yuoki_science_ultimate", "yuoki_tech_ultimate",
    }) do
        branch({}, {}, nil, nil, {categories = {name}})
    end

    -- Keep migration witnesses (e.g. repair-pack, sodium II) and scripted satellite tracking.
    for _, name in ipairs({
        "angels-bio-nutrient-paste-3", "angels-bio-pressing-3", "angels-bio-refugium-fish-3",
        "angels-bio-refugium-hatchery-3", "angels-bio-refugium-puffer-5", "angels-composting",
        "angels-fusion-power-2", "angels-oil-steam-cracking-1", "angels-powder-metallurgy-1",
        "bi-tech-advanced-biotechnology-2", "bi-tech-bio-cannon", "bob-aluminium-processing",
        "bob-chemical-processing-1", "bob-chemical-processing-2", "bob-deuterium-fuel-cell-2",
        "bob-deuterium-fuel-reprocessing", "bob-electrolysis-2", "bob-gem-processing-1", "bob-gold-processing",
        "bob-heavy-water-processing", "bob-hydrazine", "bob-invar-processing", "bob-lead-processing",
        "bob-modules-5", "bob-nickel-processing", "bob-thorium-fuel-reprocessing", "bob-thorium-plutonium-fuel-cell",
        "bob-wood-processing", "bob-zinc-processing", "bobingabout-enrichment-process", "coal-liquefaction",
    }) do
        local technology = data.raw.technology[name]
        if technology and not technology.research_trigger and not next(technology.effects or {})
            and technology.max_level ~= "infinite" then
            branch({}, {}, nil, nil, {technologies = {name}})
        end
    end
end
