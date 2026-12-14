local find_surrounding_factory = remote_api.find_surrounding_factory

factorissimo.on_event(factorissimo.events.on_init(), function()
    storage.fancy_preview_active = storage.fancy_preview_active or {}
end)

local PREVIEW_MODE_SETTING = "Factorissimo2-factory-preview-mode"
local LIGHTS = "factory-interior-upgrade-lights"

-- Per-player preview mode. Derived only from the map settings and dropped when the setting changes,
-- so it is the same on every client.
local preview_mode_cache = {}
local function preview_mode(player)
    local index = player.index
    local mode = preview_mode_cache[index]
    if not mode then
        mode = settings.get_player_settings(player)[PREVIEW_MODE_SETTING].value
        preview_mode_cache[index] = mode
    end
    return mode
end

local function new_frame(player, name)
    local frame = player.gui.screen.add {type = "frame", name = name, style = "invisible_frame", auto_center = false}
    frame.style.padding = 0
    frame.style.margin = 0
    frame.ignored_by_interaction = true
    frame.style.horizontal_align = "center"
    frame.style.vertical_align = "center"
    frame.visible = false
    return frame
end

local function get_camera_frame(player)
    return player.gui.screen.factory_camera_frame or new_frame(player, "factory_camera_frame")
end

local function get_minimap_frame(player)
    return player.gui.screen.factory_minimap_frame or new_frame(player, "factory_minimap_frame")
end

local function show_frame(frame)
    if not frame.visible then
        frame.visible = true
        frame.bring_to_front()
    end
end

local function minimap_dimensions(player)
    local size = 240

    if player.controller_type == defines.controllers.remote then
        return {
            size = size,
            x = player.display_resolution.width - (8 + size + 12) * player.display_scale,
            y = (40 + 144) * player.display_scale
        }
    end

    return {
        size = size,
        x = player.display_resolution.width - (8 + size) * player.display_scale,
        y = 144 * player.display_scale
    }
end

-- A cease-fire (or neutral force) is not a grant. Viewing is independent of
-- entry, renaming and ownership; two different forces must be explicit allies.
local function may_view(player, factory)
    local owner = factory and factory.force
    if not (owner and owner.valid and factory.layout and not factory.removing) then return false end
    if factory.built and not (factory.building and factory.building.valid and factory.building.force == owner) then return false end
    local viewer = player.force
    return viewer == owner or (owner.get_friend(viewer) and viewer.get_friend(owner))
end

local unset_camera
local function track_preview(player, factory, parent)
    storage.factory_preview_targets = storage.factory_preview_targets or {}
    storage.factory_preview_targets[player.index] = {id = factory.id, parent = parent and parent.id}
end

local function update_camera(player)
    local camera_frame = player.gui.screen.factory_camera_frame
    if not camera_frame or not camera_frame.visible then return end
    local selected = player.selected
    if not (selected and selected.valid and has_layout(selected.name)) then unset_camera(player); return end
    local factory = storage.factories_by_entity[selected.unit_number]
    if not may_view(player, factory) or factory.inactive or factory.building ~= selected then unset_camera(player); return end
    -- Screen pixels per tile are 32 * zoom * display_density_scale: since 2.0.7 the world view is scaled by the
    -- display density on high-DPI Windows displays like on Retina (4K with Windows scaling 150-200 %).
    -- Without the density factor the preview was drawn smaller and shifted towards the screen centre there.
    local density = player.display_density_scale
    local zoom = player.zoom * density
    local display_resolution = player.display_resolution
    local display_scale = player.display_scale

    local selected_position = selected.position
    local render_position = player.render_position
    local left_margin = (selected_position.x - render_position.x) * zoom * 32
    local top_margin = (selected_position.y - render_position.y) * zoom * 32
    local preview_size_world = (factory.layout.outside_size * 32 - 32)
    local preview_size_screen = preview_size_world * zoom

    local camera = camera_frame.factory_camera
    if not camera then return end
    local x = left_margin + display_resolution.width / 2 - preview_size_screen / 2
    local y = top_margin + display_resolution.height / 2 - preview_size_screen / 2
    local size = preview_size_screen / display_scale
    local camera_zoom = preview_size_world / (factory.layout.inside_size + 2) * zoom / 32 / density

    -- Keep tracking movement/zoom every tick, but avoid writing the same GUI values.
    local active, index = storage.fancy_preview_active, player.index
    local last = active[index]
    if type(last) ~= "table" or last.camera ~= camera then
        last = {camera = camera}
        active[index] = last
    end
    if last.x ~= x or last.y ~= y then
        camera_frame.location = {x, y}
        last.x, last.y = x, y
    end
    if last.size ~= size then
        camera.style.width = size
        camera.style.height = size
        last.size = size
    end
    if last.zoom ~= camera_zoom then
        camera.zoom = camera_zoom
        last.zoom = camera_zoom
    end
