local SurfacePropsGUI = {}

SurfacePropsGUI.name = BPSB.pfx .. "surface-props-gui"
SurfacePropsGUI.pfx = SurfacePropsGUI.name .. "-"

SurfacePropsGUI.dayNightTab = SurfacePropsGUI.pfx .. "day-night-tab"
SurfacePropsGUI.forcedDaytimeCheckbox = SurfacePropsGUI.pfx .. "forced-daytime"
SurfacePropsGUI.daytimeSlider = SurfacePropsGUI.pfx .. "daytime-slider"

SurfacePropsGUI.propertyTab = SurfacePropsGUI.pfx .. "property-tab"
SurfacePropsGUI.propertyIgnored = SurfacePropsGUI.pfx .. "property-ignore-conditions"
SurfacePropsGUI.propertyPresets = {}
SurfacePropsGUI.propertyPresetDefault = SurfacePropsGUI.pfx .. "property-preset-default"
SurfacePropsGUI.propertyPresetDropDown = SurfacePropsGUI.pfx .. "property-preset-drop-down"
SurfacePropsGUI.propertyPresetReset = SurfacePropsGUI.pfx .. "property-preset-reset"
SurfacePropsGUI.propertyTable = SurfacePropsGUI.pfx .. "property-table"
SurfacePropsGUI.propertyTag = SurfacePropsGUI.pfx .. "property"
SurfacePropsGUI.propertiesWithNoRuntimeEffect = {
    ["solar-power"] = true,
    ["day-night-cycle"] = true,
}

SurfacePropsGUI.miscTab = SurfacePropsGUI.pfx .. "miscellaneous-tab"
SurfacePropsGUI.globalElectricNetworkCheckbox = SurfacePropsGUI.pfx .. "global-eletric-network-checkbox"
SurfacePropsGUI.equipmentBlueprintInput = SurfacePropsGUI.pfx .. "equipment-blueprint-input"
SurfacePropsGUI.equipmentBlueprintTag = SurfacePropsGUI.pfx .. "equipment-blueprint"

SurfacePropsGUI.cancel = SurfacePropsGUI.pfx .. "cancel"
SurfacePropsGUI.confirm = SurfacePropsGUI.pfx .. "confirm"

function SurfacePropsGUI.InitPresets()
    SurfacePropsGUI.propertyPresets = {}
    local function addPropertyValues(preset, source)
        for propId, prop in pairs(prototypes.surface_property) do
            if not SurfacePropsGUI.propertiesWithNoRuntimeEffect[propId] then
                preset.propValues[propId] = source[propId] or prop.default_value
            end
        end
    end

    local defaults = {
        name = { "gui." .. SurfacePropsGUI.propertyPresetDefault },
        propValues = {},
    }
    addPropertyValues(defaults, {})
    table.insert(SurfacePropsGUI.propertyPresets, defaults)

    for _, location in pairs(prototypes.space_location) do
        if not location.hidden and location.surface_properties then
            local preset = {
                name = {
                    "",
                    "[img=space-location/" .. location.name .. "]",
                    " ",
                    location.localised_name,
                },
                propValues = {},
            }
            addPropertyValues(preset, location.surface_properties)
            table.insert(SurfacePropsGUI.propertyPresets, preset)
        end
    end

    for _, surface in pairs(prototypes.surface) do
        if not surface.hidden and surface.surface_properties then
            local preset = {
                name = {
                    "",
                    "[img=surface/" .. surface.name .. "]",
                    " ",
                    surface.localised_name,
                },
                propValues = {},
            }
            addPropertyValues(preset, surface.surface_properties)
            table.insert(SurfacePropsGUI.propertyPresets, preset)
        end
    end
end

---@param player LuaPlayer
function SurfacePropsGUI.IsOpen(player)
    return player and player.valid and player.gui.screen[SurfacePropsGUI.name] ~= nil
end

-- FindByName is for our own tree. A GUI event may be raised by any mod and
-- can survive a controller switch, so names alone are not authorization.
local function owns(player, element)
    if not (SurfacePropsGUI.IsOpen(player) and element and element.valid) then return false end
    local frame = player.gui.screen[SurfacePropsGUI.name]
    if player.opened ~= frame then return false end
    local node = element
    while node and node ~= frame do node = node.parent end
    return node == frame
end

local function active_lab(player, frame)
    local surface, tags = player.surface, frame.tags
    if tags.surface_index ~= surface.index or not Lab.GetActorRole(player, surface) then return end
    local lab = Lab.Registered(surface)
    if lab and tags.force == lab.forceName and tags.sandbox_force == lab.sandboxForceName then return lab end
