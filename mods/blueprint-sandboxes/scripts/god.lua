-- Custom Extensions to the God-Controller
local God = {}

God.preventEntitiesByType = {
    ["lab"] = true,
}

God.onBuiltEntityFilters = {
    { filter = "type", type = "tile-ghost" },
    { filter = "type", type = "entity-ghost" },
    { filter = "type", type = "item-request-proxy" },
}

for type, _ in pairs(God.preventEntitiesByType) do
    table.insert(God.onBuiltEntityFilters, { filter = "type", type = type })
end

-- Paranoidal: a teleporter in a Sandbox links the Sandbox with the real surfaces (free items).
God.preventEntitiesByName = {
    ["teleporter"] = true,
}

for name, _ in pairs(God.preventEntitiesByName) do
    if prototypes.entity[name] then
        table.insert(God.onBuiltEntityFilters, { filter = "name", name = name })
    end
end

-- TODO: Perhaps this can be determined by flags?
God.skipHandlingEntities = {
    ["logistic-train-stop-input"] = true,
    ["logistic-train-stop-output"] = true,
    ["tl-dummy-entity"] = true,
    ["si-in-world-drop-entity"] = true,
    ["si-in-world-pickup-entity"] = true,
}

-- A queued entity may have moved, including inside a factory whose exit moved.
-- A name prefix by itself is not authority to change a real surface.
local function inLab(entity)
    if not (entity and entity.valid) then return false end
    local surface = entity.surface
    local data = storage.labSurfaces[surface.name]
    if not data and Factorissimo.enabled() then
        local outside = Factorissimo.GetOutsideSurfaceForFactory(surface, entity.position)
        data = outside and outside.valid and storage.labSurfaces[outside.name]
    end
    if data and not data.retired and entity.valid and entity.surface == surface then return data end
end

local function stillOwned(entity, owner, epoch, surface, force)
    return entity.valid and entity.surface == surface and entity.force == force
        and owner.orderEpoch == epoch and inLab(entity) == owner
end

-- Both demolition and the selection eraser must offer the original inventories
-- to Factorissimo before touching the entity or its transport lines.
function God.PrepareRemoval(entity, owner)
    if not entity.valid or entity.type == "character" or entity.type == "character-corpse"
            or not entity.can_be_destroyed() then return false end
    owner = owner or inLab(entity)
    if not owner then return false end
    local interface = remote.interfaces[Factorissimo.name]
    if not interface then return true end
    -- Match lab reset: a partial provider cannot clear the carrier's inventories safely.
    if not interface.prepare_sandbox_removal then return false end
    local surface, force, epoch, pos = entity.surface, entity.force, owner.orderEpoch, entity.position
    local ready = remote.call(Factorissimo.name, "prepare_sandbox_removal", surface, entity)
    if not ready or not stillOwned(entity, owner, epoch, surface, force) then return false end
    local now = entity.position
    return now.x == pos.x and now.y == pos.y
end

function God.Destroy(entity, owner)
    if entity.valid and entity.to_be_deconstructed() then
        local surface, originalForce, epoch = entity.surface, entity.force, owner.orderEpoch
        if not God.PrepareRemoval(entity, owner) then
            if not stillOwned(entity, owner, epoch, surface, originalForce) or not entity.to_be_deconstructed() then return end
            -- A ground stack can be neutral; cancel for the ordering force.
            for _, force in pairs(game.forces) do
                if entity.is_registered_for_deconstruction(force) then
                    entity.cancel_deconstruction(force)
                    break
                end
            end
            return
        end

        -- The preparation hook may move the factory exit or cancel the order.
        if not entity.to_be_deconstructed() then return end
        -- If the Entity has Transport Lines, also delete any Items on it
        if entity.prototype.belt_speed ~= nil then
            for i = 1, entity.get_max_transport_line_index() do
                entity.get_transport_line(i).clear()
            end
        end

        -- If the Entity represents a Hidden Tile underneath
        if entity.type == "deconstructible-tile-proxy" then
            local hiddenTile = entity.surface.get_hidden_tile(entity.position)
            if hiddenTile then entity.surface.set_tiles{{name = hiddenTile, position = entity.position}} end
        end

        if entity.valid then entity.destroy({ raise_destroy = true }) end
    end
