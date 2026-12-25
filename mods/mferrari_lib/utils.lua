require('__mferrari_lib__/runtime/transfers')
require('__mferrari_lib__/runtime/blueprint')

local random, floor, ceil = math.random, math.floor, math.ceil
function Log(what) helpers.write_file('mf_log.log', serpent.block(what), true) end

function glow_on_entity(entity, scale, tint)
    return rendering.draw_sprite{sprite = 'mf_glow', target = entity, surface = entity.surface,
        tint = tint or {r = 1, g = 1, b = 1}, x_scale = scale, y_scale = scale, render_layer = 'radius-visualization'}
end
function light_on_entity(entity, scale, tint, intensity)
    return rendering.draw_light{sprite = 'mf_glow', target = entity, surface = entity.surface,
        color = tint, scale = scale, intensity = intensity or 0.8}
end

function GetRandomVector(v)
    local extent = math.max(1, floor(math.abs(v or 3)))
    local x, y
    repeat x, y = random(-extent, extent), random(-extent, extent) until x ~= 0 or y ~= 0
    return {x = x, y = y}
end
function validade_or_remove_from_list(entities)
    local kept = 0
    for i = 1, #entities do
        local e = entities[i]
        if e and e.valid then kept = kept + 1; entities[kept] = e end
    end
    for i = #entities, kept + 1, -1 do entities[i] = nil end
end

function safe_vehicle_teleport(vehicle, surface, position)
    if not (vehicle and vehicle.valid) or (vehicle.type ~= 'car' and vehicle.type ~= 'spider-vehicle') then return false end
    local pos = surface.find_non_colliding_position(vehicle.name, position, 50, 1)
    return vehicle.teleport(pos or position, surface)
end
function safe_player_teleport(player, surface, position)
    if not (player and player.valid) then return false end
    local character = player.character
    local name = character and character.valid and character.name or 'character'
    local pos = surface.find_non_colliding_position(name, position, 50, 1)
    return player.teleport(pos or position, surface)
end
function get_player_char_surface(player)
    if not (player and player.valid) then return end
    local character = player.character
    return character and character.valid and character.surface or player.surface
end
function get_gps_tag(position, surface)
    local pos = to_table(position)
    return '[gps=' .. floor(pos.x) .. ',' .. floor(pos.y) .. (surface and ',' .. surface.name or '') .. ']'
end

local function localised(name)
    local item = prototypes.item[name]
    if item then return item.localised_name, '[img=item/' .. name .. ']' end
    local equipment = prototypes.equipment[name]
    if equipment then
        local item_result = equipment.take_result
        return equipment.localised_name, item_result and '[img=item/' .. item_result.name .. ']' or ''
    end
    local fluid = prototypes.fluid[name]
    if fluid then return fluid.localised_name, '[img=fluid/' .. name .. ']' end
    local entity = prototypes.entity[name]
    if entity then return entity.localised_name, '[img=entity/' .. name .. ']' end
    local location = prototypes.space_location[name]
    if location then return location.localised_name, '[space-location=' .. name .. ']' end
    return '', ''
end
function get_localised_name(name, icon_first)
    local caption, icon = localised(name)
    if icon_first then return icon, caption end
    return caption, icon
end
function get_localized_name(name) return get_localised_name(name) end

function GetPositionAtDistance(surface, from, distance, name)
    if distance <= 0 then return surface.find_non_colliding_position(name, from, 1, 1) end
    for _ = 1, 20 do
        local x, y = random(distance, distance * 2), random(distance, distance * 2)
        if random(2) == 1 then x = -x end
        if random(2) == 1 then y = -y end
        local position = surface.find_non_colliding_position(name, {x = from.x + x, y = from.y + y}, distance, 1)
        if position then return position end
    end
