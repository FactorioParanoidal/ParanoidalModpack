local Chest = {}

Chest.color = {r = 200 / 255, g = 110 / 255, b = 38 / 255}
Chest.entity_types = {"container", "logistic-container", "infinity-container", "linked-container"}
Chest.unlocked = function(force) return force.technologies["factory-connection-type-chest"].researched end

local blacklisted = {["factory-overlay-controller"] = true}
for tier = 1, 4 do
    blacklisted["factory-requester-chest-factory-" .. tier] = true
    blacklisted["factory-eject-chest-factory-" .. tier] = true
end

local function is_endpoint(entity)
    return entity.valid and not blacklisted[entity.name] and not factorissimo.is_roboport_exterior_chest(entity)
end

-- A pair of linked terminals can refer to the same inventory, and the link can change in place.
local function is_same_inventory(outside, inside)
    return outside == inside or (outside.type == "linked-container" and inside.type == "linked-container"
        and outside.name == inside.name and outside.force_index == inside.force_index and outside.link_id == inside.link_id)
end

local function get_chest_type(chest)
    local type = chest.prototype.logistic_mode
    if type == "requester" then
        return "input"
    elseif type == "active-provider" then
        return "output"
    elseif type == "passive-provider" then
        return "output"
    elseif type == "buffer" then
        return "output"
    elseif type == "storage" then
        return "input"
    else
        return "neutral"
    end
end

Chest.connect = function(factory, cid, cpos, outside_entity, inside_entity, settings)
    if not (is_endpoint(outside_entity) and is_endpoint(inside_entity)) then return nil end

    -- Connection mode: 0 for balance, 1 for inwards, 2 for outwards
    if not settings.mode then
        local outside_type = get_chest_type(outside_entity)
        local inside_type = get_chest_type(inside_entity)
        if outside_type == inside_type then
            settings.mode = 0
        elseif outside_type == "input" or inside_type == "output" then
            settings.mode = 1
        elseif outside_type == "output" or inside_type == "input" then
            settings.mode = 2
        end
    end

    return {outside = outside_entity, inside = inside_entity, do_tick_update = true}
end

Chest.recheck = function(conn)
    return is_endpoint(conn.outside) and is_endpoint(conn.inside)
end

local DELAYS = {10, 20, 60, 180, 600}
local DEFAULT_DELAY = 60
Chest.indicator_settings = {"d0", "b0"}

for _, v in pairs(DELAYS) do
    table.insert(Chest.indicator_settings, "d" .. v)
    table.insert(Chest.indicator_settings, "b" .. v)
end

local function make_valid_delay(delay)
    for _, v in pairs(DELAYS) do
        if v == delay then return v end
    end
    return 0 -- Catchall
end

Chest.direction = function(conn)
    local mode = (conn._settings.mode or 0)
    if mode == 0 then
        return "b" .. make_valid_delay(conn._settings.delay or DEFAULT_DELAY), defines.direction.north
    elseif mode == 1 then
        return "d" .. make_valid_delay(conn._settings.delay or DEFAULT_DELAY), conn._factory.layout.connections[conn._id].direction_in
    else
        return "d" .. make_valid_delay(conn._settings.delay or DEFAULT_DELAY), conn._factory.layout.connections[conn._id].direction_out
    end
end

Chest.rotate = function(conn, reversed)
    conn._settings.mode = ((conn._settings.mode or 0) + (reversed and 2 or 1)) % 3
    local mode = conn._settings.mode
    if reversed and mode ~= 0 then mode = 3 - mode end
    if mode == 0 then
        return {"factory-connection-text.balance-mode"}
    elseif mode == 1 then
        return {"factory-connection-text.input-mode"}
    else
        return {"factory-connection-text.output-mode"}
    end
end

Chest.adjust = function(conn, positive)
    local delay = conn._settings.delay or DEFAULT_DELAY
    if positive then
        for i = #DELAYS, 1, -1 do
            if DELAYS[i] < delay then
                delay = DELAYS[i]
                break
            end
        end
        conn._settings.delay = delay
        return {"factory-connection-text.update-faster", delay}
    else
        for i = 1, #DELAYS do
            if DELAYS[i] > delay then
                delay = DELAYS[i]
                break
            end
        end
        conn._settings.delay = delay
        return {"factory-connection-text.update-slower", delay}
    end
end

local function get_contents_by_quality(contents)
    local count_by_quality = {}
    for _, item_data in pairs(contents) do
        local item = item_data.name
        local by_quality = count_by_quality[item]
        if not by_quality then
            by_quality = {}
            count_by_quality[item] = by_quality
        end
        by_quality[item_data.quality] = item_data.count
    end
    return count_by_quality
end

