-- Run after Extended Angels has assigned the fourth tier's second port and
-- after indexed atlas edits. Only the four induction furnaces use these sheets.
local induction = require("__angelssmeltinggraphics__/induction-pipes")
local source = induction.stem
local target = "__zzzparanoidal__/graphics/entity/induction-furnace/body"
local directions = {"north", "east", "south", "west"}

local function collect(node, shadows, ports)
    if node.layers then
        for _, child in ipairs(node.layers) do
            if not collect(child, shadows, ports) then return false end
        end
    elseif node.draw_as_shadow then
        shadows[#shadows+1] = node
    else
        local name = node.filename or ""
        local prefix = induction.prefix
        if name:sub(1, #prefix) ~= prefix then return false end
        local state = name:sub(#prefix+1):match("^(%a+)%-")
        if state ~= "connected" and state ~= "capped" then return false end
        ports[#ports+1] = state == "connected" and "1" or "0"
    end
    return true
end

-- Copy only the surviving shadows, together with the original view flags.
-- Extra skin metadata may itself refer to the view or its layers. In that
-- case copy both together so those references are still internal.
local function shadow_view(view, kept)
    for key, value in pairs(view) do
        if not kept[key] then
            if type(value) == "table" or type(key) == "table" then
                local pair = table.deepcopy({view, kept})
                for field, replacement in pairs(pair[2]) do pair[1][field] = replacement end
                return pair[1]
            end
            kept[key] = value
        end
    end
    return table.deepcopy(setmetatable(kept, getmetatable(view)))
end

local function bake(g, flipped)
    local suffix = flipped and "-flipped" or ""
    local layers = g and g.animation and g.animation.layers
    if not layers or #layers ~= 2 or layers[1].filename ~= source .. "base" .. suffix .. ".png" or not layers[2].draw_as_shadow then return end
    local visuals = g.working_visualisations
    if not (visuals and visuals[1] and visuals[2] and visuals[1].always_draw and visuals[2].always_draw) then return end
    local body, pipes = {}, {{}, {}}
    for _, dir in ipairs(directions) do
        local key, ports = dir .. "_animation", {}
        for i = 1, 2 do
            local part, shadows = visuals[i][key], {}
            if not part or not collect(part, shadows, ports) or #shadows == 0 then return end
            pipes[i][key] = {layers = shadows}
        end
        local index = induction.frame(flipped, table.concat(ports))
        if not index then return end
        local x = (index == 3 or index == 5) and 0 or (flipped and 2.5 or 0.5)
        local base = table.deepcopy(layers[1])
        base.filename, base.width, base.height = target .. suffix .. ".png", 334, 377
        base.x, base.shift = index * 334, util.by_pixel(x, -3.75)
        body[dir] = {layers = {base, table.deepcopy(layers[2])}}
    end
    g.animation, visuals[1], visuals[2] = body, shadow_view(visuals[1], pipes[1]), shadow_view(visuals[2], pipes[2])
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
