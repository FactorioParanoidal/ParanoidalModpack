-- A copy is applied only to a fresh controller. Stage the new sections before removing
-- the original: an optional add_section failure must not erase the existing settings.
local function apply_display(factory, settings, restoring, description)
    local controller = factory.inside_overlay_controller
    local behavior = controller.get_or_create_control_behavior()
    local function refused()
        log("Factorissimo: could not copy display sections for factory #" .. tostring(factory.id))
    end
    if not behavior or controller.force ~= factory.force then return refused() end
    local previous = behavior.sections_count
    -- An event listener may have installed its own sections on the new building.
    if previous > 1 or (previous == 1 and not behavior.sections[1].is_manual) then return refused() end
    local function rollback()
        for i = behavior.sections_count, previous + 1, -1 do behavior.remove_section(i) end
        return refused()
    end
    for _, saved in ipairs(settings.sections) do
        local group = saved.group
        -- A group deleted during repair must not be recreated or written through by a stale copy.
        if restoring and group ~= "" and not factory.force.get_logistic_group(group, defines.logistic_group_type.with_trash) then
            group = "" -- keep the saved filters private
        end
        local section = behavior.add_section(group)
        if not (section and section.is_manual and section.group == group) then return rollback() end
        section.active, section.multiplier = saved.active, saved.multiplier
        -- Rejoin a live group, never overwrite its current contents with an older snapshot.
        -- A private snapshot may refer to a prototype removed by a configuration change.
        if group == "" and not pcall(function() section.filters = saved.filters end) then return rollback() end
    end
    if previous == 1 and not behavior.remove_section(1) then return rollback() end
    behavior.enabled = settings.enabled
    if description then controller.combinator_description = description end
    factorissimo.update_overlay(factory)
end

local function build_display_upgrade(factory)
    local pending = factory.display_repair
    if pending and not (pending.force and pending.force.valid and pending.force == factory.force) then
        factory.display_repair, pending = nil, nil
    end
    if not factory.force.technologies["factory-interior-upgrade-display"].researched then return end
    if factory.inside_overlay_controller and factory.inside_overlay_controller.valid then return end
    if not factory.inside_surface or not factory.inside_surface.valid then return end

    local pos = factory.layout.overlays
    local controller = factory.inside_surface.create_entity {
        name = "factory-overlay-controller",
        position = {
            factory.inside_x + pos.inside_x,
            factory.inside_y + pos.inside_y
        },
        force = factory.force,
        quality = factory.quality
    }
    if not controller then
        -- false marks an actual refused creation, not a locked or custom layout without a display.
        factory.display_repair = pending or false
        factorissimo.retry_infrastructure(factory)
        return
    end
    controller.minable_flag = false -- Factorio 2.1: LuaEntity::minable is read-only
    controller.destructible = false
    controller.rotatable = false
    factory.inside_overlay_controller = controller
    factory.display_repair = nil
    if pending then apply_display(factory, pending, true, pending.description) end
end
factorissimo.build_display_upgrade = build_display_upgrade

local sprite_path = script.active_mods["Paranoidal-PixelArt"] and require("__Paranoidal-PixelArt__/sprite")
    or function(kind, name) return (kind == "virtual" and "virtual-signal" or kind or "item") .. "/" .. name end

