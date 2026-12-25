-- Recipe ID, material, batch size, seconds at crafting speed one. Keep the
-- ground station recipe group and the technology's unlock list in lockstep.
local M = {
    standard = {
        {'iron', 'iron-plate', 100, 2}, {'copper', 'copper-plate', 100, 2},
        {'steel', 'steel-plate', 100, 4}, {'stone', 'stone-brick', 100, 2},
        {'uranium', 'uranium-ore', 50, 2}, {'coal', 'coal', 50, 2},
    },
    extra = {},
}
if mods['space-age'] then
    M.extra = {
        {'tungsten-plate', 'tungsten-plate', 100, 2}, {'tungsten-carbide', 'tungsten-carbide', 100, 2},
        {'calcite', 'calcite', 50, 2}, {'holmium-ore', 'holmium-ore', 100, 2},
        {'carbon-fiber', 'carbon-fiber', 100, 2}, {'lithium-plate', 'lithium-plate', 100, 2},
    }
end

function M.append_recipes(list, entries)
    for _, row in ipairs(entries) do
        list[#list + 1] = {
            type = 'recipe', name = row[1] .. '-delivery', enabled = false, auto_recycle = false,
            ingredients = {}, results = {{type = 'item', name = row[2], amount = row[3]}},
            energy_required = row[4], categories = {'auto-fabricator'}, subgroup = 'building-recipies',
        }
    end
end

function M.unlocks()
    local names = {'orbital-fabricator-component', 'fabricator-shuttle', 'refurbish-fabricator-shuttle', 'ground-auto-fabricator'}
    for _, entry in ipairs(M.standard) do names[#names + 1] = entry[1] .. '-delivery' end
    names[#names + 1] = 'repurpose-fabricator-shuttle'
    for _, entry in ipairs(M.extra) do names[#names + 1] = entry[1] .. '-delivery' end
    return names
end
return M
