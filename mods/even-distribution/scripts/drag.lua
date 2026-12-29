local this = {}
local util, visuals, metatables = scripts.util, scripts.visuals, scripts.metatables
local protocache = require("scripts.protocache")
local itemstate = require("scripts.itemstate")
local config = require("config")
local wrap = scripts.helpers.on
local events = defines.events
-- A pre-mine attempt can leave the selected target in place.
local REMOVAL_EVENTS = {events.on_player_mined_entity, events.on_robot_mined_entity,
    events.on_space_platform_mined_entity, events.on_entity_died, events.script_raised_destroy}
local DRAG_SLOTS = {output=false}
local registered, nextDue
-- A selection baseline is useful only for the next native transfer in the
-- same tick. It never needs to survive a save or a different selection.
local selectedEvents = {}

local function unwrap(cache)
    return type(cache) == "table" and rawget(cache, "__on") or cache
end

local function sameContext(player, entity)
    return entity and entity.valid and entity.surface == player.physical_surface and entity.force == player.force
        and entity.operable and not entity.to_be_deconstructed()
end

local function vehicle(entity)
    return entity.type == "car" or entity.type == "spider-vehicle"
end

local function burnerAccepts(burner, prototype)
    local accepted = burner.fuel_categories
    for _, category in pairs(prototype.fuel_categories or {}) do
        if accepted[category] then return true end
    end
    return false
end

function this.isEntityEligible(entity, item, quality)
    local prototype = prototypes.item[item]
    if not prototype then return false end
    entity = wrap(entity)
    local id = {name=item, quality=quality or "normal"}
    if entity.can_insert(id) then return true end
    if entity.burner and burnerAccepts(entity.burner, prototype) then return true end
    if entity:is("crafting machine") and entity:recipe():hasIngredient(item) then return true end
    if entity.type == "furnace" and not entity.get_recipe() and entity:canSmelt(item) then return true end
    if entity.type == "rocket-silo" then return true end
    if entity.type == "lab" then
        local inv = entity:inventory("lab_input")
        if inv and inv.valid and (inv.can_insert(id) or inv.get_item_count(id) > 0) then return true end
    end
    if (entity.type == "ammo-turret" or entity.type == "artillery-turret" or entity.type == "artillery-wagon")
        and entity:supportsAmmo(prototype) then return true end
    if entity.type == "roboport" and (prototype.type == "repair-tool" or
        (prototype.place_result and prototype.place_result.max_payload_size ~= nil)) then return true end
    if prototype.type == "module" and (entity.prototype.module_inventory_size or 0) > 0 then return true end
    return not not entity:inventory("main")
end

function this.updateRegistration()
    nextDue = nil
    local active = storage.distrEvents ~= nil and next(storage.distrEvents) ~= nil
    if active == registered then return end
    registered = active
    script.on_event(events.on_tick, active and this.handleTick or nil)
    for _, event in ipairs(REMOVAL_EVENTS) do script.on_event(event, active and this.handleEntityRemoved or nil) end
end

function this.on_load()
    registered = nil
    this.updateRegistration()
end
this.on_init = this.on_load
this.on_configuration_changed = this.on_load

function this.resetCache(cache)
    cache.item, cache.quality, cache.selectedEvent, cache.applyTick = nil, nil, nil, nil
    cache.cursorStackCount, cache.itemCount, cache.half = nil, nil, false
    cache.body, cache.surface, cache.force = nil, nil, nil
    cache.entities = metatables.new("entityAsIndex")
    visuals.unmark(cache)
end

local function unschedule(index, cache)
    local tick = cache.applyTick
    local bucket = tick and storage.distrEvents[tick]
    if bucket and unwrap(bucket[index]) == cache then
        bucket[index] = nil
        if not next(bucket) then storage.distrEvents[tick] = nil end
    end
    cache.applyTick = nil
end

local function matchesOwner(player, cache)
    return not cache.surface or (cache.surface.valid and cache.surface == player.physical_surface
        and cache.force == player.force and cache.body == player.character)
end

