-- Feed for connected players who have temporarily left their real force.
local Alerts = {}
local event = defines.events
local kind = defines.alert_type
local name = "bpsb-base-alerts"
local key = name .. "."
local limit, group_ticks = 16, 180
local floor = math.floor
local damage_filter = {{filter = "final-damage-amount", comparison = ">", value = 0}}

local function state()
    local s = storage.bpsb_base_alerts
    if not s then
        s = {forces = {}, viewers = {}, opted_out = {}, camera = {}, count = 0, serial = 0}
        storage.bpsb_base_alerts = s
    end
    return s
end

local function get_frame(player)
    return player.gui.left[name]
end

local function make_frame(player)
    local frame = player.gui.left.add{type = "frame", name = name, direction = "vertical"}
    frame.add{type = "button", name = "journal", caption = {key .. "title"}}
    frame.add{type = "button", name = "latest", visible = false, tooltip = {key .. "go"}}
    local list = frame.add{type = "scroll-pane", name = "list", direction = "vertical", visible = false}
    list.style.maximal_height = 320
    list.style.maximal_width = 400
    return frame
end

local function caption(entry)
    local text = entry.message
    if entry.count > 1 then text = {key .. "group", text, entry.count} end
    if entry.urgent then text = {key .. "urgent", text} end
    return text
end

local function add_row(list, entry, slot, insert_at)
    local text = caption(entry)
    local row = list.add{type = "button", name = "row-" .. slot, index = insert_at,
        caption = text, tooltip = {"", text, "\n", {key .. "go"}}, tags = {bpsb_alert_slot = slot, bpsb_alert_id = entry.id}}
    row.style.maximal_width = 380
end

local function fill(frame, viewer)
    local list = frame.list
    list.clear()
    for i = 0, viewer.size - 1 do
        local slot = (viewer.last - i - 1) % limit + 1
        add_row(list, viewer.rows[slot], slot)
    end
end

local function show(team, representative, alert_type)
    for index, viewer in pairs(team.players) do
        local player = game.get_player(index)
        if player and player.connected and player.is_alert_enabled(alert_type) then
            local slot = viewer.last % limit + 1
            viewer.last = slot
            viewer.size = math.min(viewer.size + 1, limit)
            viewer.rows[slot] = representative
            local frame = get_frame(player) or make_frame(player)
            frame.journal.caption = {key .. "title-count", viewer.size}
            local latest = frame.latest
            -- Ordinary notifications never push an unread urgent action out of the way.
            if representative.urgent or not viewer.urgent_slot or viewer.urgent_slot == slot then
                viewer.urgent_slot = representative.urgent and slot or nil
                latest.caption = {representative.urgent and key .. "open-urgent" or key .. "open-latest"}
                latest.style = representative.urgent and "red_button" or "button"
                latest.tooltip = {"", caption(representative), "\n", {key .. "go"}}
                latest.tags = {bpsb_alert_slot = slot, bpsb_alert_id = representative.id}
                latest.visible = true
            end
            local list = frame.list
            if list.visible then
                local old = list["row-" .. slot]
                if old then old.destroy() end
                add_row(list, representative, slot, 1)
            end
            if representative.sound and not player.is_alert_muted(alert_type) then
                player.play_sound{path = representative.sound}
            end
        end
    end
end

local function publish(s, team, tick, alert_type, message, surface, position, urgent, sound)
    s.serial = s.serial + 1
    local entry = {id = s.serial, tick = tick, message = message, surface = surface,
        world = surface and game.surfaces[surface], position = position,
        urgent = urgent, sound = sound, count = 1}
    show(team, entry, alert_type)
    return entry
end

local function native(s, team, alert_type, entity, tick, label)
    local surface = entity.surface
    local index = surface.index
    local groups = team.groups[alert_type]
    if not groups then groups = {}; team.groups[alert_type] = groups end
    -- Four bounded buckets per alert type. Do not mix alerts from different surfaces.
    local bucket = index % 4
    local previous = groups[bucket]
    if previous and previous.world == surface and tick - previous.tick < group_ticks then
        previous.count = previous.count + 1
        return
    end
    if Sandbox.IsSandbox(surface) then return end
    local urgent = alert_type == kind.entity_under_attack or alert_type == kind.turret_fire
    groups[bucket] = publish(s, team, tick, alert_type, {key .. label, entity.localised_name},
        index, entity.position, urgent, urgent and "utility/alert_destroyed" or nil)
