-- Refunds and overflow from a revive use the same persistent delivery path.
-- Storage layout is compatible with existing nano_refunds entries.
local events = require('scripts/events')
local payment = require('scripts/build-payment')
local M = {}
local delivering = false

local function valid_surface(surface, excluding)
    return surface and surface.valid and surface.index ~= excluding
end

local function fallback(debt, excluding)
    if valid_surface(debt.surface, excluding) and debt.position then return debt.surface, debt.position end
    local surface = game.surfaces[1]
    if not valid_surface(surface, excluding) then
        surface = nil
        for _, candidate in pairs(game.surfaces) do
            if valid_surface(candidate, excluding) and (not surface or candidate.index < surface.index) then surface = candidate end
        end
    end
    if surface then
        local force = debt.force
        return surface, force and force.valid and force.get_spawn_position(surface) or {x=0, y=0}
    end
end

local function deliver(debt, excluding)
    local item, box, owner = debt.item, debt.payment_box, debt.player
    if not box and (not prototypes.item[item.name] or (item.quality and not prototypes.quality[item.quality])) then return false end
    local surface, position
    if owner and owner.valid and valid_surface(owner.physical_surface, excluding) then
        surface, position = owner.physical_surface, owner.physical_position
        if box then
            if payment.to_player(box, owner) then return true end
        else
            local bag = owner.get_main_inventory()
            if bag then item.count = item.count - bag.insert(item) end
            if item.count <= 0 then return true end
        end
    else
        surface, position = fallback(debt, excluding)
    end
    if not (surface and position) then return false end
    if box then return payment.to_ground(box, surface, position) end
    local drops = surface.spill_item_stack{position=position, stack=item, enable_looted=true,
        allow_belts=false, drop_full_stack=true, use_start_position_on_failure=true}
    for _, drop in ipairs(drops) do
        local stack = drop.valid and drop.stack
        if stack and stack.valid_for_read and stack.name == item.name and stack.quality.name == (item.quality or 'normal') then
            item.count = math.max(0, item.count - stack.count)
        end
    end
    return item.count == 0
end

local function attempt(rows, index, excluding)
    if delivering then return end
    delivering = true
    local ok, done = pcall(deliver, rows[index], excluding)
    delivering = false
    if not ok then events.report_error(done); return end
    if done then
        table.remove(rows, index)
        if not rows[1] and storage.nano_refunds == rows then storage.nano_refunds = nil end
    end
end

function M.refund(data, surface_index, position, excluding)
    local item = data.item
    if not (item and item.name and item.count and item.count > 0) then return end
    if item.quality and type(item.quality) ~= 'string' then item.quality = item.quality.name end
    local owner = data.player
    local debt = {item=item, payment_box=data.payment_box, player=owner,
        force=data.force or (owner and owner.valid and owner.force or nil),
        surface=surface_index and game.surfaces[surface_index], position=position}
    local rows = storage.nano_refunds or {}
    storage.nano_refunds = rows
    rows[#rows+1] = debt
    data.item, data.payment_box = nil, nil
    attempt(rows, #rows, excluding)
end

function M.overflow(stacks, data)
    for _, stack in ipairs(stacks) do
        M.refund({item=stack, player=data.player, force=data.force}, data.surface_index, data.position)
    end
end

local function retry(event)
    local rows = storage.nano_refunds
    if not rows or delivering then return end
    for i = #rows, 1, -1 do
        local player = rows[i].player
        if not event.player_index or not (player and player.valid) or player.index == event.player_index then attempt(rows, i) end
    end
end

events.on({defines.events.on_player_joined_game, defines.events.on_player_respawned,
    defines.events.on_player_main_inventory_changed, defines.events.on_player_removed, 'on_configuration_changed'}, retry)
return M
