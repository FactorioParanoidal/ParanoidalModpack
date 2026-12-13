local hover = settings.startup["show-max-underground-distance-on-hover"].value
local icon = settings.startup["show-max-underground-distance-icon"].value

local filename = string.format("__show-max-underground-distance__/graphics/%s.png", icon)
local function specification(offset)
    return {
        sprite = {filename = filename, priority = "high", size = 32},
        distance = 1,
        draw_on_selection = hover,
        offset = {0, offset}
    }
end

for i, proto in pairs(data.raw["underground-belt"]) do
    proto.radius_visualisation_specification = specification(-proto.max_distance)
end

for i, proto in pairs(data.raw["pipe-to-ground"]) do
	--0.0.4 fix for pipelayer with undefined fluidbox ends, 0.0.5 fix for undefined max_underground_distance
    local connections = proto.fluid_box.pipe_connections
    local distance = #connections > 1 and connections[2].max_underground_distance
    if distance then
        proto.radius_visualisation_specification = specification(distance)
    end
end