end

local function matches_stack(stack, id)
    return stack.valid_for_read and stack.name == id.name and stack.quality.name == (id.quality or "normal")
end

local function apply_slot(target, id, position, removing)
    local inventory = target.get_inventory(position.inventory)
    if not inventory or not inventory.valid or inventory.index ~= position.inventory or position.stack >= #inventory then
        return 0
    end
    local stack = inventory[position.stack + 1]
    local count = position.count or 1
    if stack.valid_for_read then
        if not matches_stack(stack, id) then return 0 end
        local before = stack.count
        if removing then
            stack.count = math.max(0, before - count)
            return before - (stack.valid_for_read and stack.count or 0)
        end
        local requested = math.min(count, stack.prototype.stack_size - before)
        if requested <= 0 then return 0 end
        stack.count = before + requested
        return stack.count - before
    end
    if removing then return 0 end
    local item = prototypes.item[id.name]
    if not item or count <= 0 then return 0 end
    local wanted = {name = id.name, quality = id.quality, count = math.min(count, item.stack_size)}
    if stack.can_set_stack(wanted) and stack.set_stack(wanted) and matches_stack(stack, id) then
        return stack.count
    end
    return 0
end

-- A grid request is a quantity, not an instruction to choose a new position.
-- Only revive existing equipment ghosts of the requested type and quality.
-- Grid removals have no slot address; leave them to the normal removal order.
local function fill_equipment(target, plan, count)
    local item = prototypes.item[plan.id.name]
    local equipment = item and item.place_as_equipment_result
    local grid = equipment and target.grid
    if not (grid and grid.valid) then return count end
    local quality = plan.id.quality or "normal"
    for _, ghost in ipairs(grid.equipment) do
        if not (target.valid and grid.valid) then break end
        if ghost.valid and ghost.type == "equipment-ghost" and ghost.ghost_name == equipment.name
                and ghost.quality.name == quality then
            local installed = grid.revive(ghost)
            if installed and installed.valid and installed.name == equipment.name and installed.quality.name == quality then
                count = count - 1
                if count == 0 then break end
            end
        end
    end
    return count
end

local function apply_plan(target, plans, removing)
    local remainder, changed = {}, false
    for _, plan in ipairs(plans) do
        local pending = {}
        for _, position in ipairs(plan.items.in_inventory or {}) do
            local accepted = apply_slot(target, plan.id, position, removing)
            local left = (position.count or 1) - accepted
            changed = changed or accepted > 0
            if left > 0 then
                pending[#pending + 1] = { inventory = position.inventory, stack = position.stack, count = left }
            end
        end
        local grid_count = plan.items.grid_count or 0
        if grid_count > 0 and not removing then
            grid_count = fill_equipment(target, plan, grid_count)
            if not target.valid then return end
            changed = changed or grid_count ~= plan.items.grid_count
        end
        if #pending > 0 or grid_count > 0 then
            remainder[#remainder + 1] = { id = plan.id, items = {
                in_inventory = #pending > 0 and pending or nil, grid_count = grid_count > 0 and grid_count or nil,
            } }
        end
    end
    return remainder, changed
end

-- Acknowledge only what happened; refused slots and unmatched grid requests remain on the proxy.
---@param entity LuaEntity
function God.InsertRequests(entity, owner)
    if not entity.valid or entity.type ~= "item-request-proxy" then return end
    local target = entity.proxy_target
    if not owner or inLab(entity) ~= owner or not target or inLab(target) ~= owner then return end
    local surface, force = entity.surface, entity.force
    local function attached()
        return entity.valid and target.valid and entity.proxy_target == target
            and target.surface == surface and entity.surface == surface and target.force == force and entity.force == force
            and not target.to_be_deconstructed() and not owner.retired
    end
    if not attached() then return end
    local removals, removed = apply_plan(target, entity.removal_plan, true)
    if not attached() then return end
    local inserts, inserted = apply_plan(target, entity.insert_plan, false)
    if not inserts or not attached() then return end
    if #removals == 0 and #inserts == 0 then
        entity.destroy()
    else
        if removed then entity.removal_plan = removals end
        if inserted and attached() then entity.insert_plan = inserts end
    end
