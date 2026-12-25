-- Баланс подвижного состава до создания MU-копий. Эффективность топлива
-- задаёт locomotive-fuel-efficiency, итоговую скорость вагонов — G22 в
-- wagon-max-speed-2-1. Промежуточные лимиты оставлены для старых доноров.
local raw = data.raw
local function patch(kind, name, values)
    local prototype = raw[kind] and raw[kind][name]
    if not prototype then return end
    for field, value in pairs(values) do prototype[field] = value end
end

local smoke = raw["trivial-smoke"] and raw["trivial-smoke"]["train-smoke"]
if smoke then
    local color = smoke.color
    local alpha = type(color) == "table" and (color.a or color[4]) or nil
    smoke.color = {r = 0, g = 0, b = 0, a = alpha or 1}
end

patch("locomotive", "locomotive", {
    max_health = 1200, weight = 2000, max_speed = 1.2, max_power = "800kW",
    reversing_power_modifier = 0.5, braking_force = 14, friction_force = 0.27,
    air_resistance = 0.008, energy_per_hit_point = 5,
})
patch("locomotive", "bob-locomotive-2", {air_resistance = 0.0065})

local standard = {weight = 1000, max_speed = 1.5, braking_force = 3, friction_force = 0.3, air_resistance = 0.007}
for _, kind in ipairs({"cargo-wagon", "fluid-wagon"}) do
    patch(kind, kind, standard)
    patch(kind, "bob-" .. kind .. "-3", {max_speed = 10})
end
patch("artillery-wagon", "artillery-wagon", {
    weight = 4000, max_speed = 1.5, braking_force = 3, friction_force = 0.5, air_resistance = 0.0065,
})
patch("artillery-wagon", "bob-artillery-wagon-3", {max_speed = 5})

-- Oberhaul 1.1: вместимость только обычной линейки грузовых вагонов.
for name, slots in pairs({["cargo-wagon"] = 20, ["bob-cargo-wagon-2"] = 40, ["bob-cargo-wagon-3"] = 60}) do
    patch("cargo-wagon", name, {inventory_size = slots})
end

if mods["BatteryElectricTrain"] then
    patch("locomotive", "bet-locomotive", {
        max_health = 2000, max_speed = 2, max_power = "1000kW", reversing_power_modifier = 1,
        braking_force = 20, friction_force = 0.25, air_resistance = 0.004,
        resistances = {
            {type = "fire", decrease = 50, percent = 70},
            {type = "physical", decrease = 30, percent = 50},
            {type = "impact", decrease = 100, percent = 80},
            {type = "explosion", decrease = 30, percent = 50},
            {type = "acid", decrease = 70, percent = 80},
        },
    })
end