end

local function set_camera(player, factory)
    local tech = player.force.technologies[LIGHTS]
    if not (tech and tech.researched) then return false end

    if not may_view(player, factory) or factory.inactive then return false end
    local inside_surface = factory.inside_surface
    if not (inside_surface and inside_surface.valid) then return false end
    local active = storage.fancy_preview_active
    active[player.index] = active[player.index] or true
    track_preview(player, factory)

    local position = {x = factory.inside_x, y = factory.inside_y}

    local camera_frame = get_camera_frame(player)
    local camera = camera_frame.factory_camera
    if not camera then
        camera = camera_frame.add {type = "camera", name = "factory_camera", position = position}
        camera.style.margin = 0
        camera.style.padding = 0
        camera.style.horizontally_stretchable = false
        camera.style.vertically_stretchable = false
        camera.ignored_by_interaction = true
    end

    camera.position = position
    camera.surface_index = inside_surface.index
    show_frame(camera_frame)

    update_camera(player)
    return true
end

factorissimo.on_event(defines.events.on_player_changed_position, function(event)
    -- the normal on_tick check does not run in editor mode. check for game paused
    if game.tick_paused then
        local player = game.get_player(event.player_index)
        update_camera(player)
    end
end)

factorissimo.on_event(defines.events.on_tick, function()
    local active = storage.fancy_preview_active
    if not next(active) then return end
    for player_index in pairs(active) do
        local player = game.get_player(player_index)
        if player and player.connected then
            update_camera(player)
        else
            active[player_index] = nil
        end
    end
end)

local function set_minimap(player, factory, inside)
    if not may_view(player, factory) then return false end
    local inside_surface = factory.inside_surface
    local outside_surface = factory.outside_surface
    if not (inside_surface and inside_surface.valid) then return false end
    local parent
    if not inside then
        if not (factory.built and outside_surface and outside_surface.valid) then return false end
        parent = find_surrounding_factory(outside_surface, {factory.outside_x, factory.outside_y})
        if parent and not may_view(player, parent) then return false end
    end
    track_preview(player, factory, parent)

    local dimensions = minimap_dimensions(player)

    local position, surface_index, zoom
    if inside then
        position = {x = factory.inside_x, y = factory.inside_y}
        surface_index = inside_surface.index
        zoom = (dimensions.size / 32) / (factory.layout.inside_size + 8) * player.display_scale / player.display_density_scale
    else
        position = {x = factory.outside_x, y = factory.outside_y}
        surface_index = outside_surface.index
        zoom = (dimensions.size / 32) / (factory.layout.outside_size + 8) * player.display_scale / player.display_density_scale
    end
    local minimap_frame = get_minimap_frame(player)
    minimap_frame.location = {dimensions.x, dimensions.y}

    local camera = minimap_frame.factory_camera
    if not camera then
        camera = minimap_frame.add {type = "camera", name = "factory_camera", position = position, surface_index = surface_index, zoom = zoom}
        camera.style.margin = 0
        camera.style.padding = 0
        camera.style.horizontally_stretchable = false
        camera.style.vertically_stretchable = false
        camera.ignored_by_interaction = true
    end

    camera.position = position
    camera.surface_index = surface_index
    camera.zoom = zoom
    camera.style.width = dimensions.size
    camera.style.height = dimensions.size
    if player.minimap_enabled then
        show_frame(minimap_frame)
    else
        minimap_frame.visible = false
    end
    return true
end

local function hide_frame(frame)
    if frame and frame.visible then frame.visible = false end
end

unset_camera = function(player)
    if storage.factory_preview_targets then storage.factory_preview_targets[player.index] = nil end
    storage.fancy_preview_active[player.index] = nil
    local screen = player.gui.screen
    hide_frame(screen.factory_camera_frame)
    hide_frame(screen.factory_minimap_frame)
