local floor, ceil, abs, random = math.floor, math.ceil, math.abs, math.random

function count_force_players_in_surface(force, surface)
    local count = 0
    if surface and surface.valid then
        for _, player in pairs(force.players) do
            local body = player.character
            if body and body.valid and body.surface == surface then count = count + 1 end
        end
    end
    return count
end

local function sample(surface, fields)
    local points = {}
    for chunk in surface.get_chunks() do
        if surface.is_chunk_generated(chunk) then
            points[#points + 1] = {x = chunk.x * 32, y = chunk.y * 32}
            if #points == 6 then break end
        end
    end
    if #points == 0 then return {} end
    return surface.calculate_tile_properties(fields, points)
end
local function average(values)
    if not values or #values == 0 then return 0 end
    local total = 0
    for i = 1, #values do total = total + values[i] end
    return total / #values
end
function getPlanetTempAuxMoist(surface)
    local values = sample(surface, {'temperature', 'aux', 'moisture'})
    return average(values.temperature), average(values.aux), average(values.moisture)
end
function getPlanetTemperature(surface)
    return average(sample(surface, {'temperature'}).temperature)
end
function GetLocalTemp(surface, position)
    local values = surface.calculate_tile_properties({'temperature'}, {position}).temperature
    return values and values[1]
end
function GetLocalAux(surface, position)
    local values = surface.calculate_tile_properties({'aux'}, {position}).aux
    return values and values[1]
end
function getTemperatureAtEntity(entity)
    if entity and entity.valid then return GetLocalTemp(entity.surface, entity.position) end
end

-- Chunk indices are not world positions. Keep the conversions here rather
-- than relying on some other mod loading a global Chunk library first.
local function chunk_at(position)
    if not position then return {x = 0, y = 0} end
    return {x = floor((position.x or position[1]) / 32), y = floor((position.y or position[2]) / 32)}
end
local function center(chunk, offset)
    return {x = chunk.x * 32 + offset, y = chunk.y * 32 + offset}
end
local function step(direction, minimum)
    local v = direction or GetRandomVector()
    local x, y = v.x or v[1], v.y or v[2]
    local length = math.sqrt(x*x + y*y)
    if length == 0 then return end
    local count = math.max(1, ceil((minimum or 1) / length))
    return x * count, y * count
end
local function generate(surface, chunk)
    if surface.is_chunk_generated(chunk) then return true end
    surface.request_to_generate_chunks(center(chunk, 16), 1)
    surface.force_generate_chunk_requests()
    return surface.is_chunk_generated(chunk)
end
function FindRandomDistantChunk(initial_position, chunk_distance)
    local chunk = chunk_at(initial_position)
    local dx, dy = step(nil, chunk_distance)
    if dx and chunk_distance > 0 then chunk.x, chunk.y = chunk.x + dx, chunk.y + dy end
    return chunk
end
function get_tiles_positions(tiles)
    local positions = {}
    for _, tile in pairs(tiles) do positions[#positions + 1] = tile.position end
    return positions
end
-- Public helper returns the first and last tile, inclusive.
function get_chunk_area_tiles(chunk)
    return {left_top = center(chunk, 0), right_bottom = center(chunk, 31)}
end
function chunk_has_tiles(surface, chunk, different_from)
    return surface.count_tiles_filtered{area = {center(chunk, 0), center(chunk, 32)},
        name = different_from or 'out-of-map', invert = true, limit = 1} > 0
end

-- A normal infinite surface need not contain an empty chunk in any direction.
-- Never loop indefinitely or return an occupied place on exhaustion.
local MAX_PROBES = 500
function FindOutOfMapPlace(surface, initial_position, min_distance, direction, return_pos, ignore_initial)
    local chunk = chunk_at(initial_position)
    local dx, dy = step(direction, min_distance)
    for _ = 1, MAX_PROBES do
        if not ignore_initial and not chunk_has_tiles(surface, chunk) then
            return return_pos and center(chunk, 15) or chunk
        end
        if not dx then return end
        ignore_initial = false
        chunk.x, chunk.y = chunk.x + dx, chunk.y + dy
        if not generate(surface, chunk) then return end
    end
end
function FindMapEdges(surface, initial_position, min_distance, max_distance, direction, force_min_generation)
    local origin = chunk_at(initial_position)
    local dx, dy = step(direction)
    if not dx then return nil, nil end
    local last, chunk
    local length = math.sqrt(dx*dx + dy*dy)
    local start = math.max(0, ceil((min_distance or 0) / length))
    local finish = start + MAX_PROBES - 1
    if max_distance then finish = math.min(finish, floor(max_distance / length)) end
    for i = 0, finish do
        chunk = {x = origin.x + i*dx, y = origin.y + i*dy}
        local generated = surface.is_chunk_generated(chunk)
        if not generated and force_min_generation and i > 0 and i <= start then generated = generate(surface, chunk) end
        if generated then last = chunk elseif i >= start then return last, chunk end
    end
    return last, nil
end
function is_this_area_empty(chunk, surface, size)
    local from, to = center(chunk, 16 - size), center(chunk, 17 + size)
    return surface.count_tiles_filtered{area = {from, to}, name = 'out-of-map', invert = true, limit = 1} == 0
end
function FindEmptyPlace(surface, size, initial_position, min_chunks, max_tries)
    local chunk = chunk_at(initial_position)
    local direction = GetRandomVector()
    if min_chunks then
        local dx, dy = step(direction, min_chunks)
        if not dx then return end
        chunk.x, chunk.y = chunk.x + dx, chunk.y + dy
    end
    for _ = 1, max_tries or MAX_PROBES do
        if not generate(surface, chunk) then return end
        if is_this_area_empty(chunk, surface, size) then return center(chunk, 16) end
        chunk.x, chunk.y = chunk.x + direction.x, chunk.y + direction.y
    end
end

local function list(value)
    if type(value) == 'string' then return {value} end
    return value
end
local function pick(names) return names[random(#names)] end
local function create_ore(surface, names, position, amount)
    local ore = surface.create_entity{name = pick(names), amount = amount, position = position}
    if ore then return amount end
    return 0
end
function GenerateResourcePatch(surface, resource, diameter, pos, amount, dry_only, circle)
    local names, total = list(resource), 0
    if not names or #names == 0 or amount <= 0 or diameter < 0 then return 0 end
    local random_circle = random(2) == 1
    if circle == nil then circle = random_circle end
    local mid = floor(diameter / 2)
    local offset = circle and mid or 0
    local x0, y0 = pos.x - offset, pos.y - offset
    for y = 0, diameter do
        local dy2 = (y - mid)^2
        for x = 0, diameter do
            if not circle or mid == 0 or (x - mid)^2 + dy2 < mid^2 then
                local p = {x = x0 + x, y = y0 + y}
                if not dry_only or not surface.get_tile(p).collides_with('water_tile') then
                    total = total + create_ore(surface, names, p, amount)
                end
            end
        end
    end
    return total
end
function GenerateOrganicResourcePatch(surface, resource, diameter, pos, amount, dry_only, stones)
    local names, total = list(resource), 0
    if not names or #names == 0 or amount <= 0 or diameter <= 0 then return 0 end
    local radius, seed_x, seed_y = diameter / 2, random(1000), random(1000)
    local decorate = type(stones) == 'table' and #stones > 0
    for dy = -radius, radius do
        local y = pos.y + dy
        local row = math.sin((y + seed_y) * 0.2) * 0.5
        for dx = -radius, radius do
            local x = pos.x + dx
            local noise = (math.sin((x + seed_x) * 0.2) * 0.5 + row + math.sin((x - y) * 0.4) * 0.2) * 0.3
            local threshold = math.sqrt(dx*dx + dy*dy) / radius + noise
            if threshold < 0.8 and (not dry_only or not surface.get_tile(x, y).collides_with('water_tile')) then
                local p = {x = x, y = y}
                local richness = math.max(1, floor(amount * math.max(0.1, 1.2 - threshold)))
                total = total + create_ore(surface, names, p, richness)
                if decorate and threshold < 0.4 and random() < 0.15 then
                    surface.create_entity{name = pick(stones), position = p, raise_built = true}
                end
            end
        end
    end
    return total
end

local function bounds(area)
    local a, b = area.left_top or area[1], area.right_bottom or area[2]
    return a.x or a[1], a.y or a[2], b.x or b[1], b.y or b[2]
end
local function add(tiles, name, pos) tiles[#tiles + 1] = {name = name, position = pos} end
local function set(surface, tiles)
    if #tiles > 0 then surface.set_tiles(tiles) end
end
local function clear_at(surface, pos, names)
    for _, entity in pairs(surface.find_entities_filtered{position = pos, name = names}) do
        if entity.valid then entity.destroy() end
    end
end
local function border(surface, points, names, force)
    names = list(names)
    if not names or #names == 0 then return end
    for _, p in ipairs(points) do surface.create_entity{name = pick(names), position = p, force = force or 'neutral'} end
end

local function circle_tiles(surface, pos, radius, tiles, hollow, entrance, edges, clear_entity)
    local fill, rim = {}, {}
    local outer, inner = radius^2, math.max(0, radius - 1)^2
    for x = pos.x - radius, pos.x + radius do
        local dx2 = (pos.x - x)^2
        for y = pos.y - radius, pos.y + radius do
            local d2 = dx2 + (pos.y - y)^2
            if floor(d2) < outer and (not hollow or surface.get_tile(x, y).name == 'out-of-map') then
                local p = {x = x, y = y}
                add(fill, pick(tiles), p)
                if clear_entity then clear_at(surface, p, clear_entity) end
                if edges and d2 >= inner and (not entrance or distance_squared(p, entrance) > 9) then rim[#rim + 1] = p end
            end
        end
    end
    set(surface, fill)
    return rim
end
function CreateRoundRoom(surface, entrance, pos, radius, tiles, border_entity, force, clear_entity)
    local rim = circle_tiles(surface, pos, radius, list(tiles), true, entrance, border_entity, clear_entity)
    border(surface, rim, border_entity, force)
    return {center = pos, size = radius - 2}
end
function FillCircle(surface, pos, radius, tiles)
    circle_tiles(surface, pos, radius, list(tiles))
end

function CreateRectRoom(surface, entrance, direction, size, tiles, border_entity, force, clear_entity, collapse)
    local horizontal = direction.x ~= 0
    local stride = horizontal and direction.x or direction.y
    if stride == 0 then return end
    local x, y = entrance.x, entrance.y
    local width = math.max(size, 9)
    local length = random(width - 4, width + 20)
    local fill, rim, hit, travelled = {}, {}, 0, 0
    tiles = list(tiles)
    for row = 1, length do
        travelled = row
        local drift = row % 3 == 0 and random(-1, 1) or 0
        x = x + (horizontal and stride or drift)
        y = y + (horizontal and drift or stride)
        local first = #fill + 1
        for offset = -width, width do
            local p = {x = x + (horizontal and 0 or offset), y = y + (horizontal and offset or 0)}
            if surface.get_tile(p).name == 'out-of-map' then
                add(fill, pick(tiles), p)
            else
                if clear_entity then clear_at(surface, p, clear_entity) end
                hit = hit + 1
                if not collapse and hit > 10 then break end
            end
        end
        local stop = not collapse and hit > 10
        if border_entity then
            for i = first, #fill do
                local p = fill[i].position
                local offset = horizontal and p.y - y or p.x - x
                if stop or row == length or abs(offset) == width or (row == 1 and distance_squared(p, entrance) > 9) then
                    rim[#rim + 1] = p
                end
            end
        end
        if stop then break end
    end
    set(surface, fill)
    border(surface, rim, border_entity, force)
    return {center = {x = ceil((x + entrance.x) / 2), y = ceil((y + entrance.y) / 2)}, size = floor(travelled / 2)}
end

function is_this_tile_pos_neighboring(surface, pos, tile_name)
    for dy = -1, 1 do
        for dx = -1, 1 do
            if (dx ~= 0 or dy ~= 0) and surface.get_tile(pos.x + dx, pos.y + dy).name == tile_name then return true end
        end
    end
    return false
end

-- Batch requests by chunk, not by tile. Irregular rows can drift out of the
-- initial rectangle, so extend the range only when a new chunk is touched.
local function prepare(surface, known, x1, y1, x2, y2)
    local pending = {}
    for cy = floor(y1 / 32), floor(y2 / 32) do
        local row = known[cy]
        if not row then row = {}; known[cy] = row end
        for cx = floor(x1 / 32), floor(x2 / 32) do
            if row[cx] == nil then
                local chunk = {x = cx, y = cy}
                row[cx] = surface.is_chunk_generated(chunk)
                if not row[cx] then
                    surface.request_to_generate_chunks(center(chunk, 16), 0)
                    pending[#pending + 1] = chunk
                end
            end
        end
    end
    if #pending > 0 then
        surface.force_generate_chunk_requests()
        for _, chunk in ipairs(pending) do known[chunk.y][chunk.x] = surface.is_chunk_generated(chunk) end
    end
end
function AddTile(name, area, surface, entity_in_border, irregular, only_on_tile, avoid_neighbor_tile)
    local x1, y1, x2, y2 = bounds(area)
    local fill, rim, known, dx = {}, {}, {}, 0
    local function place(x, y, edge)
        local row = known[floor(y / 32)]
        if not row or not row[floor(x / 32)] then return end
        if only_on_tile and surface.get_tile(x, y).name ~= only_on_tile then return end
        local chosen = type(name) == 'table' and pick(name) or name
        local p = {x = x, y = y}
        if avoid_neighbor_tile and is_this_tile_pos_neighboring(surface, p, avoid_neighbor_tile) then return end
        add(fill, chosen, p)
        if entity_in_border and edge then rim[#rim + 1] = p end
    end
    if not irregular then prepare(surface, known, x1, y1, x2, y2) end
    for y = y1, y2 do
        if irregular then
            dx = dx + random(-1, 1)
            prepare(surface, known, x1 + dx, y == y1 and y - 1 or y, x2 + dx, y == y2 and y + 1 or y)
        end
        for x = x1, x2 do
            if irregular and y == y1 and random(2) == 1 then place(x + dx, y - 1, false) end
            if irregular and y == y2 and random(2) == 1 then place(x + dx, y + 1, false) end
            place(x + dx, y, y == y1 or y == y2 or x == x1 or x == x2)
        end
    end
    set(surface, fill)
    if entity_in_border then border(surface, rim, entity_in_border.names, entity_in_border.force) end
end

function AddRiver(river, surface)
    local fill = {}
    local x1, y1, x2, y2 = bounds(river)
    surface.destroy_decoratives{area = river}
    for y = y1, y2 do
        for x = x1, x2 do
            local edge = y <= y1 + 1 or y >= y2 - 1 or x <= x1 + 1 or x >= x2 - 1
            add(fill, edge and 'water' or 'deepwater', {x = x, y = y})
        end
    end
    set(surface, fill)
end
function ClearArea(area, surface, except)
    for _, e in pairs(surface.find_entities(area)) do
        if e.valid and e.type ~= 'character' and e.name ~= except then e.destroy() end
    end
end

local function inland(surface, x, y)
    return surface.get_tile(x, y).name ~= 'out-of-map' and surface.get_tile(x + 1, y).name ~= 'out-of-map'
        and surface.get_tile(x - 1, y).name ~= 'out-of-map' and surface.get_tile(x, y + 1).name ~= 'out-of-map'
        and surface.get_tile(x, y - 1).name ~= 'out-of-map'
end
function add_water_lake(surface, pos, size, water_tile_names, fish_proba)
    local fill, fish = {}, {}
    local names = list(water_tile_names)
    if not names or #names == 0 or size <= 0 then return fill end
    local radius, seed = size / 2, random(1000)
    for dy = -radius, radius do
        local y = pos.y + dy
        local row = math.cos(y * 0.4) * 0.5
        for dx = -radius, radius do
            local x = pos.x + dx
            local angle = math.atan2(dy, dx)
            local dist = math.sqrt(dx*dx + dy*dy)
            local shape = (math.sin(angle * 3 + seed) * 0.15 + math.cos(angle * 2 - seed) * 0.1) * radius
            local edge = math.sin(x * 0.4) * 0.5 + row
            if (dist < radius * 0.5 or dist < radius * 0.9 + shape + edge) and inland(surface, x, y) then
                local p = {x = x, y = y}
                add(fill, pick(names), p)
                if fish_proba and dist < radius * 0.3 and random() < fish_proba then fish[#fish + 1] = p end
            end
        end
    end
    if #fill > 0 then
        surface.set_tiles(fill, true)
        for _, p in ipairs(fish) do surface.create_entity{name = 'fish', position = p} end
    end
    return fill
end

local fish_tiles = {water = true, deepwater = true, ['water-green'] = true, ['deepwater-green'] = true,
    ['water-shallow'] = true, ['water-mud'] = true}
function AddFishArea(surface, area, ratio)
    local x1, y1, x2, y2 = bounds(area)
    for y = y1, y2 do
        for x = x1, x2 do
            if fish_tiles[surface.get_tile(x, y).name] and random() <= ratio then surface.create_entity{name = 'fish', position = {x, y}} end
        end
    end
end
function FillWaterWith(surface, area, fallback)
    local water = surface.find_tiles_filtered{area = area, collision_mask = 'water_tile'}
    if #water == 0 then return end
    local ground = surface.find_tiles_filtered{area = area, collision_mask = 'ground_tile', limit = 1}[1]
    local names = ground and {ground.name} or list(fallback or 'grass-1')
    local fill = {}
    for _, tile in pairs(water) do add(fill, pick(names), tile.position) end
    set(surface, fill)
end
function FillWith(surface, area, what, withwhat)
    local x1, y1, x2, y2 = bounds(area)
    local fill, allowed = {}, nil
    if what then
        allowed = {}
        for _, name in pairs(list(what)) do allowed[name] = true end
    end
    for y = y1, y2 do
        for x = x1, x2 do
            if not allowed or allowed[surface.get_tile(x, y).name] then
                add(fill, type(withwhat) == 'table' and pick(withwhat) or withwhat, {x = x, y = y})
            end
        end
    end
    if #fill > 0 then surface.set_tiles(fill); return fill end
end
function FillBondariesWith(surface, area, withwhat, maximum, minimum)
    local x1, y1, x2, y2 = bounds(area)
    local fill = {}
    for y = y1, y2 do
        for x = x1, x2 do
            local d = math.max(abs(x), abs(y))
            if (maximum and d > maximum) or (minimum and d < minimum) then
                add(fill, withwhat, {x = x, y = y})
            end
        end
    end
    set(surface, fill)
end
function position_adjust_distance_from_center(position, distance)
    local x, y = position.x, position.y
    if abs(x) > abs(distance) then x = x > 0 and x + distance or x - distance end
    if abs(y) > abs(distance) then y = y > 0 and y + distance or y - distance end
    return {x = x, y = y}
end
function clear_and_fill_area(surface, position, size, fill, except)
    local area = GetAreaAroundPos(position, size)
    ClearArea(area, surface, except)
    if fill then FillWaterWith(surface, area) end
end

function set_empty_mapgen(tile, settings)
    settings.autoplace_controls = {}
    settings.default_enable_all_autoplace_controls = false
    settings.autoplace_settings = {
        entity = {treat_missing_as_default = false, settings = {}},
        tile = {treat_missing_as_default = false, settings = {[tile] = {frequency = 1, size = 1, richness = 1}}},
        decorative = {treat_missing_as_default = false, settings = {}},
    }
    settings.cliff_settings = {name = 'cliff', control = 'nauvis_cliff', cliff_elevation_0 = 1024,
        cliff_elevation_interval = 0, cliff_smoothing = 0, richness = 0}
end
function get_empty_mapgen(tile, properties)
    local settings = {height = 2000000, width = 2000000, seed = 1, starting_area = 1, starting_points = {{x = 0, y = 0}},
        no_enemies_mode = false, peaceful_mode = false, property_expression_names = properties or {}}
    set_empty_mapgen(tile, settings)
    return settings
end