local function balance_items(item, quality, count, input_inv, output_inv)
    if count <= 0 then return end
    local id = {name = item, quality = quality}
    local find = input_inv.find_item_stack
    while count > 0 do
        local stack = find(id)
        if not stack then break end

        local available = stack.count
        if available > count then
            if -- this method will wipe data for the following item types. We instead swap full stacks.
                stack.is_blueprint or
                stack.is_blueprint_book or
                stack.is_item_with_label or
                stack.is_item_with_inventory or
                stack.is_item_with_entity_data or
                stack.is_selection_tool or
                stack.is_armor
            then
                local empty_stack = output_inv.find_empty_stack()
                if empty_stack then stack.swap_stack(empty_stack) end -- May cause "sloshing"
                return
            end

            local tagged = stack.is_item_with_tags
            local amount_moved = output_inv.insert {
                name = item,
                count = count,
                quality = quality,
                health = stack.health,
                durability = stack.is_tool and stack.durability or nil,
                ammo = stack.is_ammo and stack.ammo or nil,
                tags = tagged and stack.tags or nil,
                custom_description = tagged and stack.custom_description or nil,
                spoil_percent = stack.spoil_percent,
            }
            stack.count = available - amount_moved
            break
        else
            local amount_moved = output_inv.insert(stack)
            if amount_moved == available then
                stack.clear()
            elseif amount_moved == 0 then
                break
            else
                stack.count = available - amount_moved
            end
            count = count - amount_moved
        end
    end
end

local floor = math.floor
local EMPTY = {}
local function balance_chests(outside_inv, inside_inv)
    local outside_empty, inside_empty = outside_inv.is_empty(), inside_inv.is_empty()
    if outside_empty and inside_empty then return end
    local outside = outside_empty and EMPTY or outside_inv.get_contents()
    local inside = inside_empty and EMPTY or inside_inv.get_contents()
    -- One item/grade on the link: no grouping maps or second traversal needed.
    if not outside[2] and not inside[2] then
        local a, b = outside[1], inside[1]
        if not a or not b or (a.name == b.name and a.quality == b.quality) then
            local diff = (a and a.count or 0) - (b and b.count or 0)
            if diff > 1 then
                balance_items(a.name, a.quality, floor(diff / 2), outside_inv, inside_inv)
            elseif diff < -1 then
                balance_items(b.name, b.quality, floor(-diff / 2), inside_inv, outside_inv)
            end
            return
        end
    end
    local outside_contents = outside_empty and EMPTY or get_contents_by_quality(outside)
    local inside_contents = inside_empty and EMPTY or get_contents_by_quality(inside)

    for item, by_quality in pairs(outside_contents) do
        local inside_by_quality = inside_contents[item]
        for quality, count in pairs(by_quality) do
            local count2 = (inside_by_quality and inside_by_quality[quality]) or 0
            if count2 > 0 then inside_by_quality[quality] = nil end -- already handled in outside order
            local diff = count - count2
            if diff > 1 then
                balance_items(item, quality, floor(diff / 2), outside_inv, inside_inv)
            elseif diff < -1 then
                balance_items(item, quality, floor(-diff / 2), inside_inv, outside_inv)
            end
        end
    end
    for item, by_quality in pairs(inside_contents) do
        for quality, count in pairs(by_quality) do
            if count > 1 then balance_items(item, quality, floor(count / 2), inside_inv, outside_inv) end
        end
    end
end

local function move_items(from_inv, to_inv, native_transfer)
    if from_inv.is_empty() or to_inv.is_full() then return end
    local checked_full = true -- already checked; unchanged after a failed insertion
    for i = 1, #from_inv do
        local stack = from_inv[i]
        if stack.valid_for_read then
            local count = stack.count
            local amount_moved
            if native_transfer then
                -- Retain source-slot order when only some items fit.
                amount_moved = to_inv.transfer_from_stack(stack)
            else
                -- Linked terminals may alias one inventory: native transfer forbids that.
                amount_moved = to_inv.insert(stack)
                if amount_moved > 0 then stack.count = count - amount_moved end
            end
            if amount_moved > 0 then checked_full = false end
            -- Stop when a successful transfer filled the destination, but do not rescan its slots
            -- after every success or repeatedly for item/filter mismatches while it still has room.
            if amount_moved < count and not checked_full then
                if to_inv.is_full() then return end
                checked_full = true
            end
        end
    end
end

Chest.tick = function(conn)
    local outside = conn.outside
    local inside = conn.inside
    if outside.valid and inside.valid then
        if is_same_inventory(outside, inside) then return conn._settings.delay or DEFAULT_DELAY end
        local outside_inv = outside.get_inventory(defines.inventory.chest)
        local inside_inv = inside.get_inventory(defines.inventory.chest)
        if not (outside_inv and inside_inv) then return false end
        local mode = conn._settings.mode or 0
        if mode == 0 then
            balance_chests(outside_inv, inside_inv)
        else
            local native_transfer = outside.type ~= "linked-container" and inside.type ~= "linked-container"
            if mode == 1 then
                move_items(outside_inv, inside_inv, native_transfer)
            else
                move_items(inside_inv, outside_inv, native_transfer)
            end
        end
        return conn._settings.delay or DEFAULT_DELAY
    else
        return false
    end
end

Chest.destroy = function(conn)
end

return Chest