end

---@param pane LuaGuiElement
---@param surface LuaSurface
local function AddDayNightTab(pane, surface)
    local tab = pane.add {
        type = "tab",
        caption = { "gui." .. SurfacePropsGUI.dayNightTab }
    }

    local innerFrame = pane.add {
        type = "scroll-pane",
        direction = "vertical",
        style = BPSB.pfx .. "tab-scroll-pane",
    }

    local daylightFlow = innerFrame.add {
        type = "flow",
        direction = "horizontal",
        style = BPSB.pfx .. "centered-horizontal-flow",
    }

    daylightFlow.add {
        type = "checkbox",
        name = SurfacePropsGUI.forcedDaytimeCheckbox,
        caption = { "gui." .. SurfacePropsGUI.daytimeSlider },
        tooltip = { "gui." .. SurfacePropsGUI.forcedDaytimeCheckbox },
        state = surface.freeze_daytime,
    }

    local slider = daylightFlow.add {
        type = "slider", name = SurfacePropsGUI.daytimeSlider,
        value = math.min(surface.daytime, 0.975), minimum_value = 0,
        maximum_value = 0.975, value_step = 0.025, style = "notched_slider",
    }
    slider.style.horizontally_stretchable = true
    -- Keep the live clock (including values between notches) until the user actually moves the slider.
    slider.tags = {initial = slider.slider_value}

    pane.add_tab(tab, innerFrame)
end

---@param pane LuaGuiElement
---@param surface LuaSurface
local function AddSurfacePropertiesTab(pane, surface)
    local tab = pane.add {
        type = "tab",
        caption = { "gui." .. SurfacePropsGUI.propertyTab }
    }

    local paneFlow = pane.add {
        type = "flow",
        direction = "vertical",
    }

    local planetPresetFlow = paneFlow.add {
        type = "frame",
        direction = "horizontal",
        style = "subheader_frame",
    }
    planetPresetFlow.style.horizontally_stretchable = true
    planetPresetFlow.add { type = "empty-widget" }.style.horizontally_stretchable = true

    planetPresetFlow.add {
        type = "label",
        caption = { "gui." .. SurfacePropsGUI.propertyPresetDropDown },
        style = "caption_label",
    }

    local planetPresetItems = {}
    for _, preset in pairs(SurfacePropsGUI.propertyPresets) do
        table.insert(planetPresetItems, preset.name)
    end
    planetPresetFlow.add {
        type = "drop-down",
        name = SurfacePropsGUI.propertyPresetDropDown,
        items = planetPresetItems,
        tooltip = { "gui-description." .. SurfacePropsGUI.propertyPresetDropDown },
    }

    planetPresetFlow.add {
        type = "sprite-button",
        name = SurfacePropsGUI.propertyPresetReset,
        enabled = false,
        tooltip = { "gui-description." .. SurfacePropsGUI.propertyPresetReset },
        style = "tool_button_red",
        sprite = "utility/reset",
    }

    local innerFrame = paneFlow.add {
        type = "scroll-pane",
        direction = "vertical",
        style = BPSB.pfx .. "tab-scroll-pane",
    }

    innerFrame.add {
        type = "checkbox",
        name = SurfacePropsGUI.propertyIgnored,
        caption = { "gui." .. SurfacePropsGUI.propertyIgnored },
        tooltip = { "gui-description." .. SurfacePropsGUI.propertyIgnored },
        state = surface.ignore_surface_conditions,
    }

    innerFrame.add {
        type = "label",
        caption = { "gui-description." .. SurfacePropsGUI.name },
        style = BPSB.pfx .. "surface-property-description",
    }

    local propertiesTable = innerFrame.add {
        type = "table",
        name = SurfacePropsGUI.propertyTable,
        column_count = 3,
        style = BPSB.pfx .. "three-column-table",
    }

    for propId, prop in pairs(prototypes.surface_property) do
        if not prop.hidden and not SurfacePropsGUI.propertiesWithNoRuntimeEffect[propId] then
            propertiesTable.add {
                type = "label",
                caption = { "", prop.localised_name, ":" },
                style = "semibold_caption_label"
            }

            propertiesTable.add {
                type = "textfield",
                text = tostring(surface.get_property(propId)),
                numeric = true,
                allow_decimal = true,
                allow_negative = true,
                style = "short_number_textfield",
                tags = { [SurfacePropsGUI.propertyTag] = propId }
            }

            propertiesTable.add {
                type = "label",
                caption = {prop.localised_unit_key, ""},
            }
        end
    end

    pane.add_tab(tab, paneFlow)
