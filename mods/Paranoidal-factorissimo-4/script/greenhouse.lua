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
        local rain = remote.interfaces["paranoidal-rain"]
        if rain and rain.get_base_solar_power then
            solar = remote.call("paranoidal-rain", "get_base_solar_power", parent.index)
        end
        if solar == nil then solar = parent.get_property("solar-power") end
    else
        local properties = parent_planet.prototype.surface_properties
        solar = (properties and properties["solar-power"]) or prototypes.surface_property["solar-power"].default_value
    end
    local target = solar / 2
    if inside.get_property("solar-power") ~= target then inside.set_property("solar-power", target) end
end

local function uses_greenhouse(layout)
    if not layout then return false end
    if not layout.upgrades then return true end -- DEFAULT_FACTORY_UPGRADES includes it
    for _, upgrade in pairs(layout.upgrades) do
        if upgrade[1] == "factorissimo" and upgrade[2] == "build_greenhouse_upgrade" then return true end
    end
    return false
end

-- A save with unchanged mod versions may not run configuration_changed. Reconcile only
-- the solar property, using the same upgrade eligibility and factory order as initialization.
factorissimo.on_nth_tick(60, function()
    if storage.greenhouse_base_solar_ready then return end
    for _, factory in pairs(storage.factories) do
        if uses_greenhouse(factory.layout) then factorissimo.build_greenhouse_upgrade(factory) end
    end
    storage.greenhouse_base_solar_ready = true
end)