end

-- Immediately Revive a Ghost Entity
---@param entity LuaEntity
function God.Create(entity, owner)
    if not entity.valid then return end
    local kind = entity.type
    if kind == "item-request-proxy" then return God.InsertRequests(entity, owner) end
    if kind ~= "tile-ghost" and kind ~= "entity-ghost" then return end
    local surface, force, epoch = entity.surface, entity.force, owner.orderEpoch
    -- The second return is not a success flag for tiles. Both kinds return nil
    -- as their first result on failure. Raised events can remove the request.
    local items, revived, request = entity.silent_revive{raise_revive = true}
    if revived and request and request.valid and request.proxy_target == revived
            and stillOwned(revived, owner, epoch, surface, force) then God.InsertRequests(request, owner) end
    if not items and stillOwned(entity, owner, epoch, surface, force) then
        Queue.Push(storage.asyncCreateQueue, entity, owner)
        return true -- a retry consumed a slot without completing the request
    end
end

-- Immediately turn one Entity into another
---@param entity LuaEntity
function God.Upgrade(entity, owner)
    if entity.valid
            and entity.to_be_upgraded()
    then
        local targetEntity, targetQuality = entity.get_upgrade_target()
        if not targetEntity then return end
        -- Reject before fast replacement: deleting the forbidden *new* entity
        -- in the built handler would also consume the original building.
        if God.preventEntitiesByType[targetEntity.type] or God.preventEntitiesByName[targetEntity.name] then
            entity.cancel_upgrade(entity.force)
            return
        end

        local options = {
            name = targetEntity.name,
            position = entity.position,
            direction = entity.direction,
            quality = targetQuality or entity.quality,
            force = entity.force,
            fast_replace = true,
            spill = false,
            raise_built = true,
        }

        -- Otherwise it fails to place "output" sides (it defaults to "input")
        if entity.type == "underground-belt" then
            options.type = entity.belt_to_ground_type
        end

        local surface, epoch = entity.surface, owner.orderEpoch
        local result = surface.create_entity(options)
        if result == nil and stillOwned(entity, owner, epoch, surface, options.force) and entity.to_be_upgraded() then
            local current, quality = entity.get_upgrade_target()
            if current == targetEntity and quality == targetQuality then
                log("Upgrade Failed, Cancelling: " .. entity.name)
                entity.cancel_upgrade(options.force)
            end
        end
    end
end

-- Ensure the God's Inventory is kept in-sync
---@param event EventData.on_player_main_inventory_changed
function God.OnInventoryChanged(event)
    local index = event.player_index
    local playerData = storage.players[index]
    if not playerData or Sandbox.IsRestoringInventory(index) then return end
    local nonIsolated = Isolation.IsNone()
    if nonIsolated and not playerData.inventoryReturn then return end
    local player = game.players[index]
    if not player then return end
    if playerData.inventoryReturn then Sandbox.ReturnPendingInventory(player) end
    if not nonIsolated and playerData.insideSandbox and not playerData.pendingControllerReturn
            and Sandbox.IsPlayerInsideSandbox(player) and Inventory.ShouldPersist(player.controller_type) then
        Inventory.Prune(player)
        playerData.sandboxInventory = Inventory.Persist(
                player.get_main_inventory(),
                playerData.sandboxInventory
        )
    end
end

-- Ensure newly-crafted Items are put into the Cursor for use
---@param event EventData.on_player_crafted_item
function God.OnPlayerCraftedItem(event)
    local player = game.players[event.player_index]
    if Sandbox.IsPlayerInsideSandbox(player)
            and Controllers.IsGod(player)
            and Isolation.IsFull()
            and player.cursor_stack
            and player.cursor_stack.valid
            and player.is_cursor_empty()
            and event.item_stack.valid
            and event.item_stack.valid_for_read
            and event.recipe.valid
            and (
            #event.recipe.products == 1
                    or (
                    event.recipe.prototype.main_product
                            and event.recipe.prototype.main_product.name == event.item_stack.name
            )
    )
            and player.mod_settings[Settings.craftToCursor].value
    then
        local stack_size = event.item_stack.prototype.stack_size
        if player.cursor_stack.transfer_stack(event.item_stack) then
            player.cursor_stack.count = stack_size
        end
    end
