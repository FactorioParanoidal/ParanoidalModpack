-- Picklocks Inserter, Copyright (c) 2019-2026 Picklock. GPL-3.0-or-later.
local clear = require('scripts.return-items')
local M = {}

local function drop_mark(rec)
    -- Old saves have physical PI_mark entities; new marks are anchored sprites.
    if rec.mark and rec.mark.valid then rec.mark.destroy() end
    if rec.visual and rec.visual.valid then rec.visual.destroy() end
    rec.mark, rec.visual = nil, nil
end

local function mark(rec, options)
    drop_mark(rec)
    local arm = rec.inserter
    if not (options.PI_target_selection and options.PI_set_mark and arm and arm.valid) then return end
    local box, p = arm.selection_box, arm.position
    local dx = (box.left_top.x + box.right_bottom.x) / 2 - p.x
    local dy = box.right_bottom.y - p.y - 0.3
    rec.visual = rendering.draw_sprite{
        sprite = 'entity/PI_mark', target = {entity = arm, offset = {dx, dy}},
        surface = arm.surface, forces = {arm.force}, render_layer = 'explosion',
        x_scale = 0.3, y_scale = 0.3,
    }
end

local function attach(rec, arm, unit, options)
    rec.inserter, rec.unit, rec.force_index = arm, unit, arm.force_index
    rec.tick = rec.tick or 1
    script.register_on_object_destroyed(arm)
    rec.reg = true
    mark(rec, options)
end

-- PI_db_set was a boolean set. Promote it to a unit -> dense index map on
-- configuration change or the first writable event, never during on_load.
function M.rebuild(options)
    local db, index = storage.PI_db_inserters or {}, {}
    local n = 0
    for i = 1, #db do
        local rec = db[i]
        local arm = rec.inserter
        local unit = arm and arm.valid and arm.type == 'inserter' and arm.unit_number
        if unit and not index[unit] then
            n = n + 1
            db[n] = rec
            attach(rec, arm, unit, options)
            index[rec.unit] = n
        else
            drop_mark(rec)
        end
    end
    for i = #db, n + 1, -1 do db[i] = nil end
    storage.PI_db_inserters, storage.PI_db_set = db, index
    storage.PI_db_internal = {index = 0, indexed = true}
end

local function registry(options)
    local state = storage.PI_db_internal
    if not (state and state.indexed) then M.rebuild(options) end
    return storage.PI_db_inserters, storage.PI_db_set, storage.PI_db_internal
end

local function remove(db, index, i)
    local rec, n = db[i], #db
    drop_mark(rec)
    index[rec.unit] = nil
    if i < n then
        db[i] = db[n]
        index[db[i].unit] = i
    end
    db[n] = nil
end

function M.select(entities, force, options, removing)
    local db, index = registry(options)
    for i = 1, #entities do
        local arm = entities[i]
        if arm.valid and arm.type == 'inserter' and arm.force == force then
            local unit = arm.unit_number
            local at = index[unit]
            if removing then
                if at then remove(db, index, at) end
            elseif unit and not at and arm.active then
                local rec = {}
                attach(rec, arm, unit, options)
                local next_index = #db + 1
                db[next_index], index[unit] = rec, next_index
            end
        end
    end
end

function M.destroyed(unit, options)
    local db, index = registry(options)
    local at = index[unit]
    if at then remove(db, index, at) end
end

function M.moved(unit, arm, options)
    local db, index = registry(options)
    local at = index[unit]
    if not at then return end
    local rec = db[at]
    if not (arm and arm.valid and arm.type == 'inserter' and arm.force_index == rec.force_index) then
        remove(db, index, at)
        return
    end
    local current = arm.unit_number
    if current == unit then
        mark(rec, options)
    elseif index[current] then
        remove(db, index, at)
    else
        index[unit] = nil
        attach(rec, arm, current, options)
        index[current] = at
    end
end

function M.tick(tick, options)
    local db, index, state = registry(options)
    local i = state.index < #db and state.index + 1 or 1
    for _ = 1, options.PI_clear_max do
        if i > #db then break end
        local rec = db[i]
        local arm = rec.inserter
        if not arm.valid or arm.force_index ~= rec.force_index then
            remove(db, index, i)
        elseif tick <= rec.tick + 120 then
            i = i + 1
        else
            clear(arm, options)
            if options.PI_keep_selected then
                rec.tick = tick
                i = i + 1
            else
                remove(db, index, i)
            end
        end
    end
    state.index = i - 1 -- the tail moved into the vacated slot; visit it next
end

function M.refresh_marks(options)
    local db = registry(options)
    for i = 1, #db do mark(db[i], options) end
end

function M.remove_orphans(player, options)
    registry(options)
    -- No live selection uses a physical helper after the index conversion.
    for _, surface in pairs(game.surfaces) do
        local orphans = surface.find_entities_filtered{name = 'PI_mark', force = player.force}
        for i = 1, #orphans do orphans[i].destroy() end
    end
end

return M
