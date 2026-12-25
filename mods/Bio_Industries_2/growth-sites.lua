-- Deadlines live in BI's original tick buckets. This secondary index retains
-- individual records, including overlapping plants at the same coordinates.
local M = {}
M.tables = {'tree_growing', 'tree_growing_stage_1', 'tree_growing_stage_2', 'tree_growing_stage_3', 'tree_growing_stage_4'}
local function key(p) return p.x .. ',' .. p.y end
M.key = key

local function attach(index, name, data)
    local by_surface = index[name]
    local sid, position = data.surface.index, key(data.position)
    local sites = by_surface[sid]
    if not sites then sites = {}; by_surface[sid] = sites end
    local rows = sites[position]
    if not rows then rows = {}; sites[position] = rows end
    rows[#rows + 1] = data
end

function M.rebuild(bi)
    local index = {}
    for _, name in ipairs(M.tables) do
        index[name] = {}
        for tick, bucket in pairs(bi[name] or {}) do
            for _, data in pairs(bucket) do
                if data.surface and data.surface.valid and data.position then
                    data.time = tick
                    attach(index, name, data)
                end
            end
        end
    end
    bi.tree_index, bi.tree_index_version = index, 2
    return index
end

local function get(bi)
    return bi.tree_index_version == 2 and bi.tree_index or M.rebuild(bi)
end

local function at(bi, name, surface, position)
    local sites = get(bi)[name][surface]
    return sites and sites[key(position)]
end

function M.find(bi, name, entity, surface, position)
    local rows = at(bi, name, surface or entity.surface_index, position or entity.position)
    if not rows then return end
    local best
    for _, row in ipairs(rows) do
        if (row.tree or row.seed) == entity and (not best or row.time < best.time) then best = row end
    end
    return best
end

function M.drop(bi, name, data)
    if not (data.surface and data.surface.valid) then return end
    local by_surface = get(bi)[name]
    local sid, position = data.surface.index, key(data.position)
    local sites = by_surface[sid]
    local rows = sites and sites[position]
    if not rows then return end
    for i, row in ipairs(rows) do
        if row == data then
            rows[i] = rows[#rows]
            rows[#rows] = nil
            break
        end
    end
    if not rows[1] then sites[position] = nil end
    if not next(sites) then by_surface[sid] = nil end
end

function M.schedule(name, data, note_deadline)
    local bi = storage.bi
    local index = get(bi) -- rebuild before insertion, not afterwards
    local tab = bi[name]
    local bucket = tab[data.time]
    if not bucket then
        bucket = {}
        tab[data.time] = bucket
        if note_deadline then note_deadline(data.time) end
    end
    bucket[#bucket + 1] = data
    attach(index, name, data)
end

function M.remove(bi, name, entity)
    local rows = at(bi, name, entity.surface_index, entity.position)
    if not rows then return false end
    local removed = false
    for i = #rows, 1, -1 do
        local data = rows[i]
        if (data.tree or data.seed) == entity then
            local bucket = bi[name][data.time]
            if bucket then
                for j, row in ipairs(bucket) do
                    if row == data then table.remove(bucket, j); break end
                end
                if not bucket[1] then bi[name][data.time] = nil end
            end
            M.drop(bi, name, data)
            removed = true
        end
    end
    return removed
end

function M.move(bi, name, event)
    local entity = event.entity
    local row = M.find(bi, name, entity, event.old_surface_index, event.old_position)
    if not row then return end
    M.drop(bi, name, row)
    row.surface, row.position = entity.surface, entity.position
    attach(get(bi), name, row)
end

function M.clone(bi, name, source, destination)
    local row = M.find(bi, name, source)
    if not row or M.find(bi, name, destination) then return end
    local copy = {surface=destination.surface, position=destination.position,
        time=math.max(row.time, (bi.tree_tick or 0) + 1), seed_bomb=row.seed_bomb,
        tree_name=row.tree_name, final_tree=row.final_tree, passed_final_roll=row.passed_final_roll}
    if row.tree then copy.tree, copy.planted_quality = destination, destination.quality.name
    else copy.seed = destination end
    M.schedule(name, copy)
end

-- A legacy record without an object is eligible for a one-time binding, never
-- a lookup at maturity. Do not claim a new arrival observed during that pass.
function M.bind_stages(bi, changed)
    if bi.growing_entities_bound then return end
    local index = get(bi)
    for i = 2, #M.tables do
        for _, sites in pairs(index[M.tables[i]]) do
            for _, rows in pairs(sites) do
                local row = rows[1]
                if not rows[2] and not row.tree and not row.planted_quality and row.surface.valid
                    and row.tree_name and prototypes.entity[row.tree_name] then
                    local candidates = row.surface.find_entities_filtered{name=row.tree_name, position=row.position, radius=0.01, limit=2}
                    local tree = candidates[1]
                    if tree and not candidates[2] and tree ~= changed then
                        local p = tree.position
                        if p.x == row.position.x and p.y == row.position.y then
                            row.tree, row.planted_quality = tree, tree.quality.name
                        end
                    end
                end
            end
        end
    end
    bi.growing_entities_bound = true
end

return M
