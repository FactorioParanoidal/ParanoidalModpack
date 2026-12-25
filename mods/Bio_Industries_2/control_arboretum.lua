-- The radar scan is the work cycle. Read recipe requirements from the installed
-- prototypes, not from an assumed amount of water, seedlings or fertilizer.
local trees = require('control_tree')
local M = {}
local alien = BioInd.AB_tiles()
local normal = alien and 'vegetation-green-grass-3' or 'grass-3'
local rich = alien and 'vegetation-green-grass-1' or 'grass-1'
local modes = {
    ['bi-arboretum-r1'] = {plant=true},
    ['bi-arboretum-r2'] = {soil=normal},
    ['bi-arboretum-r3'] = {soil=rich},
    ['bi-arboretum-r4'] = {soil=normal, plant=true, fertilizer='fertilizer'},
    ['bi-arboretum-r5'] = {soil=rich, plant=true, fertilizer='bi-adv-fertilizer'},
}
local recipes
function M.get_recipes()
    if recipes then return recipes end
    recipes = {}
    for i=1,5 do
        local name = 'bi-arboretum-r' .. i
        local recipe = prototypes.recipe[name]
        if recipe then
            local cost = {items={}, fluids={}}
            for _, ingredient in pairs(recipe.ingredients) do
                local group = ingredient.type == 'item' and cost.items or cost.fluids
                group[ingredient.name] = (group[ingredient.name] or 0) + ingredient.amount
            end
            recipes[name] = cost
        end
    end
    return recipes
end

local function have_ingredients(base, inventory, cost, quality, fertilizer)
    local can_improve = true
    for name, amount in pairs(cost.items) do
        if inventory.get_item_count{name=name, quality=quality} < amount then
            if name ~= fertilizer then return false end
            can_improve = false
        end
    end
    for name, amount in pairs(cost.fluids) do
        if base.get_fluid_count(name) < amount then return false end
    end
    return true, can_improve
end

-- The built-in terraformer recipes have one fluid (water) and ordinary, untagged
-- stackable items. No world callbacks may intervene between debit and refund.
local function pay(base, inventory, cost, quality, keep)
    local items, fluids = {}, {}
    local function refund()
        for _, fluid in ipairs(fluids) do base.insert_fluid(fluid) end
        for _, item in ipairs(items) do inventory.insert(item) end
    end
    for name, count in pairs(cost.items) do
        if name ~= keep then
            local paid = inventory.remove{name=name, count=count, quality=quality}
            if paid > 0 then items[#items+1] = {name=name, count=paid, quality=quality} end
            if paid ~= count then refund(); return end
        end
    end
    for name, amount in pairs(cost.fluids) do
        local left = amount
        for i=1,base.fluids_count do
            local fluid = base.get_fluid(i)
            if fluid and fluid.name == name and fluid.amount > 0 then
                local paid = base.extract_fluid{name=name, amount=math.min(left, fluid.amount), temperature=fluid.temperature}
                if paid > 0 then fluids[#fluids+1] = {name=name, amount=paid, temperature=fluid.temperature} end
                left = left - paid
                if left <= 0 then break end
            end
        end
        if left > 0 then refund(); return end
    end
    return refund
end

local function target(surface, origin, mode, can_improve)
    local fertility = trees.fertility
    for _=1,10 do
        local p = {x=origin.x + math.random(-75,75), y=origin.y + math.random(-75,75)}
        local current = mode.soil and surface.get_tile(p).name
        local eligible = not mode.soil or (fertility[current] and not trees.get_barren_tiles()[current])
        if eligible then
            local improve = mode.soil and prototypes.tile[mode.soil] and fertility[current] < fertility[mode.soil]
            local soil = improve and trees.fertilized_tile(current, mode.soil)
            if mode.plant then
                -- An already fertile tile needs only the seed and water. Never
                -- downgrade an unpaid improvement into a free planting there.
                if (not soil or can_improve) and surface.can_place_entity{name='seedling', position=p, force='neutral'} then
                    return p, soil
                end
            elseif improve then return p, soil end
        end
    end
end

function M.process(entry, tick)
    local base = entry.base
    if not (base and base.valid and base.active) then return end
    local recipe, quality = base.get_recipe()
    if not recipe then return end
    local mode, cost = modes[recipe.name], M.get_recipes()[recipe.name]
    if not mode or not cost then return end
    local inventory = base.get_inventory(defines.inventory.crafter_input)
    local rank = quality and quality.name or 'normal'
    if not inventory then return end
    local ready, can_improve = have_ingredients(base, inventory, cost, rank, mode.fertilizer)
    if not ready then return end
    local surface = base.surface
    local p, soil = target(surface, base.position, mode, can_improve)
    if not p then return end
    local refund = pay(base, inventory, cost, rank, not soil and mode.fertilizer or nil)
    if not refund then return end
    local seed
    if mode.plant then
        seed = surface.create_entity{name='seedling', position=p, force='neutral', quality=rank}
        if not seed then refund(); return end
    end
    if soil then
        -- Listeners can remove the plant or the machine. Do not spend or roll
        -- a second time after publishing a successful terrain change.
        surface.set_tiles({{name=soil, position=p}}, true, false, true, true)
    end
    if seed and seed.valid then trees.seed_planted_arboretum(seed, tick) end
end

function M.on_sector_scanned(event)
    local radar = event.radar
    if not (radar and radar.valid) then return end
    local map = storage.bi_arboretum_radar_table
    local id = map and map[radar.unit_number]
    local rows = storage.bi_arboretum_table
    local row = id and rows and rows[id]
    if row and row.radar == radar and row.base and row.base.valid and row.base.force == radar.force
        and row.base.surface == radar.surface then M.process(row, event.tick) end
end

return M
