local Shapes = require('scripts.shapes')
local Replace = require('scripts.replacement')

-- Keep real chests and ghosts apart. A selection made in remote view belongs to the
-- event surface, not necessarily the player's physical surface or every allied force.
local function collect(player, event)
    local groups, by_key = {}, {}
    for _, entity in ipairs(event.entities) do
        if entity.valid and entity.surface == event.surface and entity.force == player.force then
            local ghost = entity.name == 'entity-ghost'
            local name = ghost and entity.ghost_name or entity.name
            local family = Shapes.family(name)
            if family then
                local key = (ghost and 'g:' or 'r:') .. name
                local group = by_key[key]
                if not group then
                    group = {ghost = ghost, choose = Shapes.choose(family), max_area = family.ordered[1].area,
                        columns = {}, xs = {}}
                    by_key[key] = group
                    groups[#groups + 1] = group
                end
                local p = entity.position
                local x, y = math.floor(p.x), math.floor(p.y)
                local column = group.columns[x]
                if not column then
                    column = {ys = {}, cells = {}}
                    group.columns[x] = column
                    group.xs[#group.xs + 1] = x
                end
                if column.cells[y] == nil then
                    column.ys[#column.ys + 1] = y
                    column.cells[y] = entity
                else
                    -- An ambiguous stacked tile must not silently choose one of its owners.
                    column.cells[y] = false
                end
            end
        end
    end
    for _, group in ipairs(groups) do
        table.sort(group.xs)
        for _, x in ipairs(group.xs) do
            local column = group.columns[x]
            table.sort(column.ys)
            column.remaining = #column.ys -- upper bound: ambiguous cells stay excluded
        end
    end
    return groups
end

-- Maximal rectangles ending in column x. Distinct signed coordinates cost one visit
-- each, even if they are separated by a million unselected rows or columns.
local function best_rectangle(group)
    local best, best_area, best_exact = nil, 1, false
    local last_x, widths, starts = {}, {}, {}
    local stack, top = {}, 0
    local function close(x, stop, width)
        local start = stop
        while top > 0 and stack[top] > width do
            local w = stack[top]
            start = starts[top]
            top = top - 1
            local h = stop - start
            if w * h >= best_area then
                local shape, exact = group.choose(w, h)
                if shape and (shape.area > best_area or (shape.area == best_area and exact and not best_exact)) then
                    best_area, best_exact = shape.area, exact
                    best = {x = x - shape.w + 1, y = start, shape = shape}
                end
            end
        end
        if width > 0 and (top == 0 or stack[top] < width) then
            top = top + 1
            stack[top], starts[top] = width, start
        end
    end
    for _, x in ipairs(group.xs) do
        local column = group.columns[x]
        if column.remaining > 0 then
            local last_y
            for _, y in ipairs(column.ys) do
                if column.cells[y] then
                    if last_y and y ~= last_y + 1 then close(x, last_y + 1, 0) end
                    local w = last_x[y] == x - 1 and widths[y] + 1 or 1
                    last_x[y], widths[y], last_y = x, w, y
                    close(x, y, w)
                end
            end
            if last_y then close(x, last_y + 1, 0) end -- drains the stack before the next column
            -- A later exact fit can beat a fallback of the same area, but never an exact maximum.
            if best_exact and best_area == group.max_area then return best end
        end
    end
    return best
end

local function merge(event)
    if event.item ~= MergingChests.merge_selection_tool_name then return end
    local player = game.get_player(event.player_index)
    if not MergingChests.can_use_tool(player) then return end
    local force = player.force
    for _, group in ipairs(collect(player, event)) do
        while MergingChests.can_use_tool(player) and event.surface.valid and force.valid and player.force == force do
            local rect = best_rectangle(group)
            if not rect then break end
            local shape, sources = rect.shape, {}
            for x = rect.x, rect.x + shape.w - 1 do
                local column = group.columns[x]
                column.remaining = column.remaining - shape.h
                local cells = column.cells
                for y = rect.y, rect.y + shape.h - 1 do
                    sources[#sources + 1], cells[y] = cells[y], nil
                end
            end
            local center = {x = rect.x + shape.w / 2, y = rect.y + shape.h / 2}
            if Replace.run(player, event.surface, sources, shape, center, group.ghost, false) == false then return end
        end
    end
end

script.on_event(defines.events.on_player_selected_area, merge)