local function draw_overlay_sprite(signal, target_entity, offset, scale, id_table)
    local sprite_name = sprite_path(signal.type, signal.name)
    if target_entity.valid then
        local sprite_data = {
            sprite = sprite_name,
            x_scale = scale,
            y_scale = scale,
            target = {
                entity = target_entity,
                offset = offset,
            },
            surface = target_entity.surface,
            only_in_alt_mode = true,
            render_layer = "entity-info-icon",
        }
        -- Fake shadows
        local shadow_radius = 0.07 * scale
        for _, shadow_offset in pairs {{0, shadow_radius}, {0, -shadow_radius}, {shadow_radius, 0}, {-shadow_radius, 0}} do
            sprite_data.tint = {0, 0, 0, 0.5} -- Transparent black
            sprite_data.target.offset = {offset[1] + shadow_offset[1], offset[2] + shadow_offset[2]}
            table.insert(id_table, rendering.draw_sprite(sprite_data).id)
        end
        -- Proper sprite
        sprite_data.tint = nil
        sprite_data.target.offset = offset
        table.insert(id_table, rendering.draw_sprite(sprite_data).id)

        local quality = signal.quality and prototypes.quality[signal.quality]
        if quality and not quality.hidden and quality.level > 0 then
            table.insert(id_table, rendering.draw_sprite {
                sprite = sprite_path("quality", quality.name),
                target = {
                    entity = target_entity,
                    offset = {offset[1] - 0.25 * scale, offset[2] + 0.25 * scale},
                },
                surface = target_entity.surface,
                only_in_alt_mode = true,
                render_layer = "entity-info-icon",
                x_scale = scale * 0.4,
                y_scale = scale * 0.4,
            }.id)
        end
    end
end

local function get_nice_overlay_arrangement(width, height, amount)
    -- Computes a nice arrangement of square sprites within a rectangle of given size
    -- Returned coordinates are relative to the center of the rectangle
    if amount <= 0 then return {} end
    local opt_rows = 1
    local opt_cols = 1
    local opt_scale = 0
    -- Determine the optimal number of rows to use
    -- This assumes width >= height
    for rows = 1, math.ceil(math.sqrt(amount)) do
        local cols = math.ceil(amount / rows)
        local scale = math.min(width / cols, height / rows)
        if scale > opt_scale then
            opt_rows = rows
            opt_cols = cols
            opt_scale = scale
        end
    end
    -- Adjust scale to ensure that sprites do not become too big
    opt_scale = (opt_scale ^ 0.8) * (1.5 ^ (0.8 - 1))
    -- Create evenly spaced coordinates
    local result = {}
    for i = 0, amount - 1 do
        local col = i % opt_cols
        local row = math.floor(i / opt_cols)
        local cols_in_row = (row < opt_rows - 1 and opt_cols or (amount - 1) % opt_cols + 1)
        table.insert(result, {
            x = (2 * col + 1 - cols_in_row) * width / (2 * opt_cols),
            y = (2 * row + 1 - opt_rows) * height / (2 * opt_rows),
            scale = opt_scale
        })
    end
    return result
end

