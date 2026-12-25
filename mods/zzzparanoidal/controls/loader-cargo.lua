-- The belt belongs to the native loader. Only a removal or replacement may
-- take custody of its stacks. Do not retain LuaTransportLine or stack views.
local M = {}
local locale = "paranoidal-loader-message."

local function anchor(at)
    return {surface = at.surface, position = at.position, force = at.force}
end

local function debit(stack, count)
    if not stack.valid_for_read then return end
    if count >= stack.count then stack.clear()
    elseif count > 0 then stack.count = stack.count - count end
end

local function spill(stack, at)
    if not (at.surface.valid and at.force.valid) then return end
    local name, quality = stack.name, stack.quality.name
    local entities = at.surface.spill_item_stack {
        position = at.position, stack = stack, force = at.force, enable_looted = true,
        allow_belts = false, drop_full_stack = true,
    }
    local count = 0
    for _, entity in pairs(entities or {}) do
        local item = entity.valid and entity.stack
        if item and item.valid_for_read and item.name == name and item.quality.name == quality then
            count = count + item.count
        end
    end
    debit(stack, count)
end

local function notice(page)
    if not page.surface.valid then return {locale .. "cargo-held"} end
    local p = page.position
    return {"", {locale .. "cargo-held"}, " [gps=", p.x, ",", p.y, ",", page.surface.name, "]"}
end

local function finish(buffer, at)
    if buffer.is_empty() then buffer.destroy(); return end
    -- An occupied platform or a blocked spill must not destroy the only copy.
    local pages = storage.pd_loader_cargo or {}
    storage.pd_loader_cargo = pages
    local page = anchor(at)
    page.inventory = buffer
    pages[#pages + 1] = page
    if page.force.valid then page.force.print(notice(page)) end
end

local function detach(line, details, remember_positions)
    local buffer = game.create_inventory(#details)
    local positions = remember_positions and {} or nil
    for j, entry in ipairs(details) do
        if not buffer[j].set_stack(entry.stack) then
            buffer.destroy()
            return nil
        end
        if positions then positions[j] = entry.position end
    end
    line.clear()
    return buffer, positions
end

-- A script destroy discards the belt just like destroying an ordinary belt.
function M.release(machine, inventory, discard)
    for i = 1, machine.get_max_transport_line_index() do
        local line = machine.get_transport_line(i)
        if discard then
            line.clear()
        else
            local details = line.get_detailed_contents()
            if #details > 0 then
                local buffer = detach(line, details, false)
                if not buffer then
                    -- This line is still the authoritative copy. Do not retire
                    -- its worker; earlier lines have already been cleared.
                    log("Paranoidal loader: could not detach mined cargo on line " .. i)
                    return false
                else
                    for j = 1, #buffer do
                        local stack = buffer[j]
                        if stack.valid_for_read and inventory and inventory.valid then debit(stack, inventory.insert(stack)) end
                        if stack.valid_for_read then spill(stack, machine) end
                    end
                    finish(buffer, machine)
                end
            end
        end
    end
    return true
end

local function insert(line, stack, position)
    local ok, inserted = pcall(line.insert_at, position, stack, stack.count)
    if not (ok and inserted) then ok, inserted = pcall(line.insert_at_back, stack, stack.count) end
    -- Both transport-line insertion methods return a boolean in 2.1.
    if ok and inserted then stack.clear() end
end

function M.put(machine, lines, at)
    for i, saved in pairs(lines or {}) do
        local line = machine and machine.valid and i <= machine.get_max_transport_line_index() and machine.get_transport_line(i)
        local buffer = saved.buffer
        if buffer and buffer.valid then
            -- Transfer the page out of pending state before any notification.
            saved.buffer = nil
            for j = 1, #buffer do
                local stack = buffer[j]
                if line and stack.valid_for_read then insert(line, stack, saved.positions and saved.positions[j] or 0) end
                if stack.valid_for_read then spill(stack, at) end
            end
            finish(buffer, at)
        end
    end
end

function M.take(machine)
    local lines = {}
    for i = 1, machine.get_max_transport_line_index() do
        local line = machine.get_transport_line(i)
        local details = line.get_detailed_contents()
        if #details > 0 then
            local buffer, positions = detach(line, details, true)
            if not buffer then
                M.put(machine, lines, machine)
                return nil
            end
            lines[i] = {buffer = buffer, positions = positions}
        end
    end
    return lines
end

-- A deliberate, local retry of a single page. It never gives items to the
-- caller, relocates them to a different surface or touches an active belt.
local function recover(e)
    local player = e.player_index and game.get_player(e.player_index)
    if not player then return end
    local actor = player.character
    local group = player.permission_group or game.permissions.get_group(0)
    if player.controller_type ~= defines.controllers.character or not (actor and actor.valid and actor.force == player.force)
        or not group or not group.allows_action(defines.input_action.build) then
        player.print({locale .. "cargo-character"}); return
    end
    local pages, p = storage.pd_loader_cargo, actor.position
    for i, page in ipairs(pages or {}) do
        if page.force == actor.force and page.surface == actor.surface and page.inventory.valid
            and (p.x - page.position.x)^2 + (p.y - page.position.y)^2 <= 144 then
            local buffer = page.inventory
            for j = 1, #buffer do
                local stack = buffer[j]
                if stack.valid_for_read then spill(stack, page) end
            end
            if buffer.is_empty() then
                buffer.destroy()
                table.remove(pages, i)
                if not pages[1] then storage.pd_loader_cargo = nil end
                player.print({locale .. "cargo-released"})
            else
                if i < #pages then table.remove(pages, i); pages[#pages + 1] = page end
                player.print(notice(page))
            end
            return
        end
    end
    player.print({locale .. "cargo-none"})
end

function M.merge_force(event)
    local target = event.destination
    if not (target and target.valid) then return end
    for _, page in ipairs(storage.pd_loader_cargo or {}) do
        if page.force == event.source then page.force = target end
    end
end
commands.add_command("pd-loader-recover", {locale .. "cargo-help"}, recover)
return M
