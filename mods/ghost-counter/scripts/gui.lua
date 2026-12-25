local Requests = require("scripts.requests")
local stop_unused_monitoring = require("scripts/core")
local sync_ghost_monitoring = require("scripts/events")
Gui = {}

---Toggles mod GUI on or off
---@param player_index uint Player index
---@param state boolean true -> on, false -> off
function Gui.toggle(player_index, state)
    local playerdata = get_make_playerdata(player_index)
    if state == nil then state = not playerdata.is_active end

    if state then
        playerdata.is_active = true

        -- Create mod gui and register event handler
        Gui.make_gui(player_index)
        register_inventory_monitoring(true)
        register_logistics_monitoring(true)
    else
        playerdata.is_active = false

        if not next(playerdata.logistic_requests) then
            playerdata.job.area = {}
            playerdata.job.ghosts = {}
            playerdata.job.requests = {}
            playerdata.job.requests_sorted = {}
            sync_ghost_monitoring(player_index)
        end -- Keep the selected orders while their temporary requests are still monitored.

        -- Destroy mod GUI and remove references to it
        if playerdata.gui.root and playerdata.gui.root.valid then
            local last_location = playerdata.gui.root.location --[[@as GuiLocation.0]]
            playerdata.gui.root.destroy()
            playerdata.gui = {last_location=last_location}
        end

        stop_unused_monitoring()
    end
end

---Make mod GUI
---@param player_index uint Player index
function Gui.make_gui(player_index)
    local playerdata = get_make_playerdata(player_index)
    local screen = playerdata.luaplayer.gui.screen
    local window_loc_x, window_loc_y

    -- Restore previous saved location, if any
    if playerdata.gui.last_location then
        local location = playerdata.gui.last_location
        local resolution = playerdata.luaplayer.display_resolution

        window_loc_x = location.x >= 0 and location.x < resolution.width and location.x or nil
        window_loc_y = location.y >= 0 and location.y < resolution.height and location.y or nil
    end

    -- Destory existing mod GUI if one exists
    if screen[NAME.gui.root_frame] then
        local location = screen[NAME.gui.root_frame].location
        window_loc_x, window_loc_y = location.x, location.y
        screen[NAME.gui.root_frame].destroy()
    end

    playerdata.gui.root = screen.add{
        type="frame",
        name=NAME.gui.root_frame,
        direction="vertical",
        style=NAME.style.root_frame
    }

    do
        local resolution = playerdata.luaplayer.display_resolution
        local scale = playerdata.luaplayer.display_scale
        local x = math.max(0, math.min(window_loc_x or 50, resolution.width - 450 * scale))
        local y = math.max(0, math.min(window_loc_y or resolution.height / 2 - 300 * scale, resolution.height - 70 * scale))
        playerdata.gui.root.location = {x, y}
    end

    -- Create title bar
    local titlebar_flow = playerdata.gui.root.add{
        type="flow",
        direction="horizontal",
        style=NAME.style.titlebar_flow
    }
    titlebar_flow.drag_target = playerdata.gui.root
    titlebar_flow.add{
        type="label",
        caption={"shortcut.make-ghost-counter"},
        ignored_by_interaction=true,
        style="frame_title"
    }
    titlebar_flow.add{
        type="empty-widget",
        ignored_by_interaction=true,
        style=NAME.style.titlebar_space_header
    }

    local hide_empty = playerdata.options.hide_empty_requests
    titlebar_flow.add{
        type="sprite-button",
        name=NAME.gui.hide_empty_button,
        tooltip={"ghost-counter-gui.hide-empty-requests-tooltip"},
        sprite=hide_empty and NAME.sprite.hide_empty_black or NAME.sprite.hide_empty_white,
        -- hovered_sprite=NAME.sprite.hide_empty_black,
        -- clicked_sprite=hide_empty and NAME.sprite.hide_empty_white or NAME.sprite.hide_empty_black,
        style=hide_empty and NAME.style.titlebar_button_active or NAME.style.titlebar_button
    }
    titlebar_flow.add{
        type="sprite-button",
        name=NAME.gui.close_button,
        sprite="utility/close",
        -- hovered_sprite="utility/close_black",
        -- clicked_sprite="utility/close_black",
        tooltip={"ghost-counter-gui.close-button-tooltip"},
        style="close_button"
    }

    local deep_frame = playerdata.gui.root.add{
        type="frame",
        direction="vertical",
        style=NAME.style.inside_deep_frame
    }

    local toolbar = deep_frame.add{
        type="frame",
        direction="horizontal",
        style=NAME.style.topbar_frame
    }
    toolbar.add{
        type="sprite-button",
        name=NAME.gui.get_signals_button,
        sprite=NAME.sprite.get_signals_white,
        hovered_sprite=NAME.sprite.get_signals_black,
        clicked_sprite=NAME.sprite.get_signals_black,
        tooltip={"ghost-counter-gui.get-signals-tooltip"},
        style=NAME.style.get_signals_button
    }
    toolbar.add{
        type="empty-widget",
        style=NAME.style.topbar_space
    }
    toolbar.add{
        type="sprite-button",
        name=NAME.gui.craft_all_button,
        sprite=NAME.sprite.craft_all_white,
        hovered_sprite=NAME.sprite.craft_all_black,
        clicked_sprite=NAME.sprite.craft_all_black,
        tooltip={"ghost-counter-gui.craft-all-tooltip"},
        style=NAME.style.get_signals_button
    }
    toolbar.add{
        type="button",
        name=NAME.gui.request_all_button,
        caption={"ghost-counter-gui.request-all-caption"},
        tooltip={"ghost-counter-gui.request-all-tooltip"},
        style=NAME.style.ghost_request_all_button
    }
    toolbar.add{
        type="sprite-button",
        name=NAME.gui.cancel_all_button,
        sprite=NAME.sprite.cancel_white,
        hovered_sprite=NAME.sprite.cancel_black,
        clicked_sprite=NAME.sprite.cancel_black,
        tooltip={"ghost-counter-gui.cancel-all-tooltip"},
        style=NAME.style.ghost_cancel_all_button
    }

    playerdata.gui.requests_container = deep_frame.add{
        type="scroll-pane",
        name=NAME.gui.scroll_pane,
        style=NAME.style.scroll_pane
    }

    Gui.make_list(player_index)
