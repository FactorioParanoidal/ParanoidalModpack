-- Factorissimo related functionality
local Factorissimo = {}

Factorissimo.name = "factorissimo"
function Factorissimo.enabled()
    return not not remote.interfaces[Factorissimo.name]
end

-- Whether the Surface is a Factory
function Factorissimo.IsFactory(thingWithName)
    local interface = remote.interfaces[Factorissimo.name]
    if not (thingWithName and interface and interface.is_factorissimo_surface) then return false end
    return remote.call(Factorissimo.name, "is_factorissimo_surface", thingWithName)
end

-- Whether the Surface is a Factory inside of a Sandbox
---@param surface LuaSurface
---@param position MapPosition
function Factorissimo.IsFactoryInsideSandbox(surface, position)
    if not Factorissimo.enabled() then
        return false
    end

    local outsideSurface = Factorissimo.GetOutsideSurfaceForFactory(surface, position)
    if not outsideSurface then
        return false
    end

    return Sandbox.IsSandbox(outsideSurface)
end

-- Find a Factory given a Surface and Position (if possible)
---@param surface LuaSurface
---@param position MapPosition
function Factorissimo.GetFactory(surface, position)
    -- The light call returns only where the factory stands; the full factory table is large to copy.
    local interface = remote.interfaces[Factorissimo.name]
    if interface and interface.get_surrounding_factory_exit then
        return remote.call(Factorissimo.name, "get_surrounding_factory_exit", surface, position)
    end
    if interface and interface.find_surrounding_factory then
        return remote.call(Factorissimo.name, "find_surrounding_factory", surface, position)
    end
end

-- Find a Factory's Outside Surface recursively
---@param surface LuaSurface
---@param position MapPosition
function Factorissimo.GetOutsideSurfaceForFactory(surface, position, recursion_depth)
    if not (surface and surface.valid and position and Factorissimo.IsFactory(surface)) then return end
    -- Interior surfaces can be shared. A surface alone is not a cycle key;
    -- revisiting the same outside door on the same surface is.
    local visited = {}
    for _ = recursion_depth or 0, 100 do
        local factory = Factorissimo.GetFactory(surface, position)
        local outside = factory and factory.outside_surface
        if not (outside and outside.valid) then return end
        if not Factorissimo.IsFactory(outside) then return outside end
        local x, y = factory.outside_door_x, factory.outside_door_y
        if not (x and y) then return end
        local rows = visited[outside.index] or {}
        local row = rows[y] or {}
        if row[x] then return end
        visited[outside.index], rows[y], row[x] = rows, row, true
        surface, position = outside, {x = x, y = y}
    end
end

return Factorissimo