end

---@param entity LuaEntity
function God.AsyncWrapper(setting, queue, handler, entity, owner)
    if settings.global[setting].value ~= 0 then
        Queue.Push(queue, entity, owner)
    elseif not Queue.Contains(queue, entity, owner) then
        handler(entity, owner)
    end
end

---@param entity LuaEntity
function God.ShouldHandleEntity(entity, expected)
    local owner = inLab(entity)
    if not owner or (expected and expected ~= owner) then return false end

    local isEntityGhost = entity.type == "entity-ghost"
    if God.preventEntitiesByType[entity.type] or (isEntityGhost and God.preventEntitiesByType[entity.ghost_type])
            or God.preventEntitiesByName[entity.name] or (isEntityGhost and God.preventEntitiesByName[entity.ghost_name]) then
        local player = entity.last_user --[[@as LuaPlayer | nil]]
        if player then
            player.create_local_flying_text({
                text = {"messages.cannot-build-in-sandbox"},
                position = player.position,
            })
        end
        entity.destroy({ raise_destroy = true })
        return false
    end

    if not settings.global[Settings.godBuilding].value then
        return false
    end

    local name = entity.name
    if isEntityGhost then name = entity.ghost_name end

    if God.skipHandlingEntities[name] then
        return false
    end

    return owner
end

function God.OnMarkedForDeconstruct(event)
    local owner = God.ShouldHandleEntity(event.entity)
    if owner then
        God.AsyncWrapper(Settings.godAsyncDeleteRequestsPerTick, storage.asyncDestroyQueue, God.Destroy, event.entity, owner)
    end
end

function God.OnMarkedForUpgrade(event)
    local owner = God.ShouldHandleEntity(event.entity)
    if owner then
        God.AsyncWrapper(Settings.godAsyncUpgradeRequestsPerTick, storage.asyncUpgradeQueue, God.Upgrade, event.entity, owner)
    end
end

-- Ensure new Ghosts are handled
function God.OnBuiltEntity(event)
    -- on_entity_cloned filters the source but the clone is the new object.
    local entity = event.destination or event.entity
    local owner = God.ShouldHandleEntity(entity)
    if not owner then return end
    if entity.type == "entity-ghost" or entity.type == "tile-ghost" or entity.type == "item-request-proxy" then
        God.AsyncWrapper(Settings.godAsyncCreateRequestsPerTick, storage.asyncCreateQueue, God.Create, entity, owner)
    end
end

