local util = {}

util.min = math.min
util.max = math.max
util.floor = math.floor
util.abs = math.abs
util.sqrt = math.sqrt
util.sin = math.sin
util.cos = math.cos
util.atan = math.atan
util.pi = math.pi
util.remove = table.remove
util.insert = table.insert
util.str_gsub = string.gsub

function util.send_message(text)
    for _, player in pairs(game.players) do
        player.print(text)
    end
end

function util.remove_from_table(list, item)
    local index = 0
    for _,_item in ipairs(list) do
        if item == _item then
            index = _
            break
        end
    end
    if index > 0 then
        util.remove(list, index)
    end
end

-- These legacy helpers COPY state; the replacement owner decides when it is
-- safe to release the source. Never erase a live destination fuel charge.
local function copy_charge(from, to)
    if not (from and to) or from == to or to.currently_burning then return false end
    local fuel = from.currently_burning
    if not fuel then return false end
    local allowed = to.fuel_categories
    for _, category in ipairs(fuel.name.fuel_categories or {}) do
        if allowed[category] then
            to.currently_burning = {name = fuel.name.name, quality = fuel.quality.name}
            to.remaining_burning_fuel = from.remaining_burning_fuel
            return true
        end
    end
    return false
end
function util.transfer_burner(entity_a, entity_b)
    if not (entity_a and entity_a.valid and entity_b and entity_b.valid) then return false end
    return copy_charge(entity_a.burner, entity_b.burner)
end

function util.transfer_inventory (entity_a, entity_b, inventory_type)
    if not (entity_a and entity_a.valid and entity_b and entity_b.valid) then return 0 end
    local inv_a = entity_a.get_inventory(inventory_type)
    local inv_b = entity_b.get_inventory(inventory_type)
    local inserted = 0
    if inv_a and inv_b and inv_a ~= inv_b then
        -- Copy entire stack identities, not the aggregated name/quality/count summary.
        -- The source remains intact even when the destination accepts only part.
        for i = 1, #inv_a do
            local stack = inv_a[i]
            if stack.valid_for_read then
                inserted = inserted + inv_b.insert(stack)
            end
        end
    end
    return inserted
end

