-- Each prototype covers the interval after the preceding max_level. The
-- prerequisite is the preceding *prototype*, not the last level it covers.
-- Keep the original names (including case), so both old forces and late
-- overrides continue to address the same ranges.
return function(spec)
    local list, first, prerequisite = {}, 1, spec.requires
    local icon = spec.icon_path or ('__expanded-rocket-payloads-continued__/graphic/' .. spec.icon .. '.png')
    for i, band in ipairs(spec.levels) do
        local last, formula, seconds = band[1], band[2], band[3]
        local name = spec.name .. '-' .. first
        list[i] = {
            type = 'technology', name = name, order = band.order or spec.order,
            icon = icon, icon_size = spec.icon_size or 128,
            upgrade = spec.upgrade, prerequisites = {prerequisite}, max_level = last,
            effects = {{type = spec.effect, modifier = spec.bonus}},
            unit = {count_formula = formula, time = seconds, ingredients = {{spec.pack, 1}}},
        }
        prerequisite = name
        if last == 'infinite' then break end
        first = last + 1
    end
    data:extend(list)
end