local function apply(index, cache)
    local raw = game.get_player(index)
    if not util.isValidPlayer(raw) or not matchesOwner(raw, cache) or not itemstate.canRedistribute(cache.item, cache.quality) then return end
    local player = wrap(raw)
    if not player:setting("enableDragDistribute") then return end
    local targets, controls = metatables.new("entityAsIndex"), {player}
    for entity in util.epairs(cache.entities) do
        if sameContext(player, entity) and not wrap(entity):isIgnored(player)
            and this.isEntityEligible(entity, cache.item, cache.quality) then
            local wrapped = wrap(entity)
            targets[wrapped] = wrapped
            controls[#controls+1] = wrapped
        end
    end
    if #targets == 0 or not itemstate.canPool(cache.item, cache.quality, controls) then return end
    cache.entities = targets
    if player:setting("distributionMode") == "distribute" then this.distributeItems(player, cache)
    else this.balanceItems(player, cache, controls) end
end

function this.handleTick(event)
    local buckets, tick = storage.distrEvents, event.tick
    local due = buckets[tick]
    if not due and nextDue and tick < nextDue then return end
    if due then
        buckets[tick] = nil
        for index, value in pairs(due) do
            local cache = unwrap(value)
            if cache.applyTick == tick and unwrap(storage.cache[index]) == cache then
                apply(index, cache)
                if cache.applyTick == tick then this.resetCache(cache) end
            end
        end
    end
    local earliest
    for scheduled, bucket in pairs(buckets) do
        if scheduled < tick or not next(bucket) then
            for _, value in pairs(bucket) do
                local cache = unwrap(value)
                if cache.applyTick == scheduled then this.resetCache(cache) end
            end
            buckets[scheduled] = nil
        elseif not earliest or scheduled < earliest then earliest = scheduled end
    end
    this.updateRegistration()
    nextDue = earliest
end

local function available(player, cache)
    local useInv, useCar = player:setting("takeFromInventory"), player:setting("takeFromCar")
    local count = player:itemcount(cache.item, useInv, useCar, cache.quality)
    return cache.half and math.ceil(count / 2) or count, useInv, useCar
end

local function options(player, cache)
    local total, useInv, useCar = available(player, cache)
    return {inv=useInv, car=useCar, fuel=player:setting("dragUseFuelLimit"), ammo=player:setting("dragUseAmmoLimit"),
        replace=player:setting("replaceItems"), total=total}
end

local function insert(entity, player, cache, opt, amount)
    if not sameContext(player, entity) then return 0 end
    return entity:customInsert(player, cache.item, amount, opt.car, false, opt.replace, opt.fuel, opt.ammo,
        false, DRAG_SLOTS, cache.quality or "normal")
end

function this.distributeItems(player, cache)
    local item, quality, opt = cache.item, cache.quality or "normal", options(player, cache)
    util.distribute(cache.entities, opt.total, function(entity, amount)
        local color, spills
        local put = 0
        if amount > 0 then
            local transfer = itemstate.begin(item, quality, {player, entity})
            local taken, cursorDebit = player:removeItems(item, amount, opt.inv, opt.car, false, quality)
            if taken < amount then color = config.colors.insufficientItems end
            if taken > 0 then
                put = insert(entity, player, cache, opt, taken)
                if taken > put then
                    spills = player:returnItems(item, taken-put, opt.car, false, quality, cursorDebit)
                    color = config.colors.targetFull
                end
            end
            itemstate.finish(transfer, {entity, player}, spills)
        else color = config.colors.insufficientItems end
        if entity.valid then entity:spawnDistributionText(player, item, put, 0, color, quality) end
    end)
end

function this.balanceItems(player, cache, controls)
    local item, quality, opt = cache.item, cache.quality or "normal", options(player, cache)
    local transfer = itemstate.begin(item, quality, controls)
    local pool, cursorDebit = 0, 0
    if opt.total > 0 then pool, cursorDebit = player:removeItems(item, opt.total, opt.inv, opt.car, false, quality) end
    local rows, drainOrder = {}, {}
    for entity in util.epairs(cache.entities) do
        if sameContext(player, entity) then
            local count, removed, inventories = entity:distributionStock(item, quality, DRAG_SLOTS, true)
            pool = pool + removed
            rows[#rows+1] = {entity=entity, original=count, current=count-removed, assigned=count-removed}
            drainOrder[#drainOrder+1] = {inventories=inventories}
        end
    end
    pool = util.allocate(rows, pool, function(row, amount) return insert(row.entity, player, cache, opt, amount) end)
    for _, row in ipairs(rows) do
        if row.entity.valid then
            local color = row.full and config.colors.targetFull or row.current == 0 and config.colors.insufficientItems or config.colors.default
            row.entity:spawnDistributionText(player, item, row.current-row.original, 0, color, quality)
        end
    end
    local spills
    if pool > 0 then spills = player:returnItems(item, pool, opt.car, false, quality, cursorDebit) end
    drainOrder[#drainOrder+1] = player
    itemstate.finish(transfer, drainOrder, spills)
end

function this.on_selected_entity_changed(event)
    local index = event.player_index
    selectedEvents[index] = nil
    local raw = game.get_player(index)
    if not raw then return end
    local selected, cursor = raw.selected, raw.cursor_stack
    if not (selected and selected.valid and cursor and cursor.valid_for_read and cursor.health == 1) then return end
    if not protocache.isAllowedEntity(selected.name) or not util.isValidPlayer(raw) or not sameContext(raw, selected) then return end
    local player, target = wrap(raw), wrap(selected)
    if not storage.cache[index] or not player:setting("enableDragDistribute") or target:isIgnored(player) then return end
    local item, quality = cursor.name, cursor.quality.name
    if not itemstate.canRedistribute(item, quality) then return end
    local id = {name=item, quality=quality}
    local roles = {}
    for _, inv in ipairs(target:distributionInventories(item, DRAG_SLOTS)) do
        roles[#roles+1] = {inventory=inv, before=inv.get_item_count(id)}
    end
    if #roles == 0 then return end
    selectedEvents[index] = {tick=event.tick, target=selected, body=raw.character, item=item, quality=quality,
        total=selected.get_item_count(id), cursor=cursor.count, roles=roles}
end

-- Only reverse a net increase in *the receiving inventories*. In particular,
-- do not remove a returned catalyst from an output or stock from another role.
local function reverseTransfer(player, entity, before)
    local cursor = player.cursor_stack
    if not (cursor and cursor.valid) or player.cursor_record then return false end
    local item, quality = before.item, before.quality
    if cursor.valid_for_read and (cursor.name ~= item or cursor.quality.name ~= quality) then return false end
    local id = {name=item, quality=quality}
    local total = entity.get_item_count(id) - before.total
    if total < 0 then return false end
    local gains = 0
    for _, role in ipairs(before.roles) do
        local inv = role.inventory
        if not inv.valid then return false end
        role.gain = inv.get_item_count(id) - role.before
        if role.gain < 0 then return false end
        gains = gains + role.gain
    end
    if gains ~= total then return false end
    if total == 0 then return true end
    local transfer = itemstate.begin(item, quality, {player, entity})
    local refund, spills, incomplete = 0, nil, false
    for _, role in ipairs(before.roles) do
        local inv, left = role.inventory, role.gain
        -- Native movement preserves the actual cursor stack. Never top it up
        -- out of unrelated player stock when the original transfer was short.
        local missing = before.cursor - (cursor.valid_for_read and cursor.count or 0)
        while left > 0 and missing > 0 do
            local source = inv.find_item_stack(id)
            if not source then break end
            local n = cursor.valid_for_read and cursor.count or 0
            local prior = inv.get_item_count(id)
            cursor.transfer_stack(source, math.min(missing, left, source.count))
            local moved = prior - inv.get_item_count(id)
            if moved <= 0 then break end
            left = left - moved
            local current = cursor.valid_for_read and cursor.count or 0
            if current <= n then break end
            missing = before.cursor - current
        end
        if left > 0 then
            local removed = inv.remove{name=item, quality=quality, count=left}
            refund = refund + removed
            if removed ~= left then incomplete = true end
        end
    end
    if refund > 0 then
        local main = player:inventory()
        if main and main.valid then refund = refund - main.insert{name=item, quality=quality, count=refund} end
        if refund > 0 then spills = player:returnItems(item, refund, false, false, quality) end
    end
    itemstate.finish(transfer, {player, entity}, spills)
    -- A partial reversal is not a fresh drag baseline. Leave the native
    -- remainder in place instead of scheduling this target for another share.
    return not incomplete
end

function this.on_player_fast_transferred(event)
    local index = event.player_index
    local before = selectedEvents[index]
    selectedEvents[index] = nil
    if not (event.from_player and before and before.tick == event.tick and before.target == event.entity) then return end
    local raw, cache = game.get_player(index), storage.cache[index]
    if not (cache and util.isValidPlayer(raw) and raw.character == before.body and raw.selected == event.entity
        and sameContext(raw, event.entity)) then return end
    local player, entity = wrap(raw), wrap(event.entity)
    local item, quality = before.item, before.quality
    if not player:setting("enableDragDistribute") or entity:isIgnored(player)
        or not this.isEntityEligible(entity, item, quality) or not itemstate.canPool(item, quality, {player, entity}) then return end
    local different = cache.item and (cache.item ~= item or (cache.quality or "normal") ~= quality
        or cache.half ~= event.is_split or not matchesOwner(raw, cache))
    if not different then
        local first = util.firstEntity(cache.entities)
        if first and first.valid and vehicle(first) ~= vehicle(entity) then return end
    end
    if not reverseTransfer(player, entity, before) then return end
    unschedule(index, cache)
    if different then this.resetCache(cache) end
    cache.item, cache.quality, cache.half = item, quality, event.is_split
    cache.surface, cache.force, cache.body = raw.physical_surface, raw.force, raw.character
    if not cache.entities[entity] then
        cache.markers[entity] = entity:mark(player, item, nil, quality)
        cache.entities[entity] = entity
    end
    local tick = game.tick + math.max(math.ceil(60 * player:setting("distributionDelay")), 1)
    cache.applyTick = tick
    local bucket = storage.distrEvents[tick] or {}
    bucket[index], storage.distrEvents[tick] = cache, bucket
    this.updateRegistration()
    local count = available(player, cache)
    if player:setting("distributionMode") == "balance" then
        for target in util.epairs(cache.entities) do
            if target.valid then count = count + target:distributionStock(item, quality, DRAG_SLOTS, false) end
        end
    end
    util.distribute(cache.entities, count, function(target, amount) visuals.update(cache.markers[target], item, amount) end)
    if before.total == entity.get_item_count{name=item, quality=quality} and before.roles[1].gain == 0 then
        player.play_sound{path="utility/inventory_move"}
    end
end

function this.handleEntityRemoved(event)
    local entity = event.entity
    if not (entity and entity.valid) then return end
    for _, bucket in pairs(storage.distrEvents) do
        for _, value in pairs(bucket) do
            local cache = unwrap(value)
            if cache.entities and cache.entities[entity] then
                local marker = cache.markers[entity]
                if marker then wrap(marker):unmark() end
                cache.markers[entity], cache.entities[entity] = nil, nil
            end
        end
    end
end

function this.on_player_died(event)
    local index = event.player_index
    selectedEvents[index] = nil
    local cache = storage.cache[index]
    if cache then
        unschedule(index, cache)
        this.resetCache(cache)
        this.updateRegistration()
    end
end
this.on_player_left_game = this.on_player_died
this.on_player_controller_changed = this.on_player_died
this.on_player_changed_surface = this.on_player_died
this.on_player_changed_force = this.on_player_died

function this.on_player_removed(event)
    this.on_player_died(event)
    local index = event.player_index
    storage.cache[index], storage.settings[index] = nil, nil
    for _, players in pairs(storage.guiEvents or {}) do players[index] = nil end
end

return this