end

-- Revoke existing fancy previews on research loss without polling technology every tick.
factorissimo.on_event({defines.events.on_research_reversed, defines.events.on_force_reset,
    defines.events.on_technology_effects_reset}, function(event)
    local active, research = storage.fancy_preview_active, event.research
    if not active or not next(active) or (research and research.name ~= LIGHTS) then return end
    local force = research and research.force or event.force
    local tech = force.technologies[LIGHTS]
    if tech and tech.researched then return end
    for index in pairs(active) do
        local player = game.get_player(index)
        if player and player.force == force then unset_camera(player) end
    end
end)

local saved_factory_of_stack = factorissimo.saved_factory_of_stack

local function update_factory_preview(player)
    local mode = preview_mode(player)

    if mode == "off" then
        unset_camera(player)
        return
    end

    local factory = saved_factory_of_stack(player.cursor_stack)
    if factory then
        if set_minimap(player, factory, true) then
            storage.fancy_preview_active[player.index] = nil
            hide_frame(player.gui.screen.factory_camera_frame)
            return
        end
    end

    factory = nil
    local selected = player.selected
    if selected and selected.valid then
        local inside = true
        local fancy = false
        local selected_type = selected.type
        if selected.name == "factory-power-pole" then
            factory = find_surrounding_factory(selected.surface, selected.position)
            inside = false
        elseif selected_type == "item-entity" then
            factory = saved_factory_of_stack(selected.stack)
        elseif selected_type == "construction-robot" or selected_type == "logistic-robot" then
            local inventory = selected.get_inventory(defines.inventory.robot_cargo)
            if inventory and #inventory >= 1 then
                factory = saved_factory_of_stack(inventory[1])
            end
        elseif selected_type == BUILDING_TYPE then
            factory = storage.factories_by_entity[selected.unit_number]
            fancy = mode == "fancy"
        end

        if may_view(player, factory) then
            factorissimo.update_overlay(factory)
            if fancy then
                hide_frame(player.gui.screen.factory_minimap_frame)
                if set_camera(player, factory) then return end
            elseif set_minimap(player, factory, inside) then
                storage.fancy_preview_active[player.index] = nil
                hide_frame(player.gui.screen.factory_camera_frame)
                return
            end
        end
    end
    unset_camera(player)
end
factorissimo.update_factory_preview = update_factory_preview

local function check_remote(player, removed)
    local views = storage.factory_remote_views
    local id = views and views[player.index]
    if not id then return end
    local target = storage.factories[id]
    if player.controller_type ~= defines.controllers.remote or not target or target.inside_surface ~= player.surface
        or find_surrounding_factory(player.surface, player.position) ~= target then
        views[player.index] = nil -- the player already moved elsewhere
    elseif removed == id or not may_view(player, target) then
        views[player.index] = nil
        player.exit_remote_view()
        -- The engine can refuse exit on a platform or in flight. Move only the
        -- remote camera, and only if it is still looking at the revoked room.
        if player.valid and not views[player.index] and player.controller_type == defines.controllers.remote
            and target.inside_surface == player.surface
            and find_surrounding_factory(player.surface, player.position) == target then
            player.set_controller {type = defines.controllers.remote, surface = player.physical_surface, position = player.physical_position}
        end
    end
end

function factorissimo.revoke_factory_views(id)
    for index, target in pairs(storage.factory_preview_targets or {}) do
        if target.id == id or target.parent == id then
            local player = game.get_player(index)
            if player then unset_camera(player) else storage.factory_preview_targets[index] = nil end
        end
    end
    for index, target in pairs(storage.factory_remote_views or {}) do
        if target == id then
            local player = game.get_player(index)
            if player then check_remote(player, id) else storage.factory_remote_views[index] = nil end
        end
    end
end

local function refresh_player_preview(event)
    local player = game.get_player(event.player_index)
    if not player then return end
    check_remote(player)
    if player.valid then update_factory_preview(player) end
end

function factorissimo.refresh_view_permissions()
    for _, player in pairs(game.connected_players) do
        check_remote(player)
        if player.valid then update_factory_preview(player) end
    end