--- Returns the icons of the active sections and a string that changes whenever they change.
local function overlay_icons(control_behavior)
    local icons, parts = {}, {}
    for _, section in pairs(control_behavior.sections) do
        if section.active then
            for _, filter in pairs(section.filters) do
                local value = filter.value
                if value and value.name then
                    icons[#icons + 1] = value
                    parts[#parts + 1] = tostring(value.type) .. "/" .. tostring(value.name) .. "/" .. tostring(value.quality)
                end
            end
        end
    end
    return icons, table.concat(parts, ";")
end

local function draw_overlay_icons(factory, icons, target, id_table)
    local overlays = factory.layout.overlays
    local sprite_positions = get_nice_overlay_arrangement(overlays.outside_w, overlays.outside_h, #icons)
    for i, param in ipairs(icons) do
        local sprite_position = sprite_positions[i]
        draw_overlay_sprite(
            param,
            target,
            {sprite_position.x + overlays.outside_x, sprite_position.y + overlays.outside_y},
            sprite_position.scale,
            id_table
        )
    end
end

local function clear_overlay(factory)
    for _, id in pairs(factory.outside_overlay_displays or {}) do
        local object = rendering.get_object_by_id(id)
        if object then object.destroy() end
    end
    factory.outside_overlay_displays = {}
    factory.overlay_signature = nil
end

--- Draws the display-upgrade icons on the factory building, or onto `draw_onto` (a ghost of a copy).
--- A configuration change can replace the sprite without changing the signal.
local function update_overlay(factory, draw_onto, refresh_art)
    if not factory.layout then return end
    local controller = factory.inside_overlay_controller
    local icons, signature
    if controller and controller.valid then
        local control_behavior = controller.get_or_create_control_behavior()
        if control_behavior and control_behavior.enabled then icons, signature = overlay_icons(control_behavior) end
    end

    if draw_onto then
        -- Render objects attached to the ghost disappear together with it; they are not tracked.
        if icons and icons[1] and draw_onto.valid then draw_overlay_icons(factory, icons, draw_onto, {}) end
        return
    end

    local building = factory.building
    if not (factory.built and building and building.valid) then
        clear_overlay(factory)
        return
    end

    signature = signature or ""
    local unchanged = factory.overlay_signature == signature and factory.outside_overlay_displays
    if unchanged and not refresh_art then return end
    clear_overlay(factory)
    if icons and icons[1] then draw_overlay_icons(factory, icons, building, factory.outside_overlay_displays) end
    factory.overlay_signature = signature
    if not unchanged then factorissimo.dispatch_changed(factory, "icons") end
end
factorissimo.update_overlay = update_overlay

local function copy_overlay_between_factory_buildings(source, destination)
    local source_controller = source.inside_overlay_controller
    local destination_controller = destination.inside_overlay_controller

    if source == destination or not (source.force and source.force.valid and source.force == destination.force) then return end
    local ready = destination_controller and destination_controller.valid
    if not ready and destination.display_repair == nil then return end

    -- Keep only values, not the source controller or its LuaLogisticSection handles.
    local settings = source.display_repair
    if source_controller and source_controller.valid then
        if source_controller == destination_controller or source_controller.force ~= source.force then return end
        local behavior = source_controller.get_or_create_control_behavior()
        if not behavior then return end
        local description = source_controller.combinator_description
        if ready then return apply_display(destination, behavior, false, description) end
        settings = {force = source.force, enabled = behavior.enabled, description = description,
            sections_count = behavior.sections_count, sections = {}}
        for i, section in ipairs(behavior.sections) do
            settings.sections[i] = {active = section.active, multiplier = section.multiplier,
                group = section.group, filters = section.filters}
        end
    end
    if not settings or settings.force ~= destination.force then return end
    if ready then apply_display(destination, settings, true, settings.description) else destination.display_repair = settings end
end
factorissimo.copy_overlay_between_factory_buildings = copy_overlay_between_factory_buildings

-- The icons follow the controller as soon as its settings are edited or pasted.
local function update_overlay_of_controller(entity)
    if not (entity and entity.valid and entity.name == "factory-overlay-controller") then return end
    local factory = remote_api.find_surrounding_factory(entity.surface, entity.position)
    if factory and factory.inside_overlay_controller == entity then update_overlay(factory) end
end

-- A blueprint can update an existing controller without opening its GUI or changing a slot.
factorissimo.on_event({defines.events.on_gui_closed, defines.events.on_blueprint_settings_pasted}, function(event)
    update_overlay_of_controller(event.entity)
end)

factorissimo.on_event(defines.events.on_entity_logistic_slot_changed, function(event)
    local entity, section = event.entity, event.section
    if not (entity and entity.valid) then return end
    update_overlay_of_controller(entity)
    if not (section and section.valid and section.group ~= "") then return end
    -- Another combinator can edit a shared section. Visit only members of that
    -- group on the same force, not every factory or every controller on the map.
    local group = entity.force.get_logistic_group(section.group, defines.logistic_group_type.with_trash)
    if not group then return end
    local seen = {}
    for _, member in ipairs(group.members) do
        local owner = member.valid and member.owner
        if owner and owner.valid and owner ~= entity and owner.name == "factory-overlay-controller" and not seen[owner.unit_number] then
            seen[owner.unit_number] = true
            update_overlay_of_controller(owner)
        end
    end
end)

factorissimo.on_event(defines.events.on_entity_settings_pasted, function(event)
    update_overlay_of_controller(event.destination)
end)
