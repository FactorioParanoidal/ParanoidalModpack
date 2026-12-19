local random = math.random

-- One parameter record and movement vector per burst. Keep the original
-- random sequence: stone shares one height, entrails roll a variant first.
local function burst(name, spread, frame_speed, low, high, h_min, h_max, variant)
    return function(surface, count, position, height_mp)
        height_mp = height_mp or 1
        local movement = {}
        local particle = {name = name, position = position, movement = movement, frame_speed = frame_speed}
        local speed_mp = 1
        if not h_min then
            particle.height = random(9, 11) * 0.1 * height_mp
            speed_mp = height_mp
        end
        for _ = 1, count do
            if variant then particle.name = random(3) == 1 and variant or name end
            movement[1], movement[2] = random(-spread, spread) * 0.01, random(-spread, spread) * 0.01
            particle.vertical_speed = random(low, high) * 0.01 * speed_mp
            if h_min then particle.height = random(h_min, h_max) * 0.1 * height_mp end
            surface.create_particle(particle)
        end
    end
end
create_stone_particles = burst('stone-particle-medium', 5, 1, 12, 14)
create_spark_particles = burst('spark-particle', 5, 0.3, 12, 14, 9, 11)
create_blood_particles = burst('blood-particle-carpet', 9, 2, 2, 5, 5, 15)
create_red_blood_particles = burst('mf-red-blood-particle', 9, 2, 2, 5, 5, 15)
create_guts_particles = burst('guts-entrails-particle-small-medium', 9, 2, 2, 5, 5, 15, 'guts-entrails-particle-big')
create_water_particles = burst('tintable-water-particle', 5, 1, 10, 12, 5, 15)
create_remnants_particles = burst('explosion-remnants-particle', 5, 1, 10, 12, 5, 15)
-- Space Age callers only.
create_lava_particles = burst('demolisher-shell-particle-small', 5, 1, 10, 12, 5, 15)

local function drops(surface, origin, count, name, height)
    local pos, movement = {}, {}
    local particle = {name = name, position = pos, movement = movement, frame_speed = 1, vertical_speed = 0, height = height or 3}
    for _ = 1, count do
        pos.x, pos.y = origin.x + random(0, 1), origin.y + random(0, 1)
        movement[1], movement[2] = random(-5, 5) * 0.002, random(-5, 5) * 0.002
        surface.create_particle(particle)
    end
end
function create_ceiling_drops(surface, position, count)
    drops(surface, position, math.ceil(count / 2), 'explosion-remnants-particle')
    drops(surface, position, count, 'stone-particle')
end
function create_water_drops(surface, position, count, height)
    drops(surface, position, count, 'tintable-water-particle', height)
end
