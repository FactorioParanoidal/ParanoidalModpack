local sites = require('sites')
local path = require('construction-path')
local M = {}

local function valid(object) return object and object.valid end
local function endpoint(entity, x) return {entity = entity, offset = {x, 1}} end

function M.visibility(row, automated)
    local force = row.silo.force
    local id = automated and 0 or force.index
    if row.visible_to == id then return end
    -- The setter accepts a list; an empty list removes force filtering.
    local forces = automated and {} or {force}
    if valid(row.bar_back) then row.bar_back.forces = forces end
    if valid(row.progress_bar) then row.progress_bar.forces = forces end
    row.visible_to = id
end

local function draw(entity, automated, width, left, right, color)
    local forces
    if not automated then forces = {entity.force} end
    return rendering.draw_line{
        color = color, width = width, from = endpoint(entity, left), to = endpoint(entity, right),
        surface = entity.surface, forces = forces, only_in_alt_mode = storage.st_only_in_alt_mode,
    }
end

function M.progress(row, automated, finished)
    local entity = row.silo
    M.visibility(row, automated)
    if not valid(row.bar_back) then row.bar_back = draw(entity, automated, 10, -33/32, 33/32, {r = 1, g = 1, b = 1}) end
    -- A single long assembly otherwise displays zero until it disappears.
    if row.work_value == 1 and finished == 0 then finished = entity.crafting_progress end
    local x = 2 * math.max(0, math.min(1, finished / row.work_value)) - 1
    if not valid(row.progress_bar) then
        row.progress_bar = draw(entity, automated, 8, -1, x, {r = 0, g = 1, b = 0})
    elseif row.bar_fraction ~= x then
        row.progress_bar.to = endpoint(entity, x)
    end
    row.bar_fraction = x
end

function M.effects(entity, stage, automated)
    if not automated then
        if not entity.is_crafting() then return end
        local progress = entity.crafting_progress
        if progress <= 0 or progress >= 1 or entity.energy <= 0 then return end
    end
    local surface, position = entity.surface, entity.position
    if sites.excavation(stage) then
        if math.random(5) == 1 then
            create_remnants_particles(surface, 8 + math.random(20), get_random_pos_near(position, 3), 2)
        elseif math.random(3) == 1 then
            create_stone_particles(surface, 8 + math.random(30), get_random_pos_near(position, 3), 2)
        end
    end
    for _ = 1, 2 do
        local p = get_random_pos_near(position, 2)
        surface.create_trivial_smoke{name = 'fire-smoke-on-adding-fuel', position = p}
        surface.create_trivial_smoke{name = 'turbine-smoke', position = p}
    end
end

function M.settings(event)
    if event and event.setting ~= 'rsc-only-in-alt-mode' and event.setting ~= 'rsc-fill-concrete' then return end
    storage.st_fill_concrete = settings.global['rsc-fill-concrete'].value
    local alt = settings.global['rsc-only-in-alt-mode'].value
    if event and storage.st_only_in_alt_mode == alt then return end
    storage.st_only_in_alt_mode = alt
    for _, row in ipairs(storage.rsc_silo_under_construction) do
        if not event then row.visible_to = nil end
        if valid(row.bar_back) then row.bar_back.only_in_alt_mode = alt end
        if valid(row.progress_bar) then row.progress_bar.only_in_alt_mode = alt end
    end
end

return M