end

local function on_damaged(e)
    local s = storage.bpsb_base_alerts
    local entity = e.entity
    if not entity.valid then return end
    local owner = entity.force
    local team = s.forces[owner.index]
    if team and e.final_health > 0 and entity.prototype.alert_when_damaged then
        native(s, team, kind.entity_under_attack, entity, e.tick, "damaged")
    end
    local attacking = e.force
    team = attacking and s.forces[attacking.index]
    if not team then return end
    local cause = e.cause
    -- A hit by a turret with firing alerts enabled is a useful witness, not a reconstruction
    -- of the engine's first-shot alert (misses or shots without damage need not raise it).
    if cause and cause.valid and cause.force == attacking and cause.prototype.alert_when_attacking
        and attacking.is_enemy(owner) then
        native(s, team, kind.turret_fire, cause, e.tick, "turret")
    end
end

local function on_died(e)
    local s = storage.bpsb_base_alerts
    local entity = e.entity
    if not entity.valid then return end
    local team = s.forces[entity.force.index]
    if team and entity.type ~= "character" and entity.prototype.alert_when_damaged then
        native(s, team, kind.entity_destroyed, entity, e.tick, "destroyed")
    end
end

local function on_train_changed(e)
    local train = e.train
    if not train.valid or train.state ~= defines.train_state.no_path then return end
    local entity = train.front_stock or train.back_stock
    if not entity then return end
    local s = storage.bpsb_base_alerts
    local team = s.forces[entity.force.index]
    if team then native(s, team, kind.train_no_path, entity, e.tick, "train") end
end

local function bind_native(enabled)
    script.on_event(event.on_entity_damaged, enabled and on_damaged or nil, enabled and damage_filter or nil)
    script.on_event(event.on_entity_died, enabled and on_died or nil)
    script.on_event(event.on_train_changed_state, enabled and on_train_changed or nil)
end

local function forget(s, index)
    local viewer = s.viewers[index]
    if not viewer then return end
    local team = s.forces[viewer.force]
    team.players[index] = nil
    if not next(team.players) then s.forces[viewer.force] = nil end
    s.viewers[index] = nil
    s.count = s.count - 1
    if s.count == 0 then bind_native(false) end
end

local function settings_gui(player, s)
    local frame = player.gui.relative[name]
    if not frame then
        frame = player.gui.relative.add{type = "frame", name = name, direction = "vertical",
            caption = {key .. "settings"}, anchor = {gui = defines.relative_gui_type.alerts_config_gui,
                position = defines.relative_gui_position.right}}
        frame.add{type = "checkbox", name = "relay", caption = {key .. "enable"},
            tooltip = {key .. "enable-tip"}, tags = {bpsb_alert_toggle = true}, state = not s.opted_out[player.index]}
    end
    local visible = Isolation.IsFull()
    if frame.visible ~= visible then frame.visible = visible end
end

function Alerts.Refresh(player)
    local s = state()
    local index = player.index
    settings_gui(player, s)
    local data = storage.players[index]
    local force
    if Isolation.IsFull() and player.connected and data and data.insideSandbox and not s.opted_out[index]
        and Sandbox.IsSandboxForce(player.force) then
        force = game.forces[data.forceName]
        if force and Sandbox.NameFromForce(force) ~= player.force.name then force = nil end
    end
    local viewer = s.viewers[index]
    if viewer and force and viewer.force == force.index then return end
    if viewer then forget(s, index) end
    local frame = get_frame(player)
    if frame then frame.destroy() end
    if not force then return end
    local team = s.forces[force.index]
    if not team then
        team = {players = {}, groups = {}}
        s.forces[force.index] = team
    end
    viewer = {force = force.index, last = 0, size = 0, rows = {}}
    s.viewers[index] = viewer
    team.players[index] = viewer
    s.count = s.count + 1
    if s.count == 1 then bind_native(true) end
end

function Alerts.RefreshAll()
    for _, player in pairs(game.players) do Alerts.Refresh(player) end
end

function Alerts.Leave(index, removed)
    local s = storage.bpsb_base_alerts
    if not s then return end
    forget(s, index)
    s.camera[index] = nil
    if removed then s.opted_out[index] = nil end
