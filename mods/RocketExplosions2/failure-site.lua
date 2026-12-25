-- Only modules survive a severe failure. Never copy a silo's cargo, rocket
-- parts or launch queue into its replacement. Take the actual module stacks
-- before any destruction callback can move them a second time.
local function valid(object) return object and object.valid end

local function take_modules(silo)
    local inventory = silo.get_module_inventory()
    if not inventory or inventory.is_empty() then return nil, true end
    local saved = game.create_inventory(#inventory)
    saved.transfer_from_inventory(inventory)
    return saved, inventory.is_empty()
end

local function release(saved, site, surface, position, force, retry)
    if not saved then return 0, 0 end
    if valid(site) and site.type == 'rocket-silo' and site.force == force and site.surface == surface
        and site.position.x == position.x and site.position.y == position.y then
        local inventory = site.get_module_inventory()
        if inventory then inventory.transfer_from_inventory(saved) end
    end
    local count = 0
    if valid(surface) and not saved.is_empty() then
        for i = 1, #saved do
            local stack = saved[i]
            if stack.valid_for_read then
                local name, quality, before = stack.name, stack.quality.name, stack.count
                local drops = surface.spill_item_stack{stack = stack, position = position,
                    enable_looted = true, force = valid(force) and force or nil, allow_belts = false,
                    drop_full_stack = true, use_start_position_on_failure = true}
                local delivered = 0
                for _, drop in pairs(drops or {}) do
                    local item = valid(drop) and drop.stack
                    if item and item.valid_for_read and item.name == name and item.quality.name == quality then
                        delivered = delivered + item.count
                    end
                end
                count = count + math.min(delivered, before)
                if delivered >= before then stack.clear()
                elseif delivered > 0 and stack.valid_for_read then stack.count = math.min(stack.count, before - delivered) end
            end
        end
    end
    if saved.is_empty() then saved.destroy(); return count, 0 end
    if retry then return count, saved.get_item_count() end -- the original record still owns this inventory
    local retained = storage.re2_modules or {}
    storage.re2_modules = retained
    retained[#retained + 1] = {inventory = saved, surface = surface, position = position, force = force, tick = game.tick}
    log('RocketExplosions2: undelivered modules retained at tick ' .. game.tick)
    return count, saved.get_item_count()
end

-- A retained inventory has no other representation. The command can only
-- retry a ground drop at the original location, never give modules to the
-- caller or install them into a newly built silo without its owner's consent.
commands.add_command('re2-recover', {'re2-message.recover-help'}, function(event)
    local player = event.player_index and game.get_player(event.player_index)
    if not player then return end
    local actor, group = player.character, player.permission_group or game.permissions.get_group(0)
    if not (valid(actor) and player.controller_type == defines.controllers.character
        and group and group.allows_action(defines.input_action.build)) then
        player.print({'re2-message.recover-permission'}); return
    end
    local pages, point = storage.re2_modules, actor.position
    for i, page in ipairs(pages or {}) do
        if page.force == actor.force and page.surface == actor.surface and valid(page.inventory)
            and (page.position.x - point.x)^2 + (page.position.y - point.y)^2 <= 144 then
            local count, left = release(page.inventory, nil, page.surface, page.position, page.force, true)
            if left == 0 then
                table.remove(pages, i)
                if #pages == 0 then storage.re2_modules = nil end
            elseif i < #pages then
                table.remove(pages, i)
                pages[#pages + 1] = page -- a blocked site must not starve nearby batches
            end
            player.print({'re2-message.recover-count', count, left})
            return
        end
    end
    player.print({'re2-message.recover-none'})
end)

local function fallback(silo, args, transfer)
    if not (valid(args.surface) and valid(args.force)) then return end
    local entity = args.surface.create_entity{name = args.final_building, force = args.force,
        position = args.position, quality = args.quality, create_build_effect_smoke = false}
    if not valid(entity) then return valid(silo) and silo or nil end
    if valid(silo) and not silo.destroy{raise_destroy = true} then
        if valid(entity) then entity.destroy() end
        return silo
    end
    if not valid(entity) or entity.force ~= args.force or entity.surface ~= args.surface
        or entity.position.x ~= args.position.x or entity.position.y ~= args.position.y then return end
    if args.keep_indestructible then entity.destructible = false end
    if valid(args.last_user) then entity.last_user = args.last_user end
    transfer(args.protection_predecessor, entity)
    script.raise_script_built{entity = entity}
    if valid(entity) then return entity end
end

return function(silo, name, keep, transfer, job)
    if not (valid(silo) and silo.can_be_destroyed()) then return valid(silo) and silo or nil, false, 0 end
    if silo.item_request_proxy or silo.to_be_deconstructed() or silo.to_be_upgraded() then return silo, false, 0 end
    local surface, position, force = silo.surface, silo.position, silo.force
    local quality = silo.quality.name
    if quality:sub(1, 10) == 'ic-defect-' then quality = 'normal' end
    local args = {surface = surface, position = position, force = force, stage = 4, quality = quality,
        final_building = silo.name, last_user = silo.last_user, protection_predecessor = silo.unit_number,
        keep_indestructible = keep}
    local saved, complete = take_modules(silo)
    if not complete then return silo, false, release(saved, silo, surface, position, force) end
    local api, site = remote.interfaces[name]
    if api and api.replace_failed_silo then
        site = remote.call(name, 'replace_failed_silo', silo, keep)
        if not valid(site) then
            -- A live predecessor is an explicit refusal. An absent one can mean
            -- that a build subscriber consumed the successor. Neither permits
            -- a second destructive fallback or another construction attempt.
            local survivor = valid(silo) and silo or nil
            return survivor, false, release(saved, survivor, surface, position, job.force)
        end
    elseif api and api.create_site then
        -- Earlier RSC versions require an already vacant location.
        if not silo.destroy{raise_destroy = true} then return silo, false, release(saved, silo, surface, position, job.force) end
        args.force = job.force
        if valid(surface) and valid(args.force) then site = remote.call(name, 'create_site', args) end
    end
    local rolled_back = valid(site) and site.type ~= 'rocket-silo' or false
    -- A returned but already consumed LuaEntity is not a failed allocation.
    if not site then site = fallback(silo, args, transfer) end
    -- Only a real force merge updates the job; never follow a reassigned silo.
    return site, rolled_back, release(saved, site, surface, position, job.force)
end
