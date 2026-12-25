-- Final Beta 8 values, after the current pack's recipe/menu/stack patches.
-- New-game port: save migrations are intentionally outside this component.
local prototypes = require("prototypes.modules-beta8.data")
local integration = require("prototypes.modules-beta8.integration")

local stack_sizes = mods["paranoidal-stack-sizes"] and require("__paranoidal-stack-sizes__/config").module_items
local function local_stack_size(prototype)
    local kind, name = prototype.type, prototype.name
    local previous = (data.raw[kind] or {})[name] or data.raw.item[name]
    if previous then return previous.stack_size end
    if kind == "module" then return data.raw.module["speed-module"].stack_size end
    if kind == "tool" then return data.raw.tool["automation-science-pack"].stack_size end
    return data.raw.item["electronic-circuit"].stack_size
end
for _, prototype in ipairs(prototypes) do
    if defines.prototypes.item[prototype.type] then
        prototype.stack_size = stack_sizes
            and assert(stack_sizes[prototype.name], "Отсутствует размер стопки модуля: " .. prototype.name)
            or local_stack_size(prototype)
    end
    -- Module research consumes actual tools. Bob 2.0 defines these as items.
    if prototype.type == "tool" then
        data.raw.item[prototype.name] = nil
    end
end
data:extend(prototypes)

-- On the lower side plate, clear of the tower and the front panel.
local lab = assert(data.raw.lab["lab-module"])
lab.circuit_connector = circuit_connector_definitions.create_single(universal_connector_template,
    {variation = 18, main_offset = util.by_pixel(31, 24), shadow_offset = util.by_pixel(35, 29)})
lab.circuit_wire_max_distance = lab_circuit_wire_max_distance

-- Only omit families their producers explicitly did not register. A missing required entry still fails.
local excluded = {}
if not settings.startup["bobmods-assembly-electronicmachines"].value then
    for _, name in ipairs({"bob-electronics-machine-1", "bob-electronics-machine-2", "bob-electronics-machine-3",
        "electronics-machine-4", "electronics-machine-5"}) do excluded[name] = true end
end
local function present(entries)
    local result = {}
    for _, entry in ipairs(entries) do
        if not excluded[entry.name] then result[#result + 1] = entry end
    end
    return result
end

for _, entry in ipairs(present(integration.machine_categories)) do
    local machine = assert(data.raw["assembling-machine"][entry.name])
    -- Machines derived from one donor sometimes share the category array.
    local categories, seen = {}, {}
    for i, category in ipairs(machine.crafting_categories) do
        categories[i], seen[category] = category, true
    end
    for _, category in ipairs(entry.categories) do
        if not seen[category] then
            categories[#categories + 1], seen[category] = category, true
        end
    end
    if #categories ~= #machine.crafting_categories then machine.crafting_categories = categories end
end

-- This snapshot supplies its own bodies and offsets after Bob and Reskins.
-- Tier I also contains an older three-light sheet under the eight-light ID.
-- Choose the complete sheet, keeping the original order of distinct styles.
local function install_beacon(entry)
    local beacon = assert(data.raw.beacon[entry.name])
    beacon.icon, beacon.icons = nil, nil
    for field, value in pairs(entry.fields) do beacon[field] = table.deepcopy(value) end
    local graphics = beacon.graphics_set
    local styles, indices = {}, {}
    for _, style in ipairs(graphics.module_visualisations or {}) do
        local key = style.art_style
        local index = indices[key]
        if not index then
            index = #styles + 1
            indices[key] = index
        end
        -- In the port's data the later copy is the nine-variation sheet
        -- (one empty socket plus eight filled tiers), not the vanilla one.
        styles[index] = style
        if not beacon.quality_affects_module_slots then
            -- The source art has 2/4/6 sockets. The final machines take 2/3/4.
            -- Do not reposition layers, or trim by a module's *tier* count.
            for i = #style.slots, beacon.module_slots + 1, -1 do style.slots[i] = nil end
        end
    end
    if #styles > 0 then graphics.module_visualisations = styles end
end
for _, entry in ipairs(integration.beacons) do install_beacon(entry) end

local module_technologies = {}
for _, name in ipairs(integration.module_technologies) do module_technologies[name] = true end
for _, entry in ipairs(present(integration.downstream)) do
    local technology = assert(data.raw.technology[entry.name])
    local prerequisites, seen = {}, {[technology.name] = true}
    local function add(name)
        if seen[name] then return end
        prerequisites[#prerequisites + 1], seen[name] = name, true
    end
    for _, name in ipairs(technology.prerequisites or {}) do
        if not module_technologies[name] then add(name) end
    end
    for _, name in ipairs(entry.prerequisites) do
        assert(data.raw.technology[name], "Отсутствует предок " .. name .. " для " .. entry.name)
        add(name)
    end
    technology.prerequisites = prerequisites
end

local restored = {}
for _, name in ipairs(integration.items) do restored[name] = true end
local filter = data.paranoidal_space_age_filter
for name, module in pairs(data.raw.module) do
    local planet_module = filter and filter.is_space_age and filter.is_space_age(module)
    if not restored[name] and not name:find("^creative%-mod_") and not planet_module then
        module.hidden = true
        local recipe = data.raw.recipe[name]
        if recipe then recipe.enabled = false; recipe.hidden = true end
    end
end

-- Replace only module inputs here; unrelated current material costs are untouched.
for _, entry in ipairs(present(integration.consumers)) do
    local recipe = assert(data.raw.recipe[entry.name], "Отсутствует рецепт-потребитель модуля: " .. entry.name)
    local ingredients = {}
    for _, ingredient in ipairs(recipe.ingredients or {}) do
        local name = ingredient.name or ingredient[1]
        if (ingredient.type or "item") ~= "item" or not data.raw.module[name] then
            ingredients[#ingredients + 1] = table.deepcopy(ingredient)
        end
    end
    for _, ingredient in ipairs(entry.modules) do
        local name = ingredient.name or ingredient[1]
        assert(data.raw.module[name], "Отсутствует модуль " .. name .. " для " .. entry.name)
        ingredients[#ingredients + 1] = table.deepcopy(ingredient)
    end
    recipe.ingredients = ingredients
end

-- 1.1 used a whitelist per module. 2.0 uses productivity and category gates
-- on the recipe. Keep the different God / ordinary / Raw restrictions.
local allowed = {}
for category, recipes in pairs(integration.limits) do
    for _, name in ipairs(recipes) do
        allowed[name] = allowed[name] or {}
        allowed[name][category] = true
    end
end
local ordered_categories, unrestricted = {}, {}
for category in pairs(data.raw["module-category"]) do ordered_categories[#ordered_categories + 1] = category end
table.sort(ordered_categories)
for _, category in ipairs(ordered_categories) do
    if integration.limits[category] == nil then unrestricted[#unrestricted + 1] = category end
end
-- Most recipes have the same baseline. Materialise a private list, not a
-- shared default that the later Mercury, solder or quality passes could edit.
local function categories_for(permitted)
    if not permitted then return {table.unpack(unrestricted)} end
    local result = {}
    for _, category in ipairs(ordered_categories) do
        if integration.limits[category] == nil or permitted[category] then result[#result + 1] = category end
    end
    return result
end
for name, recipe in pairs(data.raw.recipe) do
    recipe.allowed_module_categories = categories_for(allowed[name])
    recipe.allow_productivity = allowed[name] ~= nil
end

require("tweaks.recipe.module-productivity-beta8")
require("tweaks.entity.module-compatibility-beta8")
require("tweaks.entity.module-slots-beta8")
require("tweaks.technology.god-module-duplicate")
