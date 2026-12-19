-- Run after Extended Angels has assigned the fourth tier's second port and
-- after indexed atlas edits. Only the four induction furnaces use these sheets.
local source = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-"
local target = "__zzzparanoidal__/graphics/entity/induction-furnace/body"
local directions = {"north", "east", "south", "west"}
local frames = {
    normal = { ["1000"]=0, ["0010"]=1, ["0001"]=2, ["0100"]=3, ["1001"]=4, ["0110"]=5 },
    flipped = { ["1000"]=0, ["0100"]=1, ["0010"]=2, ["0001"]=3, ["1010"]=4, ["0101"]=5 },
}

local function collect(node, shadows, ports)
    if node.layers then
        for _, child in ipairs(node.layers) do
            if not collect(child, shadows, ports) then return false end
        end
    elseif node.draw_as_shadow then
        shadows[#shadows+1] = node
    else
        local name = node.filename or ""
        local prefix = source .. "pipe-"
        if name:sub(1, #prefix) ~= prefix then return false end
        local state = name:sub(#prefix+1):match("^(%a+)%-")
        if state ~= "connected" and state ~= "capped" then return false end
        ports[#ports+1] = state == "connected" and "1" or "0"
    end
    return true
end

local function bake(g, flipped)
    local suffix = flipped and "-flipped" or ""
    local layers = g and g.animation and g.animation.layers
    if not layers or #layers ~= 2 or layers[1].filename ~= source .. "base" .. suffix .. ".png" or not layers[2].draw_as_shadow then return end
    local visuals = g.working_visualisations
    if not (visuals and visuals[1] and visuals[2] and visuals[1].always_draw and visuals[2].always_draw) then return end
    local body, pipes = {}, {table.deepcopy(visuals[1]), table.deepcopy(visuals[2])}
    for _, dir in ipairs(directions) do
        local key, ports = dir .. "_animation", {}
        for _, part in ipairs(pipes) do
            local shadows = {}
            if not part[key] or not collect(part[key], shadows, ports) or #shadows == 0 then return end
            part[key] = {layers = shadows}
        end
        local index = frames[flipped and "flipped" or "normal"][table.concat(ports)]
        if not index then return end
        local x = (index == 3 or index == 5) and 0 or (flipped and 2.5 or 0.5)
        local base = table.deepcopy(layers[1])
        base.filename, base.width, base.height = target .. suffix .. ".png", 334, 377
        base.x, base.shift = index * 334, util.by_pixel(x, -3.75)
        body[dir] = {layers = {base, table.deepcopy(layers[2])}}
    end
    g.animation, visuals[1], visuals[2] = body, pipes[1], pipes[2]
end

return function(machines)
    for tier = 1, 4 do
        local name = "angels-induction-furnace" .. (tier == 1 and "" or "-" .. tier)
        local e = machines[name]
        if e then
            bake(e.graphics_set, false)
            bake(e.graphics_set_flipped, true)
        end
    end
end
