-- Assembly, payload return and repurposing describe the same four hulls.
-- Keep the output order of the old dismantling recipes independent of the bill
-- of materials. A refit is a separate transaction, not a reverse craft.
local shuttles = {
    {id = 'space-shuttle', landed = 'landed-shuttle', icon = 'dreamchaser', engines = 20,
        cargo = 'space-lab-payload', count = 1, dismantle = {1, 2, 3}},
    {id = 'spy-shuttle', landed = 'landed-spy-shuttle', icon = 'spy-shuttle', engines = 20,
        cargo = 'telescope-components', count = 3, dismantle = {1, 2, 3}},
    {id = 'mining-shuttle', landed = 'landed-mining-shuttle', icon = 'mining-shuttle', engines = 30,
        cargo = 'autonomous-space-mining-drone', count = 5, build = {1, 3, 2}, dismantle = {3, 1, 2}},
    {id = 'fabricator-shuttle', landed = 'landed-fabricator-shuttle', icon = 'fabricator-shuttle', engines = 50,
        cargo = 'orbital-fabricator-component', count = 1, build = {3, 1, 2}, dismantle = {3, 1, 2}, time = 800},
}
local graphic = '__expanded-rocket-payloads-continued__/graphic/'
local function item(name, amount) return {type = 'item', name = name, amount = amount} end
local function parts(shuttle, order)
    local list = {item('satellite-thruster', shuttle.engines), item('shuttle-hull', 1), item(shuttle.cargo, shuttle.count)}
    if order then return {list[order[1]], list[order[2]], list[order[3]]} end
    return list
end

function shuttles.payload(index)
    local shuttle = shuttles[index]
    return {
        type = 'item', name = shuttle.id, icon = graphic .. shuttle.icon .. '-32.png', icon_size = 32,
        subgroup = 'Space-Shuttles', stack_size = 1, weight = 1000, send_to_orbit_mode = 'automated',
        rocket_launch_products = {item(shuttle.landed, 1)},
    }
end

function shuttles.assembly(index)
    local shuttle = shuttles[index]
    local recipe = {
        type = 'recipe', name = shuttle.id, categories = {'satellite-crafting'}, subgroup = 'Space-Shuttles',
        enabled = false, energy_required = shuttle.time or 480, ingredients = parts(shuttle, shuttle.build),
        results = {item(shuttle.id, 1)},
    }
    if shuttle.id == 'fabricator-shuttle' then recipe.auto_recycle = false end
    return recipe
end

function shuttles.repurpose(index)
    local shuttle = shuttles[index]
    local name = 'repurpose-' .. shuttle.id
    return {
        type = 'recipe', name = name, energy_required = 1600, enabled = false,
        ingredients = {item(shuttle.id, 1)}, results = parts(shuttle, shuttle.dismantle),
        icon = graphic .. name .. '-32.png', icon_size = 32, subgroup = 'shuttle-processies',
        order = 'c', categories = {'satellite-crafting'},
    }
end

return shuttles
