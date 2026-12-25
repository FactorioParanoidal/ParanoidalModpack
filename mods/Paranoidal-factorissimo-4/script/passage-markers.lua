local Markers = {revision = 5}
local min, max = math.min, math.max
local color = {r = 96 / 255, g = 208 / 255, b = 80 / 255}
local row_step = 1.4
local arrow_offset = 3.2 -- From the first walking cell: clear of the logistics indicator.
local south_label_offset = 1.05 -- Below the arrowhead, in the strip above the specialization panels.

-- One triangle strip per port. Repeated x coordinates join the two arrowheads to the narrow shaft.
local arrow = {{-0.48, 0}, {-0.22, -0.23}, {-0.22, 0.23}, {-0.22, -0.06}, {-0.22, 0.06},
    {0.22, -0.06}, {0.22, 0.06}, {0.22, -0.23}, {0.22, 0.23}, {0.48, 0}}

function Markers.draw_arrow(factory, endpoint)
    return rendering.draw_polygon {
        vertices = arrow,
        target = {x = endpoint.x + 0.5 + arrow_offset * endpoint.dx, y = endpoint.y + 0.5 + arrow_offset * endpoint.dy},
        orientation = endpoint.dy ~= 0 and 0.25 or 0,
        surface = factory.inside_surface,
        color = color,
        only_in_alt_mode = true,
    }
end

function Markers.destroy(object)
    if object and object.valid then object.destroy() end
end

function Markers.clear_labels(index)
    for _, label in pairs(index.labels or {}) do Markers.destroy(label) end
    index.labels = nil
end

local function wall_number(e)
    if e.dx ~= 0 then return e.dx > 0 and 2 or 4 end
    return e.dy < 0 and 1 or 3
end

local function text_and_width(other)
    if other.name then
        local _, length = other.name:gsub("[^\128-\191]", "")
        -- World-scaled 14px text; conservatively budget wide glyphs and padding, without a client font query.
        return other.name, length * 0.65 + 1.2
    end
    local id = tostring(other.id)
    return {"factorissimo-dispatch.number", id}, (10 + #id) * 0.65 + 1.2
end

local function draw_caption(factory, text, x, y, align)
    return rendering.draw_text {
        text = text,
        surface = factory.inside_surface,
        target = {x = x, y = y},
        alignment = align,
        vertical_alignment = "middle",
        font = "default-bold",
        scale = 1.15,
        color = color,
        only_in_alt_mode = true,
        use_rich_text = true,
    }
end

local function draw_wall_label(factory, group, wall, rows)
    local text, width = text_and_width(storage.factories[group.id])
    local edge = factory.layout.inside_size / 2 + 4
    if wall == 2 or wall == 4 then
        local east = wall == 2
        return draw_caption(factory, text, factory.inside_x + (east and edge or -edge), group.center, east and "left" or "right")
    end
    -- Keep the northern labels staggered outwards when two names overlap.
    local left, right, row = group.center - width / 2, group.center + width / 2, 1
    while rows[row] and left < rows[row] do row = row + 1 end
    rows[row] = right
    return draw_caption(factory, text, group.center, factory.inside_y - edge - (row - 1) * row_step, "center")
end

local function south_left_boundary(factory, gate)
    local monitor = factory._inside_power_pole
    if monitor and monitor.valid and monitor.surface == factory.inside_surface then
        return min(gate - 2.6, monitor.selection_box.left_top.x)
    end
    local monitor_x = factory.inside_x + (factory.layout.inside_energy_x or gate - factory.inside_x - 4)
    return min(gate - 2.6, monitor_x - 1.15)
end

local function draw_south_labels(factory, groups, side, labels)
    if #groups == 0 then return end
    -- Lay out from the gate towards the edge. Never push a long name down behind the panels.
    local gate = factory.inside_door_x
    local left = side == -1
    local bound = left and south_left_boundary(factory, gate) or gate + 2.6
    table.sort(groups, function(a, b)
        return a.center * side < b.center * side or a.center == b.center and a.id < b.id
    end)
    for i, group in ipairs(groups) do
        local text, width = text_and_width(storage.factories[group.id])
        local half = width * 0.4
        local x, alignment
        if left then
            -- Let the renderer pin the end of the first name, including inline icons.
            x, alignment = i == 1 and bound or min(group.center + half, bound), "right"
            bound = x - width - 0.3
        else
            x, alignment = max(group.center, bound + half), "center"
            bound = x + half + 0.3
        end
        labels[side .. ":" .. group.id] = draw_caption(factory, text, x, group.arrow_y + south_label_offset, alignment)
    end
end

function Markers.update_labels(factory, index)
    Markers.clear_labels(index)
    if not (factory and factory.inside_surface and factory.inside_surface.valid) then return end

    local by_destination, walls, south = {}, {{}, {}, {}, {}}, {[-1] = {}, [1] = {}}
    for _, endpoint in pairs(index.ports) do
        local id = endpoint.other
        local wall = wall_number(endpoint)
        local axis = (endpoint.dx == 0 and endpoint.x or endpoint.y) + 0.5
        local group = by_destination[id]
        if not group or wall < group.wall then
            group = {wall = wall, parts = {}}
            by_destination[id] = group
        end
        if wall == group.wall then
            local side = wall == 3 and (axis < factory.inside_door_x and -1 or 1) or 0
            local part = group.parts[side]
            local arrow_y = endpoint.y + 0.5 + arrow_offset
            if part then
                part.first, part.last = min(part.first, axis), max(part.last, axis)
                part.arrow_y = max(part.arrow_y, arrow_y)
            else
                group.parts[side] = {id = id, first = axis, last = axis, arrow_y = arrow_y}
            end
        end
    end
    for id, group in pairs(by_destination) do
        if storage.factories[id] then
            for side, part in pairs(group.parts) do
                local dest = side == 0 and walls[group.wall] or south[side]
                part.center = (part.first + part.last) / 2
                dest[#dest + 1] = part
            end
        end
    end

    local labels = {}
    index.labels = labels
    for wall, groups in ipairs(walls) do
        table.sort(groups, function(a, b) return a.center < b.center or a.center == b.center and a.id < b.id end)
        local rows = {}
        for _, group in ipairs(groups) do
            labels[group.id] = draw_wall_label(factory, group, wall, rows)
        end
    end
    draw_south_labels(factory, south[-1], -1, labels)
    draw_south_labels(factory, south[1], 1, labels)
end

return Markers