end

---Creates the list of request frames in the GUI
---@param player_index uint Player index
function Gui.make_list(player_index)
    local playerdata = get_make_playerdata(player_index)

    local quality_feature = script.feature_flags.quality

    -- Create a new row frame for each request
    playerdata.gui.requests = {}
    if playerdata.job.needs_sort then
        playerdata.job.requests_sorted = sort_requests(playerdata.job.requests)
        playerdata.job.needs_sort = nil
    end
    for _, request in ipairs(playerdata.job.requests_sorted) do
        Gui.make_row(player_index, request, quality_feature)
    end
end

---Returns request button properties based on request fulfillment and other criteria
---@param request table `request` table
---@param one_time_request table `playerdata.logistic_requests[request.name]`
---@return boolean enabled Whehter button should be enabled
---@return string style Style that should be applied to the button
---@return LocalisedString tooltip Tooltip shown for button
function make_request_button_properties(request, one_time_request)
    local requested = request.requested or 0

    local enabled = one_time_request ~= nil or requested < request.count
    local style = (one_time_request or not enabled) and NAME.style.ghost_request_active_button or NAME.style.ghost_request_button

    local str = "[item=" .. request.name .. "] "

    local tooltip
    if one_time_request then
        tooltip = {"ghost-counter-gui.unset-temporary-request-tooltip"}
    elseif enabled then
        tooltip = {"ghost-counter-gui.set-temporary-request-tooltip", request.count, str}
    else
        tooltip = {"ghost-counter-gui.existing-logistic-request-tooltip"}
    end

    return enabled, style, tooltip
end