end
factorissimo.on_event({defines.events.on_force_friends_changed, defines.events.on_forces_merged}, function()
    factorissimo.refresh_view_permissions()
end)

factorissimo.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
    if event.setting ~= PREVIEW_MODE_SETTING then return end
    if event.player_index then
        preview_mode_cache[event.player_index] = nil
        refresh_player_preview(event)
    else
        preview_mode_cache = {}
        for _, player in pairs(game.connected_players) do update_factory_preview(player) end
    end
end)

factorissimo.on_event({
    defines.events.on_selected_entity_changed,
    defines.events.on_player_cursor_stack_changed,
    defines.events.on_player_display_resolution_changed,
    defines.events.on_player_display_scale_changed,
    defines.events.on_player_display_density_scale_changed,
    defines.events.on_player_controller_changed,
    defines.events.on_player_changed_force,
    defines.events.on_player_changed_surface,
    defines.events.on_player_joined_game
}, refresh_player_preview)

factorissimo.on_event({defines.events.on_player_left_game, defines.events.on_player_removed}, function(event)
    preview_mode_cache[event.player_index] = nil
    if storage.factory_preview_targets then storage.factory_preview_targets[event.player_index] = nil end
    if event.name == defines.events.on_player_removed and storage.factory_remote_views then storage.factory_remote_views[event.player_index] = nil end
    local player = game.get_player(event.player_index)
    if player then unset_camera(player) else storage.fancy_preview_active[event.player_index] = nil end
end)

local god_controllers = {
    [defines.controllers.god] = true,
    [defines.controllers.editor] = true,
    [defines.controllers.spectator] = true,
}
local function camera_teleport(player, surface, position)
    if not (surface and surface.valid) then return end
    local target = find_surrounding_factory(surface, position)
    if target and not may_view(player, target) then return end
    local old_controller = player.controller_type

    if god_controllers[old_controller] then
        player.teleport(position, surface, true, false)
        return
    end

    local opened = player.opened
    player.set_controller {
        type = defines.controllers.remote,
        position = position,
        surface = surface
    }
    if not player.valid then return end
    storage.factory_remote_views = storage.factory_remote_views or {}
    -- A redirect must not replace a newer room binding or close a newly opened window.
    local here = player.position
    if player.controller_type ~= defines.controllers.remote or player.surface ~= surface
        or find_surrounding_factory(player.surface, here) ~= target
        or (not target and (here.x ~= (position.x or position[1]) or here.y ~= (position.y or position[2]))) then
        check_remote(player)
        return
    end
    storage.factory_remote_views[player.index] = target and target.id
    if target and not may_view(player, target) then check_remote(player); return end
    player.zoom = 0.6
    if player.opened == opened then player.opened = nil end
end
factorissimo.camera_teleport = camera_teleport

local function open_outside_in_remote_view(player, pole)
    local factory = find_surrounding_factory(pole.surface, pole.position)
    if not (factory and factory._inside_power_pole == pole) then
        factory = nil
        for _, candidate in pairs(storage.factories) do
            if candidate._inside_power_pole == pole then
                factory = candidate
                break
            end
        end
    end
    if not (may_view(player, factory) and factory.built and factory.outside_surface and factory.outside_surface.valid) then return end

    local teleport_position = {x = factory.outside_x, y = factory.outside_y}

    local recursive_parent = find_surrounding_factory(factory.outside_surface, teleport_position)
    if recursive_parent then
        if not may_view(player, recursive_parent) then return end
        teleport_position = {recursive_parent.inside_x, recursive_parent.inside_y}
    end

    factorissimo.update_overlay(factory)
    camera_teleport(player, factory.outside_surface, teleport_position)
end

factorissimo.on_event("factory-open-outside-surface-to-remote-view", function(event)
    local player = game.get_player(event.player_index)
    local entity = player.selected
    if not entity or not entity.valid then return end

    if entity.name == "factory-power-pole" then -- teleport the camera to the outside of the factory
        open_outside_in_remote_view(player, entity)
        return
    end

    local factory = remote_api.get_factory_by_entity(entity)
    if not may_view(player, factory) or not (factory.inside_surface and factory.inside_surface.valid) then return end

    local teleport_position = {factory.inside_x, factory.inside_y}
    camera_teleport(player, factory.inside_surface, teleport_position)
end)
