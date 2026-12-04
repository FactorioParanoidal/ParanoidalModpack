local blacklisted_names = require "script.roboport.blacklist"
local utility_constants = require "script.roboport.utility-constants"

local STACK_SIZE_MULTIPLIER = 50
local FACTORY_HIDDEN_CONSTRUCTION_ROBOT = "factory-hidden-construction-robot"
local TARGET_NUMBER_OF_ROBOTS_IN_NETWORK = 200

-- Derived lists: idle factories without this upgrade never enter the three roboport jobs.
local roboports, requesters, request_groups = {}, {}, {{}, {}, {}, {}}
local exterior_chests, exterior_units = {}, {}

local function index_exterior_chests(id, upgrade)
    local units = exterior_units[id]
    if units then
        for _, unit in ipairs(units) do exterior_chests[unit] = nil end
        exterior_units[id] = nil
    end
    if not upgrade then return end
    for _, chest in pairs {upgrade.requester, upgrade.ejector} do
        if chest.valid and chest.unit_number then
            units = exterior_units[id] or {}
            exterior_units[id] = units
            units[#units + 1] = chest.unit_number
            exterior_chests[chest.unit_number] = true
        end
    end
end

function factorissimo.is_roboport_exterior_chest(entity)
    return exterior_chests[entity.unit_number] == true
end

function factorissimo.index_roboport_factory(factory, remove)
    local id = factory.id
    if not id then return end
    local upgrade = not remove and factory.roboport_upgrade
    roboports[id] = upgrade and factory or nil
    local exterior = upgrade and factory.built and upgrade.requester
    requesters[id] = exterior and factory or nil
    request_groups[id % 4 + 1][id] = exterior and factory or nil
    index_exterior_chests(id, factory.built and upgrade)
end
function factorissimo.index_roboport_factories()
    roboports, requesters, request_groups = {}, {}, {{}, {}, {}, {}}
    exterior_chests, exterior_units = {}, {}
    for _, factory in pairs(storage.factories or {}) do factorissimo.index_roboport_factory(factory) end
end

local function get_tilebox(bounding_box)
    local left_top = bounding_box.left_top
    local right_bottom = bounding_box.right_bottom
    -- expand the bounding_box to the nearest integer
    left_top.x = math.floor(left_top.x)
    left_top.y = math.floor(left_top.y)
    right_bottom.x = math.ceil(right_bottom.x)
    right_bottom.y = math.ceil(right_bottom.y)

    local positions = {}

    local i = 1
    for y = left_top.y, right_bottom.y - 1 do
        for x = left_top.x, right_bottom.x - 1 do
            positions[i] = {x = x, y = y}
            i = i + 1
        end
    end

    return positions
end

-- position is expected to have a .5 decimal
local function get_piece(position, center)
    if position.x > center.x then
        return position.y < center.y and "back_right" or "front_right"
    else
        return position.y < center.y and "back_left" or "front_left"
    end
end

local function is_back_piece(piece)
    return piece == "back_left" or piece == "back_right"
end

local function get_manhattan_distance(position, center)
    local delta_x = position.x - center.x
    local delta_y = position.y - center.y

    return math.abs(delta_x) + math.abs(delta_y)
end

local function get_build_sound_path(selection_box)
    local area = (selection_box.right_bottom.x - selection_box.left_top.x) * (selection_box.right_bottom.y - selection_box.left_top.y)

    if area < utility_constants.small_area_size then return "utility/build_animated_small" end
    if area < utility_constants.medium_area_size then return "utility/build_animated_medium" end
    if area < utility_constants.large_area_size then return "utility/build_animated_large" end

    return "utility/build_animated_huge"
end

local function start_construction_animation(top_animation, bottom_animation)
    if not top_animation.valid or not bottom_animation.valid then return end
    local offset = -(game.tick * 0.5) % 32
    top_animation.visible = true
    bottom_animation.visible = true
    top_animation.animation_speed = 1
    bottom_animation.animation_speed = 1
    top_animation.animation_offset = offset
    bottom_animation.animation_offset = offset
end

local function pause_construction_animation(top_animation, bottom_animation)
    if not top_animation.valid or not bottom_animation.valid then return end
    top_animation.animation_speed = 0
    bottom_animation.animation_speed = 0
    top_animation.animation_offset = 15
    bottom_animation.animation_offset = 15
end

local function unpause_construction_animation(top_animation, bottom_animation)
    if not top_animation.valid or not bottom_animation.valid then return end
    local offset = -(game.tick * 0.5) % 32 + 16
    top_animation.animation_speed = 1
    bottom_animation.animation_speed = 1
    top_animation.animation_offset = offset
    bottom_animation.animation_offset = offset
end

-- Single-pair keys stay registered for calls scheduled by older versions of the mod.
factorissimo.register_delayed_function("start_construction_animation", start_construction_animation)
factorissimo.register_delayed_function("pause_construction_animation", pause_construction_animation)
factorissimo.register_delayed_function("unpause_construction_animation", unpause_construction_animation)
factorissimo.register_delayed_function("destroy_entity", function(entity) if entity.valid then entity.destroy() end end)

-- One call per group of tiles with the same timing: `animations` is a flat list top1, bottom1, top2, bottom2, ...
local function for_each_pair(f)
    return function(animations)
        for i = 1, #animations, 2 do f(animations[i], animations[i + 1]) end
    end
end
factorissimo.register_delayed_function("start_construction_animations", for_each_pair(start_construction_animation))
factorissimo.register_delayed_function("pause_construction_animations", for_each_pair(pause_construction_animation))
factorissimo.register_delayed_function("unpause_construction_animations", for_each_pair(unpause_construction_animation))

local TICKS_PER_FRAME = 2
local FRAMES_BETWEEN_BUILDING = 8 * 2
local FRAMES_BETWEEN_REMOVING = 4

local function request_platform_animation_for(entity)
    if blacklisted_names[entity.name] then return end

    local surface = entity.surface

    surface.play_sound {
        path = get_build_sound_path(entity.selection_box),
        position = entity.position,
    }

    local tilebox = get_tilebox(entity.bounding_box)
    local largest_manhattan_distance = 0
    for _, position in ipairs(tilebox) do
        position.center = {x = position.x + 0.5, y = position.y + 0.5}
        position.manhattan_distance = get_manhattan_distance(position.center, entity.position)

        if position.manhattan_distance > largest_manhattan_distance then
            largest_manhattan_distance = position.manhattan_distance
        end
    end

    local remove_scaffold_delay = (largest_manhattan_distance + 4) * FRAMES_BETWEEN_BUILDING
    local top_render_layer = entity.type == "cargo-landing-pad" and "above-inserters" or "higher-object-above"

    local groups = {} -- manhattan distance -> flat list of animations
    for _, position in ipairs(tilebox) do
        local piece = get_piece(position.center, entity.position)
        local distance = position.manhattan_distance
        local down_base = 1 + distance * FRAMES_BETWEEN_REMOVING + remove_scaffold_delay
        local time_to_live = down_base + 16 * TICKS_PER_FRAME

        local top_animation = rendering.draw_animation {
            target = position.center,
            surface = surface,
            animation = "platform_entity_build_animations-" .. piece .. "-top",
            time_to_live = time_to_live,
            animation_offset = 0,
            animation_speed = 0,
            render_layer = top_render_layer,
            visible = false,
        }

        local bottom_animation = rendering.draw_animation {
            target = position.center,
            surface = surface,
            animation = "platform_entity_build_animations-" .. piece .. "-body",
            time_to_live = time_to_live,
            animation_offset = 0,
            animation_speed = 0,
            render_layer = is_back_piece(piece) and "lower-object-above-shadow" or "object",
            visible = false,
        }

        local group = groups[distance]
        if not group then
            group = {}
            groups[distance] = group
        end
        group[#group + 1] = top_animation
        group[#group + 1] = bottom_animation
    end

    for distance, animations in pairs(groups) do
        local up_base = 1 + distance * FRAMES_BETWEEN_BUILDING
        local down_base = 1 + distance * FRAMES_BETWEEN_REMOVING + remove_scaffold_delay
        factorissimo.execute_later("start_construction_animations", up_base, animations)
        factorissimo.execute_later("pause_construction_animations", up_base + 15 * TICKS_PER_FRAME, animations)
        factorissimo.execute_later("unpause_construction_animations", down_base, animations)
    end
end

local function needed_inside(keep, stack)
    local grades = keep[stack.name]
    return grades and grades[stack.quality.name]
end

local function eject_unneeded_items(factory, keep)
    local upgrade = factory.roboport_upgrade
    local chest, ejector = upgrade.storage, upgrade.ejector
    if not (chest and chest.valid and ejector and ejector.valid) then return end
    local stock = chest.get_inventory(defines.inventory.chest)
    local output = ejector.get_inventory(defines.inventory.chest)
    local slot = output[1]
    local proxy = upgrade.ejection_proxy
    if slot.valid_for_read then
        if needed_inside(keep, slot) or upgrade.return_ejection or (proxy ~= nil and not proxy.valid) then
            -- Demand can return while the item is waiting outside. Cancel our order only;
            -- a robot that already took the item may deliver it to ordinary storage.
            if proxy and proxy.valid then proxy.destroy() end
            upgrade.ejection_proxy = nil
            stock.transfer_from_stack(slot)
            upgrade.return_ejection = slot.valid_for_read or nil
        end
        return
    end
    if proxy and proxy.valid then proxy.destroy() end
    upgrade.ejection_proxy, upgrade.return_ejection = nil, nil
    if stock.is_empty() then return end
    local networks = ejector.surface.find_logistic_networks_by_construction_area(ejector.position, factory.force)
    if #networks == 0 then return end
    for i = 1, #stock do
        local stack = stock[i]
        if stack.valid_for_read and not needed_inside(keep, stack) and stack.prototype.type ~= "repair-tool" then
            local can_return
            for _, network in ipairs(networks) do
                if network.all_construction_robots > 0 and network.select_drop_point {stack = stack, members = "storage"} then
                    can_return = true
                    break
                end
            end
            if can_return and output.transfer_from_stack(stack) > 0 then
                upgrade.ejection_proxy = ejector.surface.create_entity {
                    name = "item-request-proxy", position = ejector.position, target = ejector,
                    force = ejector.force_index, modules = {}, removal_plan = {{
                        id = {name = slot.name, quality = slot.quality.name},
                        items = {in_inventory = {{inventory = defines.inventory.chest, stack = 0, count = slot.count}}},
                    }},
                }
                if not upgrade.ejection_proxy then
                    stock.transfer_from_stack(slot)
                    upgrade.return_ejection = slot.valid_for_read or nil
                end
                return
            end
        end
    end
end

-- ensure we are actually in a factory floor. prevent contraband construction robots from being created
factorissimo.on_event(defines.events.on_script_trigger_effect, function(event)
    if event.effect_id ~= "factory-hidden-construction-robot-created" then return end
    local construction_robot = event.target_entity
    if not (construction_robot and construction_robot.valid and construction_robot.name == FACTORY_HIDDEN_CONSTRUCTION_ROBOT) then return end
    if not storage.surface_factories[construction_robot.surface_index] then
        factorissimo.execute_later("destroy_entity", 1, construction_robot)
    end
end)

local function destroy_robot_if_empty_inventory(robot)
    if not robot.valid then return end
    if robot.get_inventory(defines.inventory.robot_cargo).is_empty() and robot.get_inventory(defines.inventory.robot_repair).is_empty() then
        robot.destroy()
    end
end
factorissimo.register_delayed_function("destroy_robot_if_empty_inventory", destroy_robot_if_empty_inventory)

factorissimo.on_event(defines.events.on_robot_built_entity, function(event)
    local robot = event.robot
    if robot.name ~= FACTORY_HIDDEN_CONSTRUCTION_ROBOT then return end
    local entity = event.entity
    if not entity.valid then return end
    request_platform_animation_for(event.entity)
    factorissimo.execute_later("destroy_robot_if_empty_inventory", 1, robot)
end)

-- ensure the hidden roboport is always filled to TARGET_NUMBER_OF_ROBOTS_IN_NETWORK bots in network.
local function ensure_target_number_of_robots(factory)
    local roboport_upgrade = factory.roboport_upgrade
    if not roboport_upgrade then return end
    local hidden_roboport = roboport_upgrade.hidden_roboport
    if not hidden_roboport or not hidden_roboport.valid then return end
    local robot_inventory = hidden_roboport.get_inventory(defines.inventory.roboport_robot)
    local network = hidden_roboport.logistic_network
    if not (robot_inventory and network) then return end

    local all_construction_robots = network.all_construction_robots
    local missing = TARGET_NUMBER_OF_ROBOTS_IN_NETWORK - all_construction_robots
    if missing == 0 then return end

    if missing > 0 then
        robot_inventory.insert {name = FACTORY_HIDDEN_CONSTRUCTION_ROBOT, count = missing}
    else
        -- Do not clear the inventory: ordinary robots placed here by another script are not ours.
        robot_inventory.remove {name = FACTORY_HIDDEN_CONSTRUCTION_ROBOT, count = -missing}
    end
end

factorissimo.on_nth_tick(367, function()
    for _, factory in pairs(roboports) do
        ensure_target_number_of_robots(factory)
    end
end)

factorissimo.build_roboport_upgrade = function(factory)
    if not factory.inside_surface.valid or not factory.outside_surface.valid then return end
    local force = factory.force
    if not force.valid then return end
    if not force.technologies["factory-interior-upgrade-roboport"].researched then return end

    local previous = factory.roboport_upgrade
    local requester = previous and previous.requester and previous.requester.valid and previous.requester
    local roboport = previous and previous.roboport and previous.roboport.valid and previous.roboport
    local storage = previous and previous.storage and previous.storage.valid and previous.storage
    local ejector = previous and previous.ejector and previous.ejector.valid and previous.ejector
    local hidden_roboport = previous and previous.hidden_roboport and previous.hidden_roboport.valid and previous.hidden_roboport

    if factory.building and factory.building.valid then
        requester = requester or factory.outside_surface.create_entity {
            name = factory.layout.outside_requester_chest or ("factory-requester-chest-" .. factory.building.name),
            position = factory.building.position,
            force = factory.force,
            quality = factory.quality,
        }

        ejector = ejector or factory.outside_surface.create_entity {
            name = factory.layout.outside_ejector_chest or ("factory-eject-chest-" .. factory.building.name),
            position = factory.building.position,
            force = factory.force,
            quality = factory.quality,
        }
    else
        requester = nil
        ejector = nil
    end
    roboport = roboport or factory.inside_surface.create_entity {
        name = "factory-construction-roboport",
        position = {-factory.layout.inside_energy_x + factory.inside_x, factory.layout.inside_energy_y + factory.inside_y},
        force = factory.force,
        quality = factory.quality,
    }
    roboport.backer_name = ""

    hidden_roboport = hidden_roboport or factory.inside_surface.create_entity {
        name = "factory-hidden-construction-roboport",
        position = roboport.position,
        force = factory.force,
    }
    hidden_roboport.backer_name = ""

    storage = storage or factory.inside_surface.create_entity {
        name = "factory-construction-chest",
        position = {-factory.layout.overlays.inside_x + factory.inside_x, factory.layout.overlays.inside_y + factory.inside_y},
        force = factory.force,
        quality = factory.quality,
    }

    for _, entity in pairs {roboport, storage, requester, ejector, hidden_roboport} do
        entity.destructible = false
        entity.minable_flag = false -- Factorio 2.1: LuaEntity::minable is read-only
        entity.rotatable = false
    end

    if not previous or previous.requester ~= requester or previous.ejector ~= ejector or previous.storage ~= storage
        or previous.roboport ~= roboport or previous.hidden_roboport ~= hidden_roboport then
        factory.roboport_upgrade = {
            roboport = roboport, storage = storage, requester = requester, ejector = ejector, hidden_roboport = hidden_roboport,
            item_request_proxies = (previous and previous.item_request_proxies) or {},
            ejection_proxy = previous and previous.ejection_proxy,
            return_ejection = previous and previous.return_ejection,
        }
    elseif previous.request_job and previous.request_job.force_index ~= force.index then
        previous.request_job = nil -- old or transferred work must not publish for a different owner
    end
    ensure_target_number_of_robots(factory)
    factorissimo.index_roboport_factory(factory)
end

factorissimo.cleanup_factory_roboport_exterior_chest = function(factory)
    if not factory.roboport_upgrade then return end
    requesters[factory.id] = nil
    request_groups[factory.id % 4 + 1][factory.id] = nil
    index_exterior_chests(factory.id)
    factory.roboport_upgrade.request_job = nil
    factory.roboport_upgrade.item_request_proxies = {}
    local ejection = factory.roboport_upgrade.ejection_proxy
    if ejection and ejection.valid then ejection.destroy() end
    factory.roboport_upgrade.ejection_proxy = nil
    factory.roboport_upgrade.return_ejection = nil

    local requester = factory.roboport_upgrade and factory.roboport_upgrade.requester and factory.roboport_upgrade.requester.valid and factory.roboport_upgrade.requester
    local ejector = factory.roboport_upgrade and factory.roboport_upgrade.ejector and factory.roboport_upgrade.ejector.valid and factory.roboport_upgrade.ejector

    local chests_to_cleanup = {}
    if requester then chests_to_cleanup[#chests_to_cleanup + 1] = requester end
    if ejector then chests_to_cleanup[#chests_to_cleanup + 1] = ejector end

    for _, chest in pairs(chests_to_cleanup) do
        local surface = chest.surface
        local inventory = chest.get_inventory(defines.inventory.chest)
        for i = 1, #inventory do
            local stack = inventory[i]
            if stack.valid_for_read then
                surface.spill_item_stack {
                    position = chest.position,
                    stack = stack,
                    enable_looted = true,
                    force = chest.force_index,
                    allow_belts = false,
                    use_start_position_on_failure = true,
                }
            end
        end
        chest.destroy()
    end
end

-- Paranoidal: construction requests are found on the factory floor itself. Upstream read them from the
-- alerts of the first connected player of the force, so the upgrade only worked while someone was online
-- and in multiplayer depended on the alerts of an arbitrary player.
-- Counted: ghosts, tile ghosts and item request proxies still waiting for a robot (registered for
-- construction, no robot dispatched yet) and entities marked for upgrade still waiting for a robot.
-- Damaged entities cannot be found without walking every entity, so instead of answering a "not enough
-- repair packs" alert the construction chest keeps a small stock of repair packs.
local CONSTRUCTION_TARGET_TYPES = {"entity-ghost", "tile-ghost", "item-request-proxy"}
local REPAIR_PACK = "repair-pack"
local REPAIR_PACK_STOCK = 5

local function add_item(requests_by_itemname, item, default_quality)
    if not item then return end
    local item_name = item.name
    -- Packed factories are not requested: their ghosts already request the plain factory item.
    if item_name:find("%-instantiated$") and has_layout(item_name) then return end
    local requests_by_quality = requests_by_itemname[item_name]
    if not requests_by_quality then
        requests_by_quality = {}
        requests_by_itemname[item_name] = requests_by_quality
    end
    local quality = item.quality or default_quality
    if type(quality) ~= "string" then quality = quality.name end
    requests_by_quality[quality] = (requests_by_quality[quality] or 0) + (item.count or 1)
end

local function add_placement_item(requests, prototype, quality)
    -- Construction robots choose the first placement item; the list is not a bill of materials.
    local choices = prototype.items_to_place_this
    if choices then add_item(requests, choices[1], quality) end
end

--- Return both shortages to serve and grades to retain. A robot dispatched to a job may not have
--- collected the item yet: that job stops importing but must not cause the item to be ejected.
local function get_construction_requests(factory, retain)
    local surface = factory.inside_surface
    local area = factorissimo.factory_interior_area(factory)
    local force = factory.force
    local requests_by_itemname = {}

    for _, target in pairs(surface.find_entities_filtered {area = area, type = CONSTRUCTION_TARGET_TYPES, force = force}) do
        local waiting = target.is_registered_for_construction()
        if target.type == "item-request-proxy" then
            for _, item in pairs(target.item_requests) do
                if waiting then add_item(requests_by_itemname, item, "normal") end
                if retain then add_item(retain, item, "normal") end
            end
        else
            if waiting then add_placement_item(requests_by_itemname, target.ghost_prototype, target.quality.name) end
            if retain then add_placement_item(retain, target.ghost_prototype, target.quality.name) end
        end
    end

    if prototypes.item[REPAIR_PACK] then
        local by_quality = requests_by_itemname[REPAIR_PACK] or {}
        requests_by_itemname[REPAIR_PACK] = by_quality
        by_quality.normal = math.max(by_quality.normal or 0, REPAIR_PACK_STOCK)
    end

    return requests_by_itemname
end

local create_or_remove_item_request_proxies -- function stub

-- item_request_proxies: item name -> quality name -> item-request-proxy entity.
-- The engine removes a proxy by itself once everything was delivered, so entries may be invalid.
local function destroy_all_item_request_proxies(roboport_upgrade)
    for _, by_quality in pairs(roboport_upgrade.item_request_proxies) do
        if type(by_quality) == "table" then
            for _, proxy in pairs(by_quality) do
                if proxy.valid then proxy.destroy() end
            end
        elseif by_quality.valid then -- a proxy stored by a very old version
            by_quality.destroy()
        end
    end
    roboport_upgrade.item_request_proxies = {}
end

local function can_request(factory)
    if factory.inactive or not factory.built or not factory.layout then return false end
    if not (factory.building and factory.building.valid and factory.roboport_upgrade) then return false end
    local inside, outside = factory.inside_surface, factory.outside_surface
    if not (inside and inside.valid and outside and outside.valid) then return false end
    local force = factory.force
    return force and force.valid and force.technologies["factory-interior-upgrade-roboport"].researched
end

local function cancel_requests(upgrade)
    upgrade.request_job = nil
    if next(upgrade.item_request_proxies or {}) then destroy_all_item_request_proxies(upgrade) end
end

-- Only at an oversized, uncontended publication. The total includes docked bots:
-- subtracting just our known docked construction bots is an upper bound on deployed bots.
-- Never materialize an unbounded network roster or subtract cargo from generic demand.
local function carried_upgrades(factory)
    local port = factory.roboport_upgrade.hidden_roboport
    if not (port and port.valid) then return end
    local network = port.logistic_network
    local dock = port.get_inventory(defines.inventory.roboport_robot)
    if not (network and dock) then return end
    local undocked = network.all_construction_robots - dock.get_item_count(FACTORY_HIDDEN_CONSTRUCTION_ROBOT)
    if undocked < 1 or undocked > 4 then return end
    local paid
    for _, robot in ipairs(network.construction_robots) do
        local order = robot.robot_order_queue[1]
        if order and order.type == defines.robot_order_type.upgrade then
            local entity, item = order.target, order.item_to_place
            local cargo = robot.get_inventory(defines.inventory.robot_cargo)
            if entity and entity.valid and entity.unit_number and item and cargo
                and cargo.get_item_count {name = item.name, quality = item.quality} >= item.count then
                paid = paid or {}
                paid[entity.unit_number] = item -- exact native upgrade order, item and grade already in transit
            end
        end
    end
    return paid
end

local function carries_placement(carried, target, quality)
    local choices = target.items_to_place_this
    local item = choices and choices[1]
    if not item then return false end
    quality = item.quality or quality
    if type(quality) ~= "string" then quality = quality.name end
    return item.name == carried.name and quality == carried.quality and (item.count or 1) <= carried.count
end

local function publish_requests(factory, upgrades, retain, carried)
    retain = retain or {}
    local requests = get_construction_requests(factory, retain)
    -- Orders may have been cancelled, retargeted or moved while the queue was being sampled.
    for _, entry in ipairs(upgrades) do
        local entity = entry.entity
        if entity and entity.valid and entity.force == factory.force and entity.surface == factory.inside_surface
            and remote_api.find_surrounding_factory(entity.surface, entity.position) == factory then
            local target, quality = entity.get_upgrade_target()
            local paid = carried and carried[entity.unit_number]
            if target and target.name == entry.name and quality.name == entry.quality
                and not (paid and carries_placement(paid, target, entry.quality)) then
                add_placement_item(requests, target, entry.quality)
            end
        end
    end
    eject_unneeded_items(factory, retain)
    create_or_remove_item_request_proxies(factory, requests)
end

-- is_registered_for_upgrade is O(the force's upgrade queue), not an O(1) flag.
-- Keep its dispatched-robot semantics, but do at most 32 checks per tick across ALL factories.
-- A complete snapshot is published at once: rotating partial requests would cancel slow deliveries.
local UPGRADE_CHECKS_PER_TICK = 32
local JOBS_PER_TICK = 8

local function enqueue(queue, job)
    queue.tail = queue.tail + 1
    queue.entries[queue.tail] = job
end
factorissimo.register_delayed_function("factory_construction_requests", function()
    local queue = storage.factory_construction_queue
    if not queue then return end
    local remaining = UPGRADE_CHECKS_PER_TICK
    for _ = 1, JOBS_PER_TICK do
        if remaining == 0 or queue.head > queue.tail then break end
        local job = queue.entries[queue.head]
        queue.entries[queue.head] = nil
        queue.head = queue.head + 1
        local factory = storage.factories[job.id]
        local upgrade = factory and factory.roboport_upgrade
        if upgrade and upgrade.request_job == job then
            if job.force_index and factory.force and factory.force.valid and job.force_index ~= factory.force.index then
                upgrade.request_job = nil
            elseif can_request(factory) then
                local earlier = #job.waiting
                job.retain = job.retain or {}
                while remaining > 0 and job.cursor <= #job.entities do
                    local entity = job.entities[job.cursor]
                    job.cursor = job.cursor + 1
                    remaining = remaining - 1
                    if entity.valid then
                        local target, quality = entity.get_upgrade_target()
                        if target then
                            add_placement_item(job.retain, target, quality.name)
                            if entity.is_registered_for_upgrade() then
                                job.waiting[#job.waiting + 1] = {entity = entity, name = target.name, quality = quality.name}
                            end
                        end
                    end
                end
                if job.cursor > #job.entities then
                    -- An assignment can change between slices without changing the mark.
                    -- Refresh all earlier positives when possible. For a larger
                    -- set spend only spare probes on the oldest positives first;
                    -- do not take a partial recheck's budget from a queued job.
                    local recheck, carried = 0, nil
                    if earlier <= remaining then
                        recheck = earlier
                    elseif #job.waiting <= UPGRADE_CHECKS_PER_TICK then
                        queue.head = queue.head - 1
                        queue.entries[queue.head] = job -- first next tick, with the full shared budget
                        break
                    elseif queue.head > queue.tail then
                        recheck = remaining
                        carried = carried_upgrades(factory)
                    end
                    for i = 1, recheck do
                        local entry = job.waiting[i]
                        local e = entry.entity
                        remaining = remaining - 1
                        if not (e and e.valid and e.is_registered_for_upgrade()) then
                            entry.entity = nil -- no array shifts, and no effect on unchecked demand
                        end
                    end
                    upgrade.request_job = nil
                    publish_requests(factory, job.waiting, job.retain, carried)
                else
                    enqueue(queue, job)
                end
            else
                cancel_requests(upgrade)
            end
        end
    end
    if queue.head <= queue.tail then
        factorissimo.execute_later("factory_construction_requests", 1)
    else
        storage.factory_construction_queue = nil
    end
end)

local function update_construction_requests(factory)
    local upgrade = factory.roboport_upgrade
    if not can_request(factory) then
        if upgrade then cancel_requests(upgrade) end
        return
    end
    if upgrade.request_job then return end
    local entities = factory.inside_surface.find_entities_filtered {
        area = factorissimo.factory_interior_area(factory), to_be_upgraded = true, force = factory.force
    }
    if #entities == 0 then publish_requests(factory, {}); return end
    local job = {id = factory.id, force_index = factory.force.index, entities = entities, cursor = 1, waiting = {}}
    upgrade.request_job = job
    local queue = storage.factory_construction_queue
    if not queue then
        queue = {head = 1, tail = 0, entries = {}}
        storage.factory_construction_queue = queue
        factorissimo.execute_later("factory_construction_requests", 1)
    end
    enqueue(queue, job)
end

-- Every equipped, placed factory is handled once per 256 ticks, with the same phases as before.
factorissimo.on_nth_tick(64, function(event)
    local group = (event.tick / 64) % 4
    for _, factory in pairs(request_groups[group + 1]) do update_construction_requests(factory) end
end)

create_or_remove_item_request_proxies = function(factory, requests_by_itemname)
    local roboport_upgrade = factory.roboport_upgrade
    if not roboport_upgrade then return end
    roboport_upgrade.item_request_proxies = roboport_upgrade.item_request_proxies or {}
    local item_request_proxies = roboport_upgrade.item_request_proxies

    local requester = roboport_upgrade.requester
    if not (requester and requester.valid) then return end
    local requester_inventory = requester.get_inventory(defines.inventory.chest)
    local storage = roboport_upgrade.storage
    if not (storage and storage.valid) then return end

    -- subtract off all the items we already have in storage
    for _, chest in pairs {requester, storage} do
        for _, already_has in pairs(chest.get_inventory(defines.inventory.chest).get_contents()) do
            local name, quality, count = already_has.name, already_has.quality, already_has.count
            if requests_by_itemname[name] and requests_by_itemname[name][quality] then
                local new_count = requests_by_itemname[name][quality] - count
                if new_count > 0 then
                    requests_by_itemname[name][quality] = new_count
                else
                    requests_by_itemname[name][quality] = nil
                end
            end
        end
    end

    -- forget delivered proxies, destroy the ones that are no longer needed, remember the slots of the rest
    local already_occupied_inventory_indexes = {}
    local proxy_slots = {} -- "item/quality" -> requester slot already used by the existing proxy
    local proxy_counts = {}
    for item_name, by_quality in pairs(item_request_proxies) do
        if type(by_quality) ~= "table" then
            if by_quality.valid then by_quality.destroy() end -- a proxy stored by a very old version
            item_request_proxies[item_name] = nil
        else
            for quality, proxy in pairs(by_quality) do
                if not proxy.valid then
                    by_quality[quality] = nil
                elseif not (requests_by_itemname[item_name] and requests_by_itemname[item_name][quality]) then
                    proxy.destroy()
                    by_quality[quality] = nil
                else
                    for _, insert_plan in pairs(proxy.insert_plan) do
                        for _, inventory_locator in pairs(insert_plan.items.in_inventory or {}) do
                            -- inventory_locator.stack is 0-indexed. adjust.
                            local slot = inventory_locator.stack + 1
                            already_occupied_inventory_indexes[slot] = true
                            proxy_slots[item_name .. "/" .. quality] = slot
                            proxy_counts[item_name .. "/" .. quality] = inventory_locator.count or 1
                        end
                    end
                end
            end
            if not next(by_quality) then item_request_proxies[item_name] = nil end
        end
    end

    for item_name, requests_by_quality in pairs(requests_by_itemname) do
        item_request_proxies[item_name] = item_request_proxies[item_name] or {}
        for quality, count in pairs(requests_by_quality) do
            local proxy = item_request_proxies[item_name][quality]
            local next_available_inventory_slot = proxy and proxy.valid and proxy_slots[item_name .. "/" .. quality]
            for i = 1, next_available_inventory_slot and 0 or #requester_inventory do
                if not already_occupied_inventory_indexes[i] and not requester_inventory[i].valid_for_read then
                    next_available_inventory_slot = i
                    already_occupied_inventory_indexes[i] = true
                    break
                end
            end
            if not next_available_inventory_slot then goto next_request end

            count = math.min(count, prototypes.item[item_name].stack_size * STACK_SIZE_MULTIPLIER)
            if proxy and proxy.valid and proxy_counts[item_name .. "/" .. quality] == count then goto next_request end
            local insert_plan = {{
                id = {
                    name = item_name,
                    quality = quality,
                },
                items = {
                    in_inventory = {{inventory = defines.inventory.chest, stack = next_available_inventory_slot - 1, count = count}}
                }
            }}

            if proxy and proxy.valid then
                proxy.insert_plan = insert_plan
            else
                item_request_proxies[item_name][quality] = requester.surface.create_entity {
                    name = "item-request-proxy",
                    position = requester.position,
                    target = requester,
                    modules = insert_plan,
                    force = requester.force_index
                }
            end
            ::next_request::
        end
    end
end

-- smaller update function to transfer items from the requester chest to the construction chest
factorissimo.on_nth_tick(43, function()
    for _, factory in pairs(requesters) do
        local roboport_upgrade = factory.roboport_upgrade
        if not roboport_upgrade then goto continue end
        local requester = roboport_upgrade.requester
        if not requester or not requester.valid then goto continue end
        local storage = roboport_upgrade.storage
        local roboport = roboport_upgrade.roboport
        if not (storage and storage.valid and roboport and roboport.valid) then goto continue end

        local requester_inventory = requester.get_inventory(defines.inventory.chest)
        if requester_inventory.is_empty() then goto continue end
        local storage_inventory = storage.get_inventory(defines.inventory.chest)
        if storage_inventory.is_full() then goto continue end

        for i = 1, #requester_inventory do
            local stack = requester_inventory[i]
            if stack.valid_for_read then
                local count = stack.count
                -- Keep slot priority and the 50x requester stacks; the engine moves only what fits.
                local inserted = storage_inventory.transfer_from_stack(stack)
                if inserted < count and storage_inventory.is_full() then break end
            end
        end

        ::continue::
    end
end)

factorissimo.on_event(defines.events.on_gui_opened, function(event)
    local gui_type = event.gui_type
    if gui_type ~= defines.gui_type.entity then return end
    local entity = event.entity
    if not entity or not entity.valid then return end
    if entity.type ~= "roboport" then return end

    local robot_inventory = entity.get_inventory(defines.inventory.roboport_robot)
    robot_inventory.remove {name = FACTORY_HIDDEN_CONSTRUCTION_ROBOT, count = 10000} -- bad! no contraband
end)