-- Eventless proxies and superforced ghosts need discovery. A permanently
-- blocked first page must not hide every later request. Subdivide only a
-- saturated query, processing one window per category and interval.
local radius, page = 32 * 6, 100
local createTypes = {"tile-ghost", "entity-ghost", "item-request-proxy"}
local function discover(player, session, kind, setting, queue, handler)
    local surface, force, p = player.surface, player.force, player.position
    local scan = session[kind]
    if scan and (scan.surface ~= surface or scan.force ~= force
            or math.abs(scan.x - p.x) >= 32 or math.abs(scan.y - p.y) >= 32) then
        session[kind], scan = nil, nil
    end
    local window = scan and table.remove(scan)
    local filter = {force = force, limit = page, to_be_deconstructed = handler == God.Destroy,
        to_be_upgraded = handler == God.Upgrade, type = handler == God.Create and createTypes or nil}
    if window then
        filter.area = {{window.x, window.y}, {window.x + window.size, window.y + window.size}}
    else
        filter.position, filter.radius = p, radius
    end
    local results = surface.find_entities_filtered(filter)
    if #results == page then
        if not window then
            window = {x = p.x - radius, y = p.y - radius, size = 2 * radius}
            scan = {surface = surface, force = force, x = p.x, y = p.y}
            session[kind] = scan
        end
        if window.size > 1 then
            local half = window.size / 2
            for dy = 1, 0, -1 do
                for dx = 1, 0, -1 do
                    scan[#scan + 1] = {x = window.x + dx * half, y = window.y + dy * half, size = half}
                end
            end
        end
    end
    if scan and #scan == 0 then session[kind] = nil end
    for _, entity in ipairs(results) do
        if not player.valid or not surface.valid or not force.valid or player.surface ~= surface or player.force ~= force then return end
        if entity.valid and entity.force == force and entity.surface == surface then
            local pos = entity.position
            if (not filter.area or ((pos.x - p.x)^2 + (pos.y - p.y)^2 <= radius^2
                    and pos.x >= window.x and pos.x < window.x + window.size
                    and pos.y >= window.y and pos.y < window.y + window.size)) then
                local owner = God.ShouldHandleEntity(entity)
                if owner then God.AsyncWrapper(setting, queue, handler, entity, owner) end
            end
        end
    end
end

function God.QueueUnhandledEntities(player, deleteRequests, upgradeRequests, createRequests)
    local session = storage.players[player.index]
    if not session then return end
    local surface, force = player.surface, player.force
    if deleteRequests > 0 then
        discover(player, session, "deleteScan", Settings.godAsyncDeleteRequestsPerTick, storage.asyncDestroyQueue, God.Destroy)
    end
    if not player.valid or player.surface ~= surface or player.force ~= force then return end
    if upgradeRequests > 0 then
        discover(player, session, "upgradeScan", Settings.godAsyncUpgradeRequestsPerTick, storage.asyncUpgradeQueue, God.Upgrade)
    end
    if not player.valid or player.surface ~= surface or player.force ~= force then return end
    if createRequests > 0 then
        discover(player, session, "createScan", Settings.godAsyncCreateRequestsPerTick, storage.asyncCreateQueue, God.Create)
    end
end

---@param deleteRequests number
---@param upgradeRequests number
---@param createRequests number
function God.QueueUnhandledEntitiesInOccupiedSandboxes(deleteRequests, upgradeRequests, createRequests)
    for _, player in pairs(game.connected_players) do
        local session = storage.players[player.index]
        if Lab.Registered(player.surface) or (session and session.insideSandbox
                and Factorissimo.IsFactoryInsideSandbox(player.surface, player.position)) then
            God.QueueUnhandledEntities(player, deleteRequests, upgradeRequests, createRequests)
        end
    end
end

-- A refused ghost goes to the tail for a later interval, not straight back
-- into the remaining budget of this one. Invalid references also consume a slot.
local function process(queue, setting, handler)
    local configured = settings.global[setting].value
    local budget = math.max(configured, 1)
    local count = math.min(Queue.Size(queue), budget)
    local retry = false
    for _ = 1, count do
        local entity, expected = Queue.Pop(queue)
        local owner = God.ShouldHandleEntity(entity, expected)
        if owner and handler(entity, owner) then retry = true end
    end
    -- Even a full queue of obstructed ghosts must leave a discovery opportunity
    -- for script-created ghosts and proxies. Discovery queues, never builds,
    -- when the configured budget is positive.
    if retry and configured > 0 and count == budget and game.tick >= (queue.discoverAfter or 0) then
        queue.discoverAfter = game.tick + RemoteView.chartAllSandboxesTick
        return 1
    end
    -- Zero means immediate processing of newly discovered work. One blocked
    -- queued retry must not turn off discovery for every player forever.
    return configured == 0 and 1 or budget - count
end

function God.HandleAllSandboxRequests()
    if not settings.global[Settings.godBuilding].value then return end
    local deletions = process(storage.asyncDestroyQueue, Settings.godAsyncDeleteRequestsPerTick, God.Destroy)
    local upgrades = process(storage.asyncUpgradeQueue, Settings.godAsyncUpgradeRequestsPerTick, God.Upgrade)
    local creations = process(storage.asyncCreateQueue, Settings.godAsyncCreateRequestsPerTick, God.Create)
    if deletions + upgrades + creations > 0 then
        God.QueueUnhandledEntitiesInOccupiedSandboxes(deletions, upgrades, creations)
    end
end

return God
