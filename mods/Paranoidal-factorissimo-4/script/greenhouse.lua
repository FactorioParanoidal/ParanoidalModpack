function factorissimo.build_greenhouse_upgrade(factory)
    local force = factory.force
    local inside, outside = factory.inside_surface, factory.outside_surface
    if not (force and force.valid and inside and inside.valid and outside and outside.valid) then return end

    local has_tech = force.technologies["factory-upgrade-greenhouse"] and force.technologies["factory-upgrade-greenhouse"].researched
    if not has_tech then
        if inside.get_property("solar-power") ~= 0 then inside.set_property("solar-power", 0) end
        return
    end

    local name = outside.planet and outside.planet.name or outside.name
    local parent_planet = game.planets[(name:gsub("%-factory%-floor$", ""))]
    if not parent_planet then return end -- a custom or platform surface need not have a parent planet
    local parent = parent_planet.surface
    local solar
    if parent and parent.valid then
        solar = parent.get_property("solar-power")
    else
        local properties = parent_planet.prototype.surface_properties
        solar = (properties and properties["solar-power"]) or prototypes.surface_property["solar-power"].default_value
    end
    local target = solar / 2
    if inside.get_property("solar-power") ~= target then inside.set_property("solar-power", target) end
end
