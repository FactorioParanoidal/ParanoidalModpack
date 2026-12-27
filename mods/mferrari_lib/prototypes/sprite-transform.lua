-- Layers, shifts and projectile offsets may be shared. Visit each node once,
-- and track scaled vectors separately from the traversal of their parents.
local transform = {}

local function visit(node, seen, tint, scale)
    if seen[node] then return end
    seen[node] = true
    local sprite = (node.size or node.width and node.height) and (node.filename or node.stripes or node.filenames)
    if sprite and tint then tint(node) end
    if scale then scale(node, sprite) end
    for _, part in pairs(node) do
        if type(part) == "table" then visit(part, seen, tint, scale) end
    end
end

local function tinter(color, check_runtime, only_layer_tint)
    return function(node)
        if (not check_runtime or node.apply_runtime_tint) and (not only_layer_tint or node.tint) then
            node.tint = color
            if node.apply_runtime_tint then node.apply_runtime_tint = false end
        end
    end
end

local function scale_vector(vector, factor)
    if vector.x ~= nil then vector.x, vector.y = vector.x * factor, vector.y * factor
    else vector[1], vector[2] = vector[1] * factor, vector[2] * factor end
end

local function scaler(factor, skip_shift)
    if factor == 1 then return nil end
    local scaled = {}
    local function vector(v)
        if not v or scaled[v] then return end
        scaled[v] = true
        scale_vector(v, factor)
    end
    return function(node, sprite)
        if sprite then
            node.scale = (node.scale or 1) * factor
            if not skip_shift then vector(node.shift) end
        end
        vector(node.source_offset)
        vector(node.projectile_center)
        if node.projectile_creation_distance then node.projectile_creation_distance = node.projectile_creation_distance * factor end
    end
end

function transform.tint(array, color, check_runtime, only_layer_tint)
    visit(array, {}, tinter(color, check_runtime, only_layer_tint))
end

function transform.scale(array, factor, skip_shift)
    local scale = scaler(factor, skip_shift)
    if scale then visit(array, {}, nil, scale) end
end

function transform.tint_and_scale(array, color, factor, skip_shift, check_runtime)
    visit(array, {}, tinter(color, check_runtime), scaler(factor, skip_shift))
end

function transform.scale_box(box, scale)
    if not box then return end
    -- Historical API takes twice the desired factor.
    scale_vector(box.left_top or box[1], scale / 2)
    scale_vector(box.right_bottom or box[2], scale / 2)
    return box
end

return transform