end

---@param pane LuaGuiElement
---@param surface LuaSurface
local function AddMiscTab(pane, surface)
    local tab = pane.add {
        type = "tab",
        caption = { "gui." .. SurfacePropsGUI.miscTab }
    }

    local innerFrame = pane.add {
        type = "scroll-pane",
        direction = "vertical",
        style = BPSB.pfx .. "tab-scroll-pane",
    }

    local globalElectricNetworkFlow = innerFrame.add {
        type = "flow",
        direction = "horizontal",
        style = BPSB.pfx .. "centered-horizontal-flow",
    }

    globalElectricNetworkFlow.add {
        type = "checkbox",
        name = SurfacePropsGUI.globalElectricNetworkCheckbox,
        caption = { "gui." .. SurfacePropsGUI.globalElectricNetworkCheckbox },
        tooltip = { "gui-description." .. SurfacePropsGUI.globalElectricNetworkCheckbox },
        state = surface.has_global_electric_network,
    }

    innerFrame.add {
        type = "line",
    }

    local equipmentBlueprintFlow = innerFrame.add {
        type = "flow",
        direction = "horizontal",
        style = BPSB.pfx .. "centered-horizontal-flow",
    }

    equipmentBlueprintFlow.add {
        type = "label",
        caption = { "gui." .. SurfacePropsGUI.equipmentBlueprintInput },
        tooltip = { "gui-description." .. SurfacePropsGUI.equipmentBlueprintInput },
    }

    local currentBlueprintString = Lab.GetEquipmentBlueprint(surface)
    equipmentBlueprintFlow.add {
        type = "sprite-button",
        name = SurfacePropsGUI.equipmentBlueprintInput,
        sprite = "item/blueprint",
        tooltip = { "gui-description." .. SurfacePropsGUI.equipmentBlueprintInput },
        toggled = currentBlueprintString ~= Lab.equipmentString,
        tags = { [SurfacePropsGUI.equipmentBlueprintTag] = currentBlueprintString },
    }

    pane.add_tab(tab, innerFrame)
end

---@param player LuaPlayer
function SurfacePropsGUI.Init(player)
    if SurfacePropsGUI.IsOpen(player) then
        return
    end

    local surface = player.surface
    if not Lab.GetActorRole(player, surface) then return end
    local lab = Lab.Registered(surface)
    if not lab then return end

    local frame = player.gui.screen.add {
        type = "frame",
        name = SurfacePropsGUI.name,
        tags = {surface_index = surface.index, revision = lab.editRevision or 0,
            equipment_revision = lab.equipmentRevision or 0, force = lab.forceName, sandbox_force = lab.sandboxForceName},
        caption = { "gui." .. SurfacePropsGUI.name },
        visible = true,
        direction = "vertical",
    }

    local innerFrame = frame.add {
        type = "frame",
        direction = "vertical",
        style = "inside_deep_frame",
    }

    local tabs = innerFrame.add {
        type = "tabbed-pane",
        style = "tabbed_pane_with_no_side_padding",
    }
    AddDayNightTab(tabs, surface)
    AddSurfacePropertiesTab(tabs, surface)
    AddMiscTab(tabs, surface)

    local actionsFlow = frame.add {
        type = "flow",
        style = "dialog_buttons_horizontal_flow",
    }

    actionsFlow.add {
        type = "button",
        name = SurfacePropsGUI.cancel,
        style = "back_button",
        caption = { "gui.cancel" },
        tags = { action = SurfacePropsGUI.cancel },
    }

    actionsFlow.add {
        type = "empty-widget",
        style = BPSB.pfx .. "drag-handle",
    }.drag_target = frame

    actionsFlow.add {
        type = "button",
        name = SurfacePropsGUI.confirm,
        style = "confirm_button",
        caption = { "gui.confirm" },
        tags = { action = SurfacePropsGUI.confirm },
    }

    frame.auto_center = true
    player.opened = frame
end

---@param player LuaPlayer
function SurfacePropsGUI.Destroy(player)
    if not SurfacePropsGUI.IsOpen(player) then
        return
    end
    player.gui.screen[SurfacePropsGUI.name].destroy()
end

function SurfacePropsGUI.FindDescendantByName(instance, name)
    for _, child in pairs(instance.children) do
        if child.name == name then
            return child
        end
        local found = SurfacePropsGUI.FindDescendantByName(child, name)
        if found then return found end
    end
end

