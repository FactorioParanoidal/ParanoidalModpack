local Area = require '__mferrari_lib__/stdlib/area/area'
Surface = {}
local Surface = Surface

local function resolve(value)
    local kind = type(value)
    if kind == 'string' or kind == 'number' then return game.get_surface(value) end
    if (kind == 'userdata' or (kind == 'table' and value.__self)) and value.valid and value.object_name == 'LuaSurface' then
        return value
    end
end

--- Accept a single SurfaceID or a collection of surface references. Unknown
-- names and invalidated surfaces are ignored, never treated as 'all surfaces'.
function Surface.lookup(value)
    if type(value) ~= 'table' or value.__self then
        local surface = resolve(value)
        return surface and {surface} or {}
    end
    local list = {}
    for _, item in pairs(value) do
        local surface = resolve(item)
        if surface then list[#list + 1] = surface end
    end
    return list
end

function Surface.find_all_entities(criteria)
    fail_if_missing(criteria, 'missing search_criteria argument')
    if not (criteria.name or criteria.type or criteria.force or criteria.area) then
        error('Не задано поле критерия поиска: name, type, force или area сущности', 2)
    end
    local surfaces = criteria.surface == nil and game.surfaces or Surface.lookup(criteria.surface)
    local filter = {area = criteria.area, name = criteria.name, type = criteria.type, force = criteria.force}
    local result
    for _, surface in pairs(surfaces) do
        local matches = surface.find_entities_filtered(filter)
        if not result then result = matches
        else
            for i = 1, #matches do result[#result + 1] = matches[i] end
        end
    end
    return result or {}
end

--- Generated bounds in map coordinates, including the last chunk's extent.
function Surface.get_surface_bounds(surface)
    fail_if_missing(surface, 'missing surface value')
    local left, top, right, bottom
    for chunk in surface.get_chunks() do
        local x, y = chunk.x, chunk.y
        if not left or x < left then left = x end
        if not right or x > right then right = x end
        if not top or y < top then top = y end
        if not bottom or y > bottom then bottom = y end
    end
    if not left then return Area.construct(0, 0, 0, 0) end
    return Area.construct(left * 32, top * 32, (right + 1) * 32, (bottom + 1) * 32)
end

return Surface
