local hover = settings.startup["show-max-underground-distance-on-hover"].value
local icon = settings.startup["show-max-underground-distance-icon"].value

local filename = string.format("__show-max-underground-distance__/graphics/%s.png", icon)
local function specification(x, y)
    return {
        sprite = {filename = filename, priority = "high", size = 32},
        distance = 1,
        draw_on_selection = hover,
        offset = {x, y}
    }
end

for _, proto in pairs(data.raw["underground-belt"]) do
    if proto.max_distance and proto.max_distance > 0 then
        proto.radius_visualisation_specification = specification(0, -proto.max_distance)
    end
end

-- The sprite offset rotates with the entity. Use the actual underground
-- port in north orientation, not a particular pipe_connections index.
local step = {
    [defines.direction.north] = {0, -1}, [defines.direction.south] = {0, 1},
    [defines.direction.west] = {-1, 0}, [defines.direction.east] = {1, 0},
}
local function pipe_marker(box)
    local marker
    for _, port in ipairs(box and box.pipe_connections or {}) do
        local distance = port.max_underground_distance
        if port.connection_type == "underground" and distance and distance > 0 then
            -- A single native marker cannot describe a branch or a different
            -- anchor per rotation. Keep the prototype's own hint in that case.
            local dir = step[port.direction]
            if marker or not dir or port.positions then return end
            local p = port.position or {0, 0}
            marker = specification((p.x or p[1]) + dir[1] * distance, (p.y or p[2]) + dir[2] * distance)
        end
    end
    return marker
end

for _, proto in pairs(data.raw["pipe-to-ground"]) do
    local marker = pipe_marker(proto.fluid_box)
    if marker then proto.radius_visualisation_specification = marker end
end