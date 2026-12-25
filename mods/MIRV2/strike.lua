-- Both kinds of launcher use the same in-game impact and warning effects.
local M = {}
local alert = {type = 'item', name = 'mirv-targeting-remote'}
local message = {'launch-detected'}
local sound = {path = 'entity-build/mirv-target'}
local offsets = {{8, 8}, {-8, -8}, {-8, 8}, {8, -8}}

local function coordinate(n)
    return type(n) == 'number' and n > -math.huge and n < math.huge
end

function M.launch(surface, position, source)
    if type(position) ~= 'table' or not (surface and surface.valid and source and source.valid ~= false) then return false end
    local origin, force = source.position, source.force
    if type(origin) ~= 'table' or not force then return false end
    local x, y = position.x or position[1], position.y or position[2]
    local sx = origin.x or origin[1]
    if not (coordinate(x) and coordinate(y) and coordinate(sx)) then return false end
    local point = {x = x, y = y}
    surface.request_to_generate_chunks(point, 4)
    local target = surface.create_entity{name = 'mirv-target', position = point, force = 'neutral'}
    if not (target and target.valid) then return false end
    local offset = math.max(-1000, math.min(1000, (x - sx) / 2))
    local projectile = surface.create_entity{name = 'mirv-projectile', position = {x - offset, y - 1250},
        force = force, target = target, speed = math.random(500, 650) / 200}
    if not (projectile and projectile.valid) then
        if target.valid then target.destroy() end
        return false
    end
    for _, player in pairs(game.connected_players) do
        if player.surface == surface then player.add_custom_alert(target, alert, message, true) end
    end
    surface.play_sound(sound)
    surface.create_trivial_smoke{name = 'mirv-smoke', position = point}
    surface.create_trivial_smoke{name = 'mirv-smoke-2', position = point}
    return true
end

function M.pollute(event)
    local point = event.target_position
    local surface = point and game.get_surface(event.surface_index)
    if not (surface and surface.pollutant_type) then return end
    for _, delta in ipairs(offsets) do
        surface.pollute({point.x + delta[1], point.y + delta[2]}, 666 / #offsets, 'mirv-launcher')
    end
end

return M