---Updates the list of request frames in the GUI
---@param player_index uint Player index
function Gui.update_list(player_index)
    local playerdata = get_make_playerdata(player_index)
    if not playerdata.is_active then return end
    local gui, job = playerdata.gui, playerdata.job
    if not (gui.root and gui.root.valid and gui.requests_container and gui.requests_container.valid and gui.requests) then
        Gui.make_gui(player_index)
        return
    end
    if job.needs_sort then
        job.requests_sorted = sort_requests(job.requests)
        job.needs_sort = nil
        -- Coalesce a whole batch of destroyed ghosts or changed upgrades. Keep
        -- existing rows and the scroll pane; only move children out of order.
        local pane, at = gui.requests_container, {}
        local rows = pane.children
        for i, row in ipairs(rows) do at[row.index] = i end
        for i, request in ipairs(job.requests_sorted) do
            local key = request.name .. "+" .. request.quality
            local row = gui.requests[key]
            if not (row and row.valid) then
                Gui.make_row(player_index, request, script.feature_flags.quality)
                row = gui.requests[key]
                rows[#rows + 1] = row
                at[row.index] = #rows
            end
            local j = at[row.index]
            if i ~= j then
                pane.swap_children(i, j)
                at[rows[i].index], at[row.index] = j, i
                rows[i], rows[j] = row, rows[i]
            end
        end
    end
    local indices = script.feature_flags.quality and
        {count=1, sprite=2, quality=3, label=4, inventory=5, request=6} or
        {count=1, sprite=2, label=3, inventory=4, request=5}

    -- Update gui elements with new values
    for name_and_quality, frame in pairs(playerdata.gui.requests) do
        local request = playerdata.job.requests[name_and_quality]

        if request.count > 0 or not playerdata.options.hide_empty_requests then
            frame.visible = true
            -- Update ghost count
            frame.children[indices.count].caption = request.count

            -- Update amont in inventory
            frame.children[indices.inventory].caption = request.inventory

            -- Calculate amount missing
            local diff = request.count - request.inventory

            -- If amount needed exceeds amount in inventory, show request button
            local request_element = frame.children[indices.request]
            if diff > 0 then
                local enabled, style, tooltip = make_request_button_properties(request,
                                           playerdata.logistic_requests[name_and_quality])

                if request_element.type == "button" then
                    request_element.enabled = enabled
                    request_element.style = style
                    request_element.caption = diff
                    request_element.tooltip = tooltip
                else
                    frame.children[indices.request].destroy()
                    frame.add{
                        type="button",
                        caption=diff,
                        enabled=enabled,
                        style=style,
                        tooltip=tooltip,
                        tags={ghost_counter_request=request.name, ghost_counter_quality=request.quality}
                    }
                end
                -- Otherwise create request-fulfilled checkmark previous element was a request button
            elseif request_element.type == "button" then
                request_element.destroy()

                local sprite_container = frame.add{
                    type="flow",
                    direction="horizontal",
                    style=NAME.style.ghost_request_fulfilled_flow
                }
                sprite_container.add{
                    type="sprite",
                    sprite="utility/check_mark_white",
                    resize_to_sprite=false,
                    style=NAME.style.ghost_request_fulfilled_sprite
                }
            end
        else
            frame.visible = false
        end
    end
end

---Generates the row frame for a given request table
---@param player_index uint Player index
---@param request table `request` table, containing name, count, inventory, etc.
---@param quality_feature boolean Whether or not quality is enabled
function Gui.make_row(player_index, request, quality_feature)
    local playerdata = get_make_playerdata(player_index)
    local parent = playerdata.gui.requests_container

    local localized_name = prototypes.item[request.name].localised_name
    local name_and_quality = request.name .. "+" .. request.quality

    -- Row frame
    local frame = parent.add{type="frame", direction="horizontal", style=NAME.style.row_frame}
    playerdata.gui.requests[name_and_quality] = frame

    -- Ghost (item) count
    frame.add{type="label", caption=request.count, style=NAME.style.ghost_number_label}

    -- Item sprite
    frame.add{
        type="sprite",
        sprite="item/" .. request.name,
        resize_to_sprite=false,
        style=NAME.style.ghost_sprite
    }

    -- Quality sprite
    if quality_feature then
        frame.add{
            type="sprite",
            sprite="quality/" .. request.quality,
            tooltip=prototypes.quality[request.quality].localised_name,
            resize_to_sprite=false,
            style=NAME.style.ghost_sprite
        }
    end

    -- Item or tile localized name
    frame.add{
        type="label",
        caption=localized_name,
        style=quality_feature and NAME.style.ghost_name_label or NAME.style.ghost_name_wide_label
    }

    -- Amount in inventory
    frame.add{type="label", caption=request.inventory, style=NAME.style.inventory_number_label}

    -- Calculate amount missing
    local diff = request.count - request.inventory

    -- Show one-time request logistic button
    if diff > 0 then
        local enabled, style, tooltip = make_request_button_properties(request,
                                   playerdata.logistic_requests[name_and_quality])

        frame.add{
            type="button",
            caption=diff,
            enabled=enabled,
            style=style,
            tooltip=tooltip,
            tags={ghost_counter_request=request.name, ghost_counter_quality=request.quality}
        }
    else -- Show request fulfilled sprite
        local sprite_container = frame.add{
            type="flow",
            direction="horizontal",
            style=NAME.style.ghost_request_fulfilled_flow
        }
        sprite_container.add{
            type="sprite",
            sprite="utility/check_mark_white",
            resize_to_sprite=false,
            style=NAME.style.ghost_request_fulfilled_sprite
        }
    end

    -- Hide frame if ghost count is 0 and player toggled hide empty requests
    frame.visible = request.count > 0 or not playerdata.options.hide_empty_requests and true or
                        false
end

---Event handler for GUI button clicks
---@param event EventData.on_gui_click Event table
function Gui.on_gui_click(event)
    local player_index = event.player_index
    local element = event.element
    if not (element and element.valid and element.get_mod() == script.mod_name) then return end
    local element_name = element.name

    if element.name == NAME.gui.close_button then
        -- Close button
        Gui.toggle(player_index, false)
    elseif element.tags and element.tags.ghost_counter_request then
        -- One-time logistic request/craft button
        local playerdata = get_make_playerdata(player_index)
        local request_name = element.tags.ghost_counter_request .. "+" .. element.tags.ghost_counter_quality --[[@as string]]
        if event.shift == true then
            update_inventory_info(player_index)
            local request = playerdata.job.requests[request_name]
            if request then
                local result, crafted = craft_request(event.player_index, request)
                local player = game.get_player(player_index) --[[@as LuaPlayer]]
                if result == "no-crafts-needed" then
                    player.create_local_flying_text{
                        text={"ghost-counter-message.crafts-not-needed"},
                        create_at_cursor=true
                    }
                elseif result == "attempted" and crafted == 0 then
                    player.create_local_flying_text{
                        text={"ghost-counter-message.crafts-attempted-none"},
                        create_at_cursor=true
                    }
                elseif result == "cannot-craft-quality" then
                    player.create_local_flying_text{
                        text={"ghost-counter-message.crafts-attempted-quality"},
                        create_at_cursor=true
                    }
                end
            end
        else
            if Requests.claimed(playerdata, request_name) then
                clear_one_time_request(player_index, request_name)
            else
                make_one_time_logistic_request(player_index, request_name)
            end
            Gui.update_list(player_index)
        end
    elseif element_name == NAME.gui.hide_empty_button then
        local playerdata = get_make_playerdata(player_index)
        local new_state = not playerdata.options.hide_empty_requests
        playerdata.options.hide_empty_requests = new_state

        element.style = new_state and NAME.style.titlebar_button_active or
                            NAME.style.titlebar_button
        element.sprite = new_state and NAME.sprite.hide_empty_black or NAME.sprite.hide_empty_white
        element.clicked_sprite = new_state and NAME.sprite.hide_empty_white or
                                     NAME.sprite.hide_empty_black

        Gui.update_list(player_index)
    elseif element_name == NAME.gui.get_signals_button then
        make_combinator_blueprint(event.player_index)
    elseif element_name == NAME.gui.craft_all_button then
        local playerdata = get_make_playerdata(player_index)
        update_inventory_info(player_index)
        for _, request in pairs(playerdata.job.requests) do
            craft_request(player_index, request)
        end
    elseif element_name == NAME.gui.request_all_button then
        make_one_time_logistic_request(player_index)
        Gui.update_list(player_index)
    elseif element_name == NAME.gui.cancel_all_button then
        cancel_all_one_time_requests(player_index)

        Gui.update_list(player_index)
    end
end
script.on_event(defines.events.on_gui_click, Gui.on_gui_click)