---@param player LuaPlayer
---@return LuaGuiElement | nil
function SurfacePropsGUI.FindByName(player, name)
    if not SurfacePropsGUI.IsOpen(player) then
        return
    end
    return SurfacePropsGUI.FindDescendantByName(player.gui.screen[SurfacePropsGUI.name], name)
end

---@param player LuaPlayer
function SurfacePropsGUI.LoadPreset(player)
    if not SurfacePropsGUI.IsOpen(player) then
        log("Cannot import Surface Properties without an open GUI")
        return
    end

    local propertiesTable = SurfacePropsGUI.FindByName(player, SurfacePropsGUI.propertyTable)
    if not propertiesTable then
        log("Cannot import Surface Properties without an open GUI")
        return
    end

    local selector = SurfacePropsGUI.FindByName(player, SurfacePropsGUI.propertyPresetDropDown)
    local planetIndex = selector and selector.selected_index
    if not planetIndex or planetIndex == 0 then
        log("Cannot import Surface Properties without a selected preset")
        return
    end

    local preset = SurfacePropsGUI.propertyPresets[planetIndex]
    if not preset then
        log("Cannot import Surface Properties without a matching preset")
        return
    end

    for _, child in pairs(propertiesTable.children) do
        local propId = child.tags[SurfacePropsGUI.propertyTag] --[[@as string]]
        if propId then
            local presetPropValue = preset.propValues[propId]
            if presetPropValue ~= nil then child.text = tostring(presetPropValue) end
        end
    end
end

---@param player LuaPlayer
function SurfacePropsGUI.Apply(player)
    if not SurfacePropsGUI.IsOpen(player) then
        log("Cannot apply Surface Properties without an open GUI")
        return
    end

    local sandboxSurface = player.surface
    local frame = player.gui.screen[SurfacePropsGUI.name]
    if player.opened ~= frame then return false end
    local lab = active_lab(player, frame)
    if not lab then
        player.print({"messages.sandbox-lab-properties-stale"})
        return
    end

    local propertiesTable = SurfacePropsGUI.FindByName(player, SurfacePropsGUI.propertyTable)
    local forcedDay = SurfacePropsGUI.FindByName(player, SurfacePropsGUI.forcedDaytimeCheckbox)
    local daytime = SurfacePropsGUI.FindByName(player, SurfacePropsGUI.daytimeSlider)
    local ignoreConditions = SurfacePropsGUI.FindByName(player, SurfacePropsGUI.propertyIgnored)
    local globalElectric = SurfacePropsGUI.FindByName(player, SurfacePropsGUI.globalElectricNetworkCheckbox)
    local equipment = SurfacePropsGUI.FindByName(player, SurfacePropsGUI.equipmentBlueprintInput)
    if not (propertiesTable and forcedDay and daytime and ignoreConditions and globalElectric and equipment) then return end
    local equipmentString = equipment.tags[SurfacePropsGUI.equipmentBlueprintTag]
    if type(equipmentString) ~= "string" then return end

    if frame.tags.revision ~= (lab.editRevision or 0) or frame.tags.equipment_revision ~= (lab.equipmentRevision or 0) then
        -- Keep the fields available for copying but never replay them over a
        -- newer revision on a second click or a confirm hotkey.
        player.print({"messages.sandbox-lab-properties-stale"})
        local confirm = SurfacePropsGUI.FindByName(player, SurfacePropsGUI.confirm)
        if confirm then confirm.enabled = false; confirm.tooltip = {"messages.sandbox-lab-properties-stale"} end
        return false
    end
    -- Validate every field before changing either the blueprint or the surface.
    local values = {}
    for _, child in ipairs(propertiesTable.children) do
        local id = child.tags[SurfacePropsGUI.propertyTag]
        if id then
            local value = tonumber(child.text)
            if not value or value ~= value or math.abs(value) == math.huge then
                player.print{"messages.sandbox-invalid-property", prototypes.surface_property[id].localised_name}
                child.focus()
                return false
            end
            if value ~= sandboxSurface.get_property(id) then values[id] = value end
        end
    end
    local missing = not Lab.GetEquipmentInventory(sandboxSurface)
    local changeEquipment = missing or equipmentString ~= Lab.GetEquipmentBlueprint(sandboxSurface)
    local freeze, ignore, electric = forcedDay.state, ignoreConditions.state, globalElectric.state
    local clock = daytime.slider_value ~= daytime.tags.initial and daytime.slider_value or nil
    if not changeEquipment and not next(values) and not clock and freeze == sandboxSurface.freeze_daytime
        and ignore == sandboxSurface.ignore_surface_conditions and electric == sandboxSurface.has_global_electric_network then
        return true -- a read-only visit must not invalidate another player's draft
    end
    if changeEquipment and not Lab.SetEquipmentBlueprint(sandboxSurface, equipmentString) then
        player.print({"messages.sandbox-equipment-single"}); return false
    end
    lab.editRevision = (lab.editRevision or 0) + 1
    if sandboxSurface.freeze_daytime ~= freeze then sandboxSurface.freeze_daytime = freeze end
    if clock then sandboxSurface.daytime = clock end
    if sandboxSurface.ignore_surface_conditions ~= ignore then sandboxSurface.ignore_surface_conditions = ignore end
    for id, value in pairs(values) do sandboxSurface.set_property(id, value) end
    if electric ~= sandboxSurface.has_global_electric_network then
        if electric then sandboxSurface.create_global_electric_network()
        else sandboxSurface.destroy_global_electric_network() end
    end
    if missing and sandboxSurface.valid then
        for _, viewer in pairs(game.connected_players) do
            if viewer.surface == sandboxSurface then ToggleGUI.Update(viewer) end
        end
    end
    return true
