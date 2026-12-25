-- The positions are in sprite pixels relative to the entity centre, not to the sprite crop.
-- A solid, fixed mounting point stays put when the fluid connections rotate or mirror.
local function mount(variation, x, y, shadow_x, shadow_y)
    return circuit_connector_definitions.create_single(universal_connector_template, {
        variation = variation,
        main_offset = util.by_pixel(x, y),
        shadow_offset = util.by_pixel(x + (shadow_x or 0), y + (shadow_y or 0)),
        show_shadow = shadow_x ~= nil,
    })
end

local function fixed_mount(prototype, connector, reach)
    prototype.circuit_connector = {connector, connector, connector, connector}
    prototype.circuit_wire_max_distance = reach or default_circuit_wire_max_distance
end

local machines = data.raw["assembling-machine"]
-- Left of the farm door, on the timber façade; not on the glazing or the pipe faces.
fixed_mount(machines["bi-bio-farm"], mount(22, -99, 83))
-- Greenhouse door frame, reactor service panel below the tank, and cokery's left metal column.
fixed_mount(machines["bi-bio-greenhouse"], mount(18, 31, 33))
fixed_mount(machines["bi-bio-reactor"], mount(18, 21, 25))
fixed_mount(machines["bi-cokery"], mount(22, -35, 22))
-- Front-right edging, at clear spots on each of the three different garden sprites.
fixed_mount(machines["bi-bio-garden"], mount(18, 32, 39, 3, 3))
fixed_mount(machines["bi-bio-garden-large"], mount(18, 122, 130, 4, 3))
-- A 27-tile garden must reach a post outside its footprint.
fixed_mount(machines["bi-bio-garden-huge"], mount(18, 230, 409, 4, 3), 16)

local boilers = data.raw.boiler
local bio_boiler = boilers["bi-bio-boiler"]
if bio_boiler then
    -- The recoloured boiler has the vanilla housing and four matching orientations.
    bio_boiler.circuit_connector = table.deepcopy(circuit_connector_definitions["boiler"])
    bio_boiler.circuit_wire_max_distance = default_circuit_wire_max_distance
end
local solar_boiler = boilers["bi-solar-boiler"]
if solar_boiler then
    -- On the solid foot of the central boiler, clear of the pipe elbows and the solar cells.
    fixed_mount(solar_boiler, mount(22, -23, 21))
end

local turret = data.raw["ammo-turret"]["bi-dart-turret"]
if turret then
    -- On the fixed wooden base, away from the turntable and from the rank badge at lower left.
    turret.circuit_connector = {mount(18, 7, 8, 4, 3)}
    turret.circuit_wire_max_distance = default_circuit_wire_max_distance
end

local fence = data.raw.wall["bi-wooden-fence"]
-- Walls use one connector. The engine's wall behaviour drives adjacent gates.
fence.circuit_connector = mount(6, -1, -19)
fence.circuit_wire_max_distance = default_circuit_wire_max_distance
fence.default_output_signal = {type = "virtual", name = "signal-G"}
fence.connected_gate_visualization = table.deepcopy(data.raw.wall["stone-wall"].connected_gate_visualization)