end
local function nearby(players, surface, position, radius, want_characters)
    local result = {}
    if radius < 0 then return result end
    local limit = radius * radius
    for _, player in pairs(players) do
        local body = player.character
        if body and body.valid and body.surface == surface and distance_squared(position, body.position) <= limit then
            result[#result + 1] = want_characters and body or player
        end
    end
    return result
end
function get_players_near_position(surface, position, radius)
    return nearby(game.connected_players, surface, position, radius, false)
end
function get_players_near_object(object, radius, force, characters)
    if not (object and object.valid) then return {} end
    return nearby((force or game).connected_players, object.surface, object.position, radius, characters)
end
function count_players_on_surface(surface, force)
    local count = 0
    for _, player in pairs((force or game).connected_players) do
        local body = player.character
        if body and body.valid and body.surface == surface then count = count + 1 end
    end
    return count
end
function get_pos_near_enemy_nest(surface, spawn, force)
    local enemy = surface.find_nearest_enemy{position = spawn, max_distance = 500, force = force}
    if not enemy then return spawn end
    local nests = surface.find_entities_filtered{type = 'unit-spawner', position = enemy.position, radius = 300, force = enemy.force, limit = 5}
    if #nests == 0 then return spawn end
    local near = get_random_pos_near(nests[random(#nests)].position, 30)
    return surface.find_non_colliding_position('assembling-machine-1', near, 64, 1) or spawn
end

function flying_text_with_sound(player, text, options)
    options = options or {}
    player.create_local_flying_text{color = options.color, create_at_cursor = not options.position,
        surface = options.surface, position = options.position, time_to_live = options.time_to_live, text = text}
    local sound = options.sound or {path = 'utility/cannot_build'}
    player.play_sound(type(sound) == 'string' and {path = sound} or sound)
end
function entity_flying_text(entity, text, color, duration)
    return rendering.draw_text{text = text, use_rich_text = true, color = color or colors.lightred, surface = entity.surface,
        time_to_live = duration or 80, target = {entity = entity, offset = {-2 + random() * 4, -3 + random() * 2}}}
end
function surface_flying_text(surface, position, text, options)
    options = options or {}
    local render = rendering.draw_text{text = text, use_rich_text = true, color = options.color or colors.lightred,
        surface = surface, time_to_live = options.time_to_live or 80, target = position}
    surface.play_sound{path = options.sound or 'utility/cannot_build', position = position}
    return render
end
function mf_print(recipient, message, color, icon)
    recipient.print({'', icon or '', '[font=default-large-bold]', message, '[/font]'}, {color = color})
end
function alert_force_with_sound(force, text, sound, color, icon)
    force.play_sound{path = sound or 'mf_sound_alert'}
    mf_print(force, text, color or colors.lightred, icon)
end

function create_things_around(surface, things, count, position, radius, force)
    if #things == 0 then return end
    local entities = {}
    for _ = 1, count do
        local name = things[random(#things)]
        local pos = surface.find_non_colliding_position(name, get_random_pos_near(position, radius), math.max(1, radius), 2)
        if pos then
            local entity = surface.create_entity{name = name, position = pos, force = force}
            if entity then entities[#entities + 1] = entity end
        end
    end
    if #entities > 0 then return entities end
end
function prepare_spidertron(spider, ammo)
    if ammo then spider.insert(ammo) end
    if (script.active_mods.Krastorio2 or script.active_mods['Krastorio2-spaced-out']) and prototypes.item['kr-dt-fuel-cell'] then
        spider.insert{name = 'kr-dt-fuel-cell', count = 5}
    end
end
function validate_cost_items(items)
    for _, item in ipairs(items) do
        if not prototypes.item[item.name] or item.name == 'lithium' then return false end
    end
    return true
end
function GrantXP(force, amount)
    local api = remote.interfaces.RPG
    if api and api.TeamXP then remote.call('RPG', 'TeamXP', force, amount) end
end
function GrantXPPerc(force, percent)
    local api = remote.interfaces.RPG
    if api and api.TeamXPPerc then remote.call('RPG', 'TeamXPPerc', force, percent) end
end
function Get_XP_ratio(base) return ceil(base * ceil(game.forces.enemy.get_evolution_factor() * 100)) end

function translate_element_icon(signal, as_tag)
    if not signal then return end
    local name, kind, quality
    if type(signal) == 'string' then name, kind = signal, 'item'
    else name, kind, quality = signal.name, signal.type or 'item', signal.quality end
    if not name then return end
    if as_tag then return {type = kind, name = name, quality = quality} end
    return (kind == 'virtual' and 'virtual-signal' or kind) .. '/' .. name
end
function add_gui_text_list_for_items(gui, items)
    for _, item in ipairs(items) do
        local caption, icon = get_localised_name(item.name)
        gui.add{type = 'label', caption = format_number(item.count)}
        gui.add{type = 'label', caption = icon}
        gui.add{type = 'label', caption = caption}
    end
end

-- A LocalisedString has at most twenty parameters. Keep both leaves and
-- parents bounded, including lists too large for a single row of groups.
function get_text_list_for_required_items(items)
    local parts = {''}
    for _, item in ipairs(items) do
        local name, icon = get_localised_name(item.name)
        parts[#parts + 1], parts[#parts + 2] = '\n' .. item.count .. icon .. ' ', name
    end
    while #parts > 21 do
        local folded = {''}
        for i = 2, #parts, 20 do
            folded[#folded + 1] = {'', table.unpack(parts, i, math.min(i + 19, #parts))}
        end
        parts = folded
    end
    return parts
end
function get_icons_values_for_required_items_indexed(items)
    local out = {}
    for name, count in pairs(items) do out[#out + 1] = count .. '[item=' .. name .. ']' end
    return table.concat(out)
end
function get_icons_values_for_required_items(items)
    local out = {}
    for i, item in ipairs(items) do out[i] = item.count .. '[item=' .. item.name .. ']' end
    return table.concat(out, ',')
end

local repair_items = {
    'repair-pack', 'copper-cable', 'iron-gear-wheel', 'electronic-circuit', 'stone-brick', 'pipe', 'steel-plate', 'iron-stick',
    'engine-unit', 'plastic-bar', 'concrete', 'advanced-circuit', 'processing-unit', 'battery', 'low-density-structure',
    'warponium-plate', 'stone-tablet', 'iron-beam', 'motor', 'glass', 'electric-motor', 'silicon',
    -- IR3
    'copper-pipe', 'copper-repair-tool', 'bronze-repair-tool', 'steel-repair-tool', 'copper-beam', 'copper-gear-wheel',
    'tin-gear-wheel', 'copper-piston', 'iron-piston', 'iron-plate-heavy', 'gold-cable', 'gold-foil', 'lead-plate-special',
    'carbon-foil', 'chromium-rod', 'chromium-piston', 'chromium-plate-heavy', 'chromium-window',
    -- Exotic Industries, Krastorio and Space Age
    'ei_insulated-wire', 'ei_steel-machanical-parts', 'ei_copper-beam', 'ei_copper-machanical-parts', 'ei_iron-beam',
    'ei_iron-machanical-parts', 'ei_gold-plate', 'ei_lead-plate', 'ei_glass', 'ei_ceramic', 'kr-imersium-plate',
    'kr-ai-core', 'kr-automation-core', 'kr-electronic-components', 'kr-steel-gear-wheel', 'kr-steel-beam', 'kr-energy-control-unit',
    'lithium-plate', 'carbon-fiber', 'tungsten-plate', 'supercapacitor',
}
function GetRandonRepairItems(force, nitems, extras, fixed, multiplier, cap_stack)
    local candidates, repairs = {}, {}
    local recipes = force.recipes
    for _, name in ipairs(repair_items) do
        local recipe = recipes[name]
        if recipe and recipe.enabled and prototypes.item[name] then candidates[#candidates + 1] = name end
    end
    if extras then
        for _, name in ipairs(extras) do if prototypes.item[name] then candidates[#candidates + 1] = name end end
    end
    for i = 1, math.min(nitems or 4, #candidates) do
        local count = ceil(random(100, 300) * (multiplier or 1))
        local name = table.remove(candidates, random(#candidates))
        if cap_stack then count = math.min(count, prototypes.item[name].stack_size) end
        repairs[i] = {name = name, count = count}
    end
    if fixed then for _, item in ipairs(fixed) do repairs[#repairs + 1] = table.deepcopy(item) end end
    return repairs, get_icons_values_for_required_items(repairs), get_text_list_for_required_items(repairs)
end

function get_the_nearest_entity(entities, position)
    local best, minimum
    for _, entity in pairs(entities) do
        if entity.valid then
            local d = distance_squared(entity.position, position)
            if not minimum or d < minimum then best, minimum = entity, d end
        end
    end
    if best then return best, math.sqrt(minimum) end
end
function entity_shock_hazard(entity, radius, count, anything)
    if not (entity and entity.valid) then return end
    local surface, pos = entity.surface, entity.position
    local targets = anything and surface.find_entities_filtered{position = pos, radius = radius}
        or surface.find_enemy_units(pos, radius, entity.force)
    local size = 0
    for _, target in ipairs(targets) do
        if target.valid and target.destructible then size = size + 1; targets[size] = target end
    end
    if size == 0 then return end
    for _ = 1, count do
        local target = targets[random(size)]
        if entity.valid and target.valid and target.destructible and target.health and target.health > 0 then
            surface.create_entity{name = 'electric-beam', position = pos, source = entity, target = target.position, duration = 40}
        end
    end
end
function safe_build(name, surface, position, force, radius)
    -- A zero radius asks Factorio for an unbounded search, not an exact fit.
    local pos = surface.find_non_colliding_position(name, position, math.max(1, radius or 50), 1)
    if pos then return surface.create_entity{name = name, position = pos, force = force} end
end
function get_SA_space_locations(planet_only)
    local names, text = {}, {}
    for name, proto in pairs(prototypes.space_location) do
        if not proto.hidden and (not planet_only or game.planets[name]) then
            names[#names + 1] = name
            text[#text + 1] = {'', '[space-location=' .. name .. ']', proto.localised_name}
        end
    end
    return names, text
end

-- Collect the resource index once, not one native radius search per tile.
function create_resource_near_entity(entity, area, resource, amount)
    local surface, box = entity.surface, entity.bounding_box
    local rows, empty, matching = {}, {}, {}
    for _, ore in pairs(surface.find_entities_filtered{area = area, type = 'resource'}) do
        local p = ore.position
        local x, y = floor(p.x), floor(p.y)
        local row = rows[y]
        if not row then row = {}; rows[y] = row end
        row[x] = row[x] or ore
    end
    local a, b = box.left_top, box.right_bottom
    for _, tile in pairs(surface.find_tiles_filtered{area = area}) do
        local p = tile.position
        if p.x < a.x or p.x >= b.x or p.y < a.y or p.y >= b.y then
            local ore = rows[p.y] and rows[p.y][p.x]
            if not ore then empty[#empty + 1] = p
            elseif ore.name == resource then matching[#matching + 1] = ore end
        end
    end
    local ore
    if #empty > 0 then
        local pos = empty[random(#empty)]
        ore = surface.create_entity{name = resource, position = pos, amount = amount + random(10)}
    elseif #matching > 0 then
        ore = matching[random(#matching)]
        ore.amount = ore.amount + amount + random(10)
    end
    if ore and ore.valid then create_stone_particles(surface, 25, ore.position) end
    return ore
end
function get_chunks_from_positions(positions)
    local seen, chunks = {}, {}
    for _, position in pairs(positions) do
        local x, y = floor((position.x or position[1]) / 32), floor((position.y or position[2]) / 32)
        local row = seen[y]
        if not row then row = {}; seen[y] = row end
        if not row[x] then
            row[x] = true
            chunks[#chunks + 1] = {x = x, y = y}
        end
    end
    return chunks
end

-- Lua 5.2 has no utf8 library. Advance across complete code points and keep
-- the existing two-character cost for an indivisible [kind=value] tag.
function limit_text_with_icons(text, max_chars)
    if not text or max_chars <= 0 then return '' end
    text = text:match('^%s*(.-)%s*$')
    local i, spent = 1, 0
    while i <= #text and spent < max_chars do
        local last
        if text:byte(i) == 91 then last = text:match('^%[[^%[%]=]+=[^%[%]]*%]()', i) end
        if last then
            if spent + 2 > max_chars then break end
            i, spent = last, spent + 2
        else
            i, spent = i + 1, spent + 1
            while i <= #text and text:byte(i) >= 128 and text:byte(i) < 192 do i = i + 1 end
        end
    end
    return text:sub(1, i - 1)
end

function calculate_movement_vector(a, b, seconds, named)
    local ticks = seconds * 60
    local x, y = 0, 0
    if ticks > 0 then x, y = (b.x - a.x) / ticks, (b.y - a.y) / ticks end
    if named then return {x = x, y = y} end
    return {x, y}
end
function ChartArea(force, position, chunks, surface)
    force.chart(surface, GetAreaAroundPos(position, 32 * chunks))
end
function stretch_sprite_to_size(gui, size)
    gui.style.width, gui.style.height = size, size
    gui.style.stretch_image_to_widget_size = true
end
function build_tile_around_entity(entity, tile_name, radius, adjust_L, adjust_R)
    local bb = entity.bounding_box
    local function edge(p, offset, adjustment)
        return {x = ceil(p.x + offset) - 1 + adjustment, y = ceil(p.y + offset) - 1 + adjustment}
    end
    AddTile(tile_name, {left_top = edge(bb.left_top, -radius, adjust_L or 0),
        right_bottom = edge(bb.right_bottom, radius, adjust_R or 0)}, entity.surface)
end
local directions = {{0,-1}, {1,-1}, {1,0}, {1,1}, {0,1}, {-1,1}, {-1,0}, {-1,-1}}
function get_randon_diagonal_distance(pos, distance)
    local d = directions[random(8)]
    if d[1] ~= 0 and d[2] ~= 0 then distance = distance / 1.5 end
    return {x = pos.x + d[1] * distance, y = pos.y + d[2] * distance}
end
function apply_proportional_damage_on_area(surface, position, radius, damage, except, force, dmg_type, no_friend, scorchmark)
    dmg_type, force = dmg_type or 'impact', force or game.forces.enemy
    if scorchmark then
        surface.create_entity{name = 'medium-scorchmark', position = position, force = 'neutral'}
        surface.destroy_decoratives{area = GetAreaAroundPos(position, radius)}
    end
    local half = radius * 0.5
    local limit = half * half
    for _, entity in pairs(surface.find_entities_filtered{position = position, radius = radius}) do
        if entity.valid and entity ~= except and entity.health and entity.destructible then
            local owner = entity.force
            if not no_friend or (owner ~= force and not force.get_friend(owner)) then
                local d2 = distance_squared(entity.position, position)
                local final = damage
                if half > 0 and d2 > limit then final = damage * math.max(0.25, 1 - (math.sqrt(d2) - half) / half * 0.75) end
                entity.damage(final, force, dmg_type)
            end
        end
    end
end
