-- Shortcuts for the two native filter slots. Transport and the loader window stay native.
local M = {}
local PANEL = "pd_loader_lane_actions"
local actions = {"left", "right", "swap"}
local by_button = {}
for _, action in ipairs(actions) do by_button[PANEL .. "_" .. action] = action end

function M.close(player)
    local frame = player.gui.relative[PANEL]
    if frame then frame.destroy() end
end

function M.open(player, machine)
    M.close(player)
    if machine.filter_slot_count ~= 2 or not machine.prototype.per_lane_filters then return end
    local frame = player.gui.relative.add{
        type = "frame", name = PANEL, direction = "horizontal", tags = {unit = machine.unit_number},
        anchor = {gui = defines.relative_gui_type.loader_gui, name = machine.name, position = defines.relative_gui_position.bottom},
    }
    frame.style.padding = 4
    for _, action in ipairs(actions) do
        frame.add{type = "button", name = PANEL .. "_" .. action, caption = {"paranoidal-loader-lanes." .. action},
            tooltip = {"paranoidal-loader-lanes." .. action .. "-tooltip"}, mouse_button_filter = {"left"}}
    end
end

local function can_edit(player, shell, action)
    if not shell.operable or shell.force ~= player.force or player.controller_type == defines.controllers.spectator
        or not player.can_reach_entity(shell) then return false end
    local group = player.permission_group or game.permissions.get_group(0)
    local input = defines.input_action
    return group and group.allows_action(input.set_filter) and group.allows_action(input.select_entity_filter_slot)
        and group.allows_action(input.select_item_filter) and (action ~= "swap" or group.allows_action(input.swap_entity_filter_slots))
end

function M.click(e, record)
    local button = e.element
    local action = button and button.valid and by_button[button.name]
    if not action or e.button ~= defines.mouse_button_type.left then return end
    local player = game.get_player(e.player_index)
    if not player or player.opened_gui_type ~= defines.gui_type.entity then return end
    local frame, machine = player.gui.relative[PANEL], player.opened
    if not frame or button.parent ~= frame or not (machine and machine.valid) or frame.tags.unit ~= machine.unit_number then return end
    local r = record(machine)
    if not (r and r.machine == machine and r.shell and r.shell.valid) then return end
    if machine.filter_slot_count ~= 2 or not machine.prototype.per_lane_filters then M.close(player); return end
    if not machine.operable or machine.force ~= r.shell.force or machine.surface ~= r.shell.surface
        or machine.quality ~= r.shell.quality or not can_edit(player, r.shell, action) then
        player.create_local_flying_text{text = {"paranoidal-loader-lanes.no-access"}, create_at_cursor = true}
        return
    end
    -- The player can toggle Set filters without closing the native window. Check at click time,
    -- even without a wire or a positive signal; other circuit modes do not own these slots.
    local behavior = machine.get_control_behavior()
    if behavior and behavior.circuit_set_filters then
        player.create_local_flying_text{text = {"paranoidal-loader-lanes.circuit-owned"}, create_at_cursor = true}
        return
    end
    -- Snapshot before writing either slot. Pass the whole ItemFilter (including nil) through.
    local mode, left, right = machine.loader_filter_mode, machine.get_filter(1), machine.get_filter(2)
    if action ~= "left" then machine.set_filter(1, right) end
    if action ~= "right" then machine.set_filter(2, left) end
    -- A nonempty set_filter can turn filtering on; an edit must not change its mode.
    if machine.loader_filter_mode ~= mode then machine.loader_filter_mode = mode end
end

return M