end

local function look_after_exit()
    local s = storage.bpsb_base_alerts
    local requests = s.camera
    s.camera = {}
    script.on_event(event.on_tick, nil)
    for index, target in pairs(requests) do
        local player = game.get_player(index)
        local surface = game.surfaces[target.surface]
        local data = storage.players[index]
        if player and player.connected and data and not data.insideSandbox and not data.pendingControllerReturn
            and player.force.index == target.force
            and surface and target.world == surface and not Sandbox.IsSandbox(surface) and not player.force.get_surface_hidden(surface)
            and player.force.is_chunk_charted(surface, {floor(target.position.x / 32), floor(target.position.y / 32)}) then
            player.set_controller{type = defines.controllers.remote, surface = surface, position = target.position}
        end
    end
end

function Alerts.OnLoad()
    local s = storage.bpsb_base_alerts
    if not s then return end
    bind_native(s.count > 0)
    if next(s.camera) then script.on_event(event.on_tick, look_after_exit) end
end

function Alerts.OnClick(e)
    local s = storage.bpsb_base_alerts
    local viewer = s and s.viewers[e.player_index]
    local element = e.element
    if not viewer or not element.valid then return false end
    local tags = element.tags
    local player = game.get_player(e.player_index)
    local frame = get_frame(player)
    if not frame then return false end
    if element == frame.journal then
        frame.list.visible = not frame.list.visible
        if frame.list.visible then fill(frame, viewer) end
        return true
    end
    if not tags.bpsb_alert_slot or (element.parent ~= frame and element.parent ~= frame.list) then return false end
    local row = viewer.rows[tags.bpsb_alert_slot]
    if not row or row.id ~= tags.bpsb_alert_id or not Sandbox.IsSandboxForce(player.force) then return true end
    if Factorissimo.IsFactoryInsideSandbox(player.surface, player.position) then
        player.print({"messages.factorissimo-cannot-change-sandbox"})
        return true
    end
    -- Exit restores inventories, force and any previously open Remote View before the camera moves.
    if not Sandbox.Exit(player) then return true end
    if row.world and row.world.valid and row.position then
        s.camera[player.index] = {force = viewer.force, surface = row.surface, world = row.world, position = row.position}
        script.on_event(event.on_tick, look_after_exit)
    end
    return true
end

function Alerts.OnChecked(e)
    local element = e.element
    if not element.valid or not element.tags.bpsb_alert_toggle then return false end
    local player = game.get_player(e.player_index)
    local frame = player.gui.relative[name]
    if not frame or element ~= frame.relay then return false end
    local s = state()
    s.opted_out[player.index] = not element.state or nil
    Alerts.Refresh(player)
    return true
end

remote.add_interface("blueprint-sandboxes", {
    -- A surface alone identifies a registered lab, never a shared factory floor.
    -- With a position, follow the containing room out to its registered lab.
    is_lab_surface = function(index, position)
        local surface = game.get_surface(index)
        local labs = storage.labSurfaces
        if not (surface and labs) then return false end
        if labs[surface.name] then return true end
        if not position then return false end
        local outside = Factorissimo.GetOutsideSurfaceForFactory(surface, position)
        return outside ~= nil and labs[outside.name] ~= nil
    end,
    has_temporary_cheat_mode = function(index)
        local data = storage.players and storage.players[index]
        if not (data and Isolation.IsFull() and data.preSandboxCheatMode == false)
            or data.entryPending or data.pendingControllerReturn then return false end
        local player = game.get_player(index)
        if not (player and player.cheat_mode) then return false end
        -- FinishReturn clears insideSandbox and restores the force before it resets cheat mode.
        if not data.insideSandbox then return Sandbox.IsRestoringInventory(index) end
        return player.force.name == data.sandboxForceName
    end,
    -- Called only at a producer's original delivery point. A location may be omitted.
    relay_base_alert = function(force_index, message, surface_index, position, urgent, sound)
        local s = storage.bpsb_base_alerts
        local team = s and s.forces[force_index]
        if not team then return end
        if surface_index then
            local surface = game.surfaces[surface_index]
            if not surface or Sandbox.IsSandbox(surface) then return end
        end
        publish(s, team, game.tick, kind.custom, message, surface_index, position, urgent, sound)
    end,
})

return Alerts
