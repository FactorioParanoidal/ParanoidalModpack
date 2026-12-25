local sites = require('sites')
local M = {}

function M.quality(value)
    if value == nil then return nil end
    local kind = type(value)
    local name = kind == 'string' and value or (kind == 'table' or kind == 'userdata') and value.name
    if type(name) ~= 'string' then return false end
    if name:match('^ic%-defect%-%d+$') then return 'normal' end
    return name
end

function M.indoors(surface)
    local api = remote.interfaces.factorissimo
    return api and api.is_factorissimo_surface and remote.call('factorissimo', 'is_factorissimo_surface', surface)
end

local function orbit(surface)
    local se = remote.interfaces['space-exploration']
    if not (se and se.get_zone_from_name and se.get_zone_is_space) then return false end
    local zone = remote.call('space-exploration', 'get_zone_from_name', {zone_name = surface.name})
    return zone and remote.call('space-exploration', 'get_zone_is_space', {zone_index = zone.index})
end

local function skip_excavation(surface)
    if not (surface and surface.valid and script.active_mods['space-age']) or script.active_mods['paranoidal-space-age-filter'] then return false end
    local planet = surface.planet
    if planet then return planet.name == 'aquilo' end
    return surface.name:find('aquilo', 1, true) ~= nil
end

function M.work(stage, variant)
    if variant == sites.helion and stage >= 5 then return 1 end
    return sites.excavation(stage) and storage.st_remove_stone_work or storage.st_insert_material_work
end

-- Only resolve the orbital entry rule for a new construction. A repair or a
-- remote create_site names an exact stage. Stage six itself cannot be skipped.
function M.next_stage(surface, start, variant)
    local stage = start
    if stage == 1 and surface and orbit(surface) then stage = 4 end
    local skip_dig = stage <= 3 and skip_excavation(surface)
    -- The silo's stage-five skip must not waive Helion's entire vessel.
    local required = variant == sites.helion and 5 or 6
    while stage < required and ((skip_dig and sites.excavation(stage)) or in_list(storage.skip_construction_stage, stage)) do
        stage = stage + 1
    end
    return stage
end

function M.pave(entity, variant, stage)
    if (stage ~= 4 and stage ~= 6) or variant == sites.probe or storage.st_dont_place_tiles
        or not storage.st_fill_concrete or remote.interfaces.warptorio2 then return end
    local surface, position, force = entity.surface, entity.position, entity.force
    if surface.platform or orbit(surface) or not prototypes.tile.concrete then return end
    -- A zone lookup may move, retire or reassign the site before paving.
    if not (surface.valid and entity.valid and force.valid) or entity.surface ~= surface or entity.force ~= force then return end
    local current = entity.position
    if current.x ~= position.x or current.y ~= position.y then return end
    local hazard = stage == 6 and prototypes.tile['refined-hazard-concrete-left']
    local radius = (stage == 6 and 6 or 5) + (variant == sites.cargo and 1 or 0)
    local cx, cy = math.floor(position.x), math.floor(position.y)
    local tiles = {}
    -- Helion is nine tiles across but ten deep, centred on a horizontal edge.
    local north = -radius - (variant == sites.helion and 1 or 0)
    for dy = north, radius do
        for dx = -radius, radius do
            local x, y = cx + dx, cy + dy
            local tile = surface.get_tile(x, y)
            local inner = math.abs(dx) < radius and dy > north and dy < radius
            local name = hazard and inner and hazard.name or 'concrete'
            if tile.name ~= name and tile.name ~= 'out-of-map' and not tile.collides_with('water_tile')
                and not tile.prototype.is_foundation and not tile.to_be_deconstructed() then
                tiles[#tiles + 1] = {name = name, position = {x, y}}
            end
        end
    end
    if #tiles > 0 then surface.set_tiles(tiles, true, 'abort_on_collision', false) end
end

return M