function util.transfer_inventory_filters (entity_a, entity_b, inventory_type)
    if not (entity_a and entity_a.valid and entity_b and entity_b.valid) then return end
    local inv_a = entity_a.get_inventory(inventory_type)
    local inv_b = entity_b.get_inventory(inventory_type)
    if inv_a and inv_b and inv_a ~= inv_b and inv_a.supports_filters() and inv_b.supports_filters() then
        for i = 1, util.min(#inv_a, #inv_b) do
            local filter = inv_a.get_filter(i)
            if filter then
                inv_b.set_filter(i, filter)
            end
        end
    end
end

local function copy_slots(from, to)
    if not from or from.is_empty() then return true end
    if not to or #to < #from then return false end
    for i = 1, #from do
        if from[i].valid_for_read and not to[i].set_stack(from[i]) then return false end
    end
    return true
end
local function copy_equipment(from, to)
    if from.type == "equipment-ghost" then return true end
    local burner = from.burner
    if burner then
        local target = to.burner
        if not target or not copy_slots(burner.inventory, target.inventory)
            or not copy_slots(burner.burnt_result_inventory, target.burnt_result_inventory)
            or (burner.currently_burning and not copy_charge(burner, target)) then return false end
        target.heat = burner.heat
    end
    if from.type == "electric-energy-interface-equipment" then
        to.electric_buffer_size = from.electric_buffer_size
        to.power_production, to.power_usage = from.power_production, from.power_usage
    end
    if from.max_shield > 0 then to.shield = from.shield end
    if from.energy > 0 then to.energy = from.energy end
    return true
end
function util.transfer_equipment_grid(entity_a, entity_b)
    if not (entity_a and entity_a.valid and entity_b and entity_b.valid) then return 0, false end
    local grid_a, grid_b = entity_a.grid, entity_b.grid
    if not (grid_a and grid_b) or grid_a == grid_b then return 0, false end
    local equipment, copied = grid_a.equipment, 0
    for _, item in ipairs(equipment) do
        local ghost = item.type == "equipment-ghost"
        local pos, shape = item.position, item.shape
        if pos.x + shape.width <= grid_b.width and pos.y + shape.height <= grid_b.height then
            local placed = grid_b.put{name = ghost and item.ghost_name or item.name, ghost = ghost,
                quality = item.quality.name, position = pos}
            if placed then
                local ok, complete = pcall(copy_equipment, item, placed)
                if ok and complete and not ghost and item.to_be_removed then
                    -- Unlike take, order_removal takes a LuaEquipment directly.
                    complete = grid_b.order_removal(placed)
                end
                if ok and complete then
                    copied = copied + 1
                else
                    if placed.valid then grid_b.take{equipment = placed} end
                    if not ok then error(complete, 0) end
                end
            end
        end
    end
    return copied, copied == #equipment
end

function util.position_to_tile(position)
    return {x = math.floor(position.x), y = math.floor(position.y)}
end
function util.tile_to_position(tile_position)
    return {x = tile_position.x+0.5, y = tile_position.y+0.5}
end

function util.position_to_xy_string(position)
    return util.xy_to_string(position.x, position.y)
end

function util.xy_to_string(x, y)
    return util.floor(x) .. "_" .. util.floor(y)
end

function util.lerp_angles(a, b, alpha)
    local da = b - a

    if da < -0.5 then
        da = da + 1
    elseif da > 0.5 then
        da = da - 1
    end
    local na = a + da * alpha
    if na < 0 then
        na = na + 1
    elseif na > 1 then
        na = na - 1
    end
    return na
end

function util.array_to_vector(array)
    return {x = array[1], y = array[2]}
end

function util.vectors_delta(a, b)
    return {x = b.x - a.x, y = b.y - a.y}
end

function util.vectors_delta_length(a, b)
    return util.vector_length_xy(b.x - a.x, b.y - a.y)
end

function util.vector_length(a)
    return util.sqrt(a.x * a.x + a.y * a.y)
end

function util.vector_length_xy(x, y)
    return util.sqrt(x * x + y * y)
end

function util.vector_dot(a, b)
    return a.x * b.x + a.y * b.y
end

function util.vector_dot_projection(a, b)
    local n = util.vector_normalise(a)
    local d = util.vector_dot(n, b)
    return {x = n.x * d, y = n.y * d}
end

function util.vector_normalise(a)
    local length = util.vector_length(a)
    if length == 0 then return {x = 0, y = 0} end
    return {x = a.x/length, y = a.y/length}
end

function util.orientation_from_to(a, b)
    return util.vector_to_orientation_xy(b.x - a.x, b.y - a.y)
end

function util.orientation_to_vector(orientation, length)
    return {x = length * util.sin(orientation * 2 * util.pi), y = -length * util.cos(orientation * 2 * util.pi)}
end

function util.vectors_add(a, b)
    return {x = a.x + b.x, y = a.y + b.y}
end

function util.lerp_vectors(a, b, alpha)
    return {x = a.x + (b.x - a.x) * alpha, y = a.y + (b.y - a.y) * alpha}
end

function util.move_to(a, b, max_distance, eliptical)
    -- move rfom a to b with max_distance.
    -- if eliptical, reduce y change (i.e. turret muzzle flash offset)
    local eliptical_scale = 0.9
    local delta = util.vectors_delta(a, b)
    if eliptical then
        delta.y = delta.y / eliptical_scale
    end
    local length = util.vector_length(delta)
    if (length > max_distance) then
        local partial = max_distance / length
        delta = {x = delta.x * partial, y = delta.y * partial}
    end
    if eliptical then
        delta.y = delta.y * eliptical_scale
    end
    return {x = a.x + delta.x, y = a.y + delta.y}
end

function util.vector_to_orientation(v)
    return util.vector_to_orientation_xy(v.x, v.y)
end

function util.vector_to_orientation_xy(x, y)
    if x == 0 then
        if y > 0 then
            return 0.5
        else
            return 0
        end
    elseif y == 0 then
        if x < 0 then
            return 0.75
        else
            return 0.25
        end
    else
        if y < 0 then
            if x > 0 then
                return util.atan(x / -y) / util.pi / 2
            else
                return 1 + util.atan(x / -y) / util.pi / 2
            end
        else
            return 0.5 + util.atan(x / -y) / util.pi / 2
        end
    end
end

function util.direction_to_orientation(direction)
    -- Factorio 2.1 also supplies the eight half-winds between these axes.
    if type(direction) ~= "number" or direction < 0 or direction >= 16 then return 0 end
    return direction / 16
end

function util.signal_to_string(signal)
    return (signal.type or "item") .. "__" .. signal.name
end

function util.signal_container_add(container, signal, count)
    if not (signal and signal.name) then return end
    local kind = signal.type or "item"
    local group = container[kind] or {}
    container[kind] = group
    local row = group[signal.name]
    if row then row.count = row.count + count
    else group[signal.name] = {signal = signal, count = count} end
end

function util.signal_container_add_inventory(container, entity, inventory)
    local inv = entity.get_inventory(inventory)
    if inv then
        -- This legacy signal container aggregates by signal name, irrespective of quality.
        for _, row in ipairs(inv.get_contents()) do
            util.signal_container_add(container, {type="item", name=row.name}, row.count)
        end
    end
end

function util.signal_container_get(container, signal)
    local group = signal and container[signal.type or "item"]
    if group then return group[signal.name] end
end

require("__aai-industry__.shared")(util)

function util.allow_productivity(recipe_name)
    local recipe = data and data.raw.recipe[recipe_name]
    if recipe then recipe.allow_productivity = true end
end

return util