end

function SurfacePropsGUI.Confirm(player, sound)
    if not SurfacePropsGUI.IsOpen(player) then return end
    local frame = player.gui.screen[SurfacePropsGUI.name]
    if player.opened ~= frame then return end
    local result = SurfacePropsGUI.Apply(player)
    if result == false or not player.valid or not frame.valid then return end
    if result and sound then player.play_sound{path = "utility/confirm"} end
    frame.destroy()
end

function SurfacePropsGUI.OnClosed(event)
    local frame = event.element
    if frame and frame.valid and frame.name == SurfacePropsGUI.name then
        local player = game.get_player(event.player_index)
        if player and player.gui.screen[SurfacePropsGUI.name] == frame then frame.destroy() end
    end
end

---@param event EventData.on_gui_selection_state_changed
function SurfacePropsGUI.OnGuiDropdown(event)
    local player = game.players[event.player_index]
    if event.element.name == SurfacePropsGUI.propertyPresetDropDown and owns(player, event.element) then
        if not active_lab(player, player.gui.screen[SurfacePropsGUI.name]) then return end
        SurfacePropsGUI.LoadPreset(player)
        local reset = SurfacePropsGUI.FindByName(player, SurfacePropsGUI.propertyPresetReset)
        if reset and reset.enabled == false then
            reset.enabled = true
        end
    end
end

---@param event EventData.on_gui_click
function SurfacePropsGUI.OnGuiClick(event)
    local player = game.players[event.player_index]
    if not owns(player, event.element) then return false end
    if event.element.name == SurfacePropsGUI.cancel then
        SurfacePropsGUI.Destroy(player)
        return true
    elseif event.element.name == SurfacePropsGUI.confirm then
        SurfacePropsGUI.Confirm(player)
        return true
    elseif event.element.name == SurfacePropsGUI.propertyPresetReset then
        if active_lab(player, player.gui.screen[SurfacePropsGUI.name]) then SurfacePropsGUI.LoadPreset(player) end
        return true
    elseif event.element.name == SurfacePropsGUI.equipmentBlueprintInput then
        if not active_lab(player, player.gui.screen[SurfacePropsGUI.name]) then return true end
        if event.button == defines.mouse_button_type.right then
            event.element.tags = { [SurfacePropsGUI.equipmentBlueprintTag] = Lab.equipmentString }
            event.element.toggled = false
        else
            local held, record = player.cursor_stack, player.cursor_record
            if (held and held.valid_for_read and held.is_blueprint_book)
                or (record and record.valid and record.type == "blueprint-book") then
                player.print({"messages.sandbox-equipment-single"}); return true
            end
            local blueprintString = Inventory.GetCursorBlueprintString(player)
            if blueprintString then
                if not Equipment.IsSingleBlueprint(blueprintString) then
                    player.print({"messages.sandbox-equipment-single"}); return true
                end
                event.element.tags = { [SurfacePropsGUI.equipmentBlueprintTag] = blueprintString }
                event.element.toggled = blueprintString ~= Lab.equipmentString
            elseif player.is_cursor_empty() and held and held.valid then
                local equipmentString = event.element.tags[SurfacePropsGUI.equipmentBlueprintTag]
                if Equipment.SetCursor(held, equipmentString) and player.valid and held.valid and held.valid_for_read then
                    player.cursor_stack_temporary = true
                else
                    if player.valid then player.print({"messages.sandbox-equipment-single"}) end
                end
            end
        end
        return true
    end
end

return SurfacePropsGUI
