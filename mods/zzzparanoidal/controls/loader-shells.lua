-- Selection/tooltip shell around a native loader. No scripted power or item accounting.
-- Opening the shell shows the native loader window; power stays with the native loader.
local defs = require("loader-definitions")
local snap = require("controls.electric-loaders")
local planners = require("controls.loader-planners")
local on_blueprint = require("controls.blueprint-tags")
local M = {}
-- Same gate as the data stage, plus the prototypes it should have produced:
-- never register handlers for a feature whose prototypes are absent.
local function feature_present()
    if not defs.enabled(script.active_mods) then return false end
    for _, name in ipairs(defs.names) do
        if not (prototypes.entity[name] and prototypes.entity[defs.shell(name, "input")]
                and prototypes.entity[defs.shell(name, "output")]) then
            log("Paranoidal loaders: prototypes missing, runtime disabled: " .. name)
            return false
        end
    end
    return true
end
if not feature_present() then
    function M.init() end
    return M
end
local lane_actions = require("controls.loader-lane-actions")
local cargo = require("controls.loader-cargo")
-- Exact own-name filters: never return unrelated combinators/loaders to Lua on init.
local shell_names, machine_names = {}, {}
for name in pairs(defs.shells) do shell_names[#shell_names + 1] = name end
for name in pairs(defs.machines) do machine_names[#machine_names + 1] = name end
table.sort(shell_names)
table.sort(machine_names)
local TAG = "paranoidal_loader"
local wire_ids = { defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green }
local status_keys = {}
for name, value in pairs(defines.entity_status) do status_keys[value] = (name:gsub("_", "-")) end
-- Diode colour by the worker's real status, not merely by a non-empty buffer.
local status_diodes = {}
for _, name in ipairs({ "working", "normal" }) do
    if defines.entity_status[name] then status_diodes[defines.entity_status[name]] = defines.entity_status_diode.green end
end
for _, name in ipairs({ "no_power", "disabled", "disabled_by_script", "disabled_by_control_behavior",
        "marked_for_deconstruction", "frozen", "not_plugged_in_electric_network" }) do
    if defines.entity_status[name] then status_diodes[defines.entity_status[name]] = defines.entity_status_diode.red end
end
-- Control-behavior fields stored in settings tags; anything else in a tag is ignored.
local circuit_fields = {
    "circuit_read_transfers", "circuit_set_filters", "circuit_enable_disable", "circuit_condition",
    "connect_to_logistic_network", "logistic_condition", "input_networks", "output_networks",
}
local attach, replace_shell

local function state()
    local s = storage.paranoidal_loader_shells
    if not s then
        s = {shells = {}, machines = {}, registrations = {}, pending = {}, viewers = {}}
        storage.paranoidal_loader_shells = s
    end
    return s
end
local function valid(e) return e and e.valid end
local function position_key(e)
    local position = e.position
    return e.surface.index .. ":" .. e.force.index .. ":" .. position.x .. ":" .. position.y
end
local function near(a, b)
    return math.abs(a.x - b.x) < 0.25 and math.abs(a.y - b.y) < 0.25
end
local function same_site(shell, machine)
    return valid(shell) and valid(machine) and shell.surface == machine.surface
        and shell.force == machine.force and near(shell.position, machine.position)
end
local function matching_worker(shell, machine)
    local def = same_site(shell, machine) and shell.quality == machine.quality and defs.shells[shell.name]
    return def and def.machine == machine.name
end
local function lookup(s, entity)
    local id = entity.unit_number
    return s.shells[id] or s.machines[id]
end
local function record(e)
    if not valid(e) then return nil end
    return lookup(state(), e)
end
-- Raw records are needed during replacement/teleport. Player actions and
-- integrations may only follow a live, mutually owned pair at the same site.
local function paired(r)
    local s = storage.paranoidal_loader_shells
    return r and s and s.shells[r.shell_id] == r and s.machines[r.machine_id] == r
        and matching_worker(r.shell, r.machine)
end
local function active_record(entity)
    local r = record(entity)
    if paired(r) then return r end
end
-- Read-only integration boundary: other mods must not guess the worker by position.
remote.add_interface("paranoidal_loaders", {
    resolve = function(entity)
        if not valid(entity) then return end
        local s = storage.paranoidal_loader_shells
        local r = s and lookup(s, entity)
        if paired(r) then return r.machine end
    end,
})
local function loader_mode(mode, fallback)
    return (mode == "input" or mode == "output") and mode or fallback
end
-- The side of the container end: an input belt flows towards it, an output belt away from it.
local function container_side(mode, direction)
    return mode == "input" and direction or (direction + 8) % 16
end
local function configuration(machine)
    local c = { mode = machine.loader_type, filters = {}, filter_mode = machine.loader_filter_mode }
    for i = 1, machine.filter_slot_count do c.filters[tostring(i)] = machine.get_filter(i) end
    local b = machine.get_or_create_control_behavior()
    c.circuit = {}
    for _, k in ipairs(circuit_fields) do c.circuit[k] = b[k] end
    return c
end
-- Settings come from blueprint/ghost/undo tags and may name items or signals that no longer
-- exist (another modpack version). Apply each field on its own and never fail the build.
local function configure(machine, c, direction)
    if type(c) == "table" then
        machine.loader_type = loader_mode(c.mode, "output")
        local filters = type(c.filters) == "table" and c.filters or {}
        for i = 1, machine.filter_slot_count do
            if not pcall(machine.set_filter, i, filters[tostring(i)]) then
                log("Paranoidal loader: ignored an unknown stored filter in slot " .. i)
                pcall(machine.set_filter, i, nil)
            end
        end
        -- Writing a nonempty slot can enable the whitelist. Restore the saved mode last
        -- so a blueprint or settings paste can keep filled slots with filtering off.
        if c.filter_mode ~= nil and not pcall(function() machine.loader_filter_mode = c.filter_mode end) then
            log("Paranoidal loader: ignored a stored filter mode")
        end
        local b = machine.get_or_create_control_behavior()
        local circuit = type(c.circuit) == "table" and c.circuit or {}
        for _, k in ipairs(circuit_fields) do
            local v = circuit[k]
            if v ~= nil and not pcall(function() b[k] = v end) then
                log("Paranoidal loader: ignored an invalid stored circuit setting " .. k)
            end
        end
    end
    -- Setting loader_type may flip the direction: restore the stored belt-flow direction.
    machine.direction = direction
    machine.update_connections()
end
-- The shell must never emit signals, whatever was pasted or built onto it:
-- drop all sections and switch its output off. Wires still join the network.
local function clear_shell_signals(shell)
    local b = shell.get_or_create_control_behavior()
    for i = b.sections_count, 1, -1 do b.remove_section(i) end
    b.enabled = false
end
-- A loader has no mirrored form: a flip only matters through the direction it leaves.
local function clear_mirroring(shell)
    if shell.mirroring then pcall(function() shell.mirroring = false end) end
end
-- The worker stops exactly while its visible shell is marked for deconstruction.
local function sync_disabled(r)
    if not paired(r) then return end
    if r.shell.to_be_deconstructed() then
        if not r.machine.disabled_by_script then
            r.machine.disabled_by_script, r.held_for_removal = true, true
        end
    elseif r.held_for_removal then
        r.machine.disabled_by_script, r.held_for_removal = false, nil
    end
end
local function external_wires(entity, excluded)
    local result = {}
    for _, id in ipairs(wire_ids) do
        local c = entity.get_wire_connector(id, false)
        if c then
            for _, wire in pairs(c.connections) do
                if wire.target.valid and wire.target.owner ~= excluded then
                    result[#result + 1] = { id = id, target = wire.target, origin = wire.origin }
                end
            end
        end
    end
    return result
end
-- Internal shell<->loader link per colour, ONLY while that colour has external wires.
-- A permanent link would give every loader its own visible circuit network IDs.
-- Idempotent: safe to call repeatedly.
local function sync_link(r)
    if not paired(r) then return end
    -- Poll until the first external wire; snapshot all wires only on replacement.
    for _, id in ipairs(wire_ids) do
        local a = r.shell.get_wire_connector(id, false)
        local b = a and r.machine.get_wire_connector(id, false)
        local used = false
        if a then
            for _, wire in pairs(a.connections) do
                if wire.target.valid and wire.target.owner ~= r.machine then used = true; break end
            end
        end
        if used then
            b = b or r.machine.get_wire_connector(id, true)
            if not (a and b) then
                log("Paranoidal loader: shell circuit connector unavailable")
            elseif not a.is_connected_to(b, defines.wire_origin.script)
                and not a.connect_to(b, false, defines.wire_origin.script) then
                log("Paranoidal loader: shell circuit connection failed")
            end
        elseif a and b and a.is_connected_to(b, defines.wire_origin.script) then
            a.disconnect_from(b, defines.wire_origin.script)
        end
    end
end
local function connect_pair(r)
    clear_shell_signals(r.shell)
    sync_link(r)
end
local function connect(a, b, origin)
    return a and b and (a.is_connected_to(b, origin) or a.connect_to(b, false, origin))
end
-- When replacing a live shell, both the external wires and the internal
-- bridge must work before retiring their original endpoints. A mined shell
-- is already gone, so restore all surviving edges even if one is refused.
local function restore_wires(shell, wires, worker)
    local ready = true
    for _, wire in ipairs(wires) do
        if wire.target.valid then
            local a = shell.get_wire_connector(wire.id, true)
            if not connect(a, wire.target, wire.origin)
                or (worker and not connect(a, worker.get_wire_connector(wire.id, true), defines.wire_origin.script)) then
                ready = false
            end
        end
    end
    return ready
end
local function register(r)
    local s = state()
    r.shell_id, r.machine_id = r.shell.unit_number, r.machine.unit_number
    s.shells[r.shell_id] = r
    s.machines[r.machine_id] = r
    r.shell_registration = script.register_on_object_destroyed(r.shell)
    r.machine_registration = script.register_on_object_destroyed(r.machine)
    s.registrations[r.shell_registration] = { kind = "shell", record = r }
    s.registrations[r.machine_registration] = { kind = "machine", record = r }
end
local function unregister(r)
    local s = state()
    local shell, machine = s.registrations[r.shell_registration], s.registrations[r.machine_registration]
    if shell and shell.record == r then s.registrations[r.shell_registration] = nil end
    if machine and machine.record == r then s.registrations[r.machine_registration] = nil end
    if s.shells[r.shell_id] == r then s.shells[r.shell_id] = nil end
    if s.machines[r.machine_id] == r then s.machines[r.machine_id] = nil end
    if s.replace_queue and s.replace_queue[r.shell_id] == r then s.replace_queue[r.shell_id] = nil end
end
local function close_viewers(r)
    for index, viewed in pairs(state().viewers) do
        if viewed == r then
            local player = game.get_player(index)
            state().viewers[index] = nil
            if player then
                lane_actions.close(player)
                if valid(r.machine) and player.opened == r.machine then player.opened = nil end
            end
        end
    end
end

local release_contents, take_contents, put_contents = cargo.release, cargo.take, cargo.put
local function end_pending(pending)
    if pending and pending.contents then put_contents(nil, pending.contents, pending) end
end
-- A failed copy leaves native lines in place. Keep their original registration
-- until takeover or configuration reconciliation; never finalize them as a
-- deliberate script discard just because the shell has since disappeared.
local function retain_worker(r)
    r.unreleased = true
    if not r.machine.disabled_by_script then
        r.machine.disabled_by_script, r.held_for_removal = true, true
    end
    close_viewers(r)
end
-- A refused teleport and rollback can strand one half. Never take cargo
-- from, or destroy, a remote worker during retirement of the other half.
local function detach_split(r)
    if valid(r.shell) and valid(r.machine) then
        if paired(r) then return false end
    elseif not r.split then return false end
    unregister(r)
    close_viewers(r)
    return true
end

-- Only an identified replacement can reserve a handoff. Ordinary mining
-- transfers its cargo to the buffer and uses the independent undo queue.
local function remove(r, inventory, replacement, discard, retiring)
    if r.removing or detach_split(r) then return end
    r.removing = true
    local worker = r.machine
    if valid(r.machine) then
        local pending
        if replacement and valid(r.shell) then
            pending = {
                tick = game.tick, actor = replacement.actor, target = replacement.target, quality = replacement.quality,
                config = configuration(r.machine), energy = r.machine.energy, direction = r.machine.direction,
                wires = external_wires(r.shell, r.machine), contents = take_contents(r.machine),
                surface = r.shell.surface, position = r.shell.position, force = r.shell.force,
            }
        end
        -- A successful take has already cleared every line into the handoff.
        if not (pending and pending.contents) and not release_contents(worker, inventory, discard) then
            retain_worker(r)
            r.removing = nil
            return
        end
        if pending then
            local queue, key = state().pending, position_key(r.shell)
            local previous = queue[key]
            queue[key] = pending
            end_pending(previous)
        end
    end
    unregister(r)
    close_viewers(r)
    r.removing = nil
    -- Closing the native GUI can synchronously hand the worker to a new
    -- shell. Also never destroy an entity from its own destroy notification.
    if worker ~= retiring and valid(worker) and not record(worker) then worker.destroy { raise_destroy = true } end
end

-- defer: never destroy the shell inside an event raised for it. Script builders
-- (Nanobots, Kruise Kontrol, Blueprint Sandboxes) keep using the entity they created.
replace_shell = function(r, defer)
    if not paired(r) then return end
    clear_mirroring(r.shell)
    local expected = defs.shell(r.machine.name, r.machine.loader_type)
    if r.shell.name == expected then
        if r.shell.direction ~= r.machine.direction then r.shell.direction = r.machine.direction end
        sync_disabled(r)
        return
    end
    if defer then
        local s = state()
        s.replace_queue = s.replace_queue or {}
        s.replace_queue[r.shell_id] = r
        sync_disabled(r)
        return
    end
    local old = r.shell
    if not old.can_be_destroyed() then return false end
    local wires = external_wires(old, r.machine)
    -- Robot orders live on the shell: carry them to the replacement.
    local deconstruct = old.to_be_deconstructed()
    local upgrade, upgrade_quality = old.get_upgrade_target()
    local replacement = old.surface.create_entity {
        name = expected, position = old.position, direction = r.machine.direction,
        force = old.force, quality = old.quality, create_build_effect_smoke = false,
    }
    if not valid(replacement) then
        log("Paranoidal loader: cannot create presentation shell " .. expected)
        sync_disabled(r)
        return false
    end
    replacement.health = old.health
    replacement.operable, replacement.destructible = old.operable, old.destructible
    replacement.minable_flag = old.minable_flag
    replacement.last_user = old.last_user
    replacement.combinator_description = old.combinator_description
    if wires[1] then
        clear_shell_signals(replacement)
        if not restore_wires(replacement, wires, r.machine) then
            replacement.destroy()
            sync_disabled(r)
            return false
        end
    end
    unregister(r)
    r.shell = replacement
    register(r)
    -- Let other mods track the swap; neither event reaches this module's own records.
    local removed = old.destroy { raise_destroy = true }
    if not (valid(replacement) and record(replacement) == r and valid(r.machine) and record(r.machine) == r) then return end
    if not removed and valid(old) then
        -- A refused retirement leaves the original wires and orders intact.
        -- Only retract our unpublished shell; never take over a new owner.
        if not record(old) and old.force == r.machine.force and old.surface == r.machine.surface then
            unregister(r)
            r.shell = old
            register(r)
            replacement.destroy()
            sync_disabled(r)
            return false
        end
        return
    end
    connect_pair(r)
    if deconstruct then replacement.order_deconstruction(replacement.force) end
    if not valid(replacement) or record(replacement) ~= r then return end
    if upgrade then
        replacement.order_upgrade {
            target = { name = upgrade.name, quality = upgrade_quality and upgrade_quality.name },
            force = replacement.force,
        }
    end
    if not valid(replacement) or record(replacement) ~= r then return end
    sync_disabled(r)
    script.raise_script_built { entity = replacement }
end

-- A script fast-replace (instant upgrades of Blueprint Sandboxes, Nanobots, Kruise Kontrol)
-- swaps the shell without a mined event, so the previous worker still occupies the tile.
-- Take over its settings, energy and contents, then free the tile for the new worker.
local function take_over_stale(shell, previous)
    local nearby = previous and {previous.machine} or shell.surface.find_entities_filtered {
        type = "loader", position = shell.position, force = shell.force,
    }
    for _, machine in pairs(nearby) do
        local r = valid(machine) and defs.machines[machine.name] and record(machine)
        if r and r.machine == machine and not valid(r.shell) and same_site(shell, machine) then
            if r.removing or r.taking then return false end
            -- Closing a GUI can remove or reassign either member. Do that
            -- before capturing any stacks and do not touch a replacement.
            local key = position_key(shell)
            r.taking = true
            close_viewers(r)
            r.taking = nil
            if not same_site(shell, machine) or position_key(shell) ~= key or record(shell)
                or record(machine) ~= r or r.machine ~= machine or valid(r.shell) then return false end
            if not machine.can_be_destroyed() then retain_worker(r); return false end
            local stale = {
                config = configuration(machine), energy = machine.energy,
                direction = machine.direction, contents = take_contents(machine),
            }
            if not stale.contents then retain_worker(r); return false end
            stale.surface, stale.position, stale.force = machine.surface, machine.position, machine.force
            -- Keep the old registration until retirement succeeds. The raised
            -- destroy handler already ignores an in-progress removal.
            r.removing = true
            local removed = machine.destroy { raise_destroy = true }
            r.removing = nil
            if not removed and valid(machine) then
                local owned = record(machine) == r and r.machine == machine and position_key(machine) == key
                put_contents(owned and machine or nil, stale.contents, stale)
                if owned then retain_worker(r) end
                return false
            end
            if state().machines[r.machine_id] == r then unregister(r) end
            return stale
        end
    end
end

local function report_failure(shell)
    local player = shell.last_user
    if player and player.valid and player.object_name == "LuaPlayer" and player.connected then
        player.create_local_flying_text {
            text = { "paranoidal-loader-message.cannot-create" }, position = shell.position,
        }
    end
end

attach = function(shell, config, existing, no_snap, previous, actor)
    if not valid(shell) then return end
    local found = record(shell)
    if found then return found end
    local def = defs.shells[shell.name]
    if not def then return nil end
    clear_mirroring(shell)
    if type(config) ~= "table" then config = nil end
    local queue, key = state().pending, position_key(shell)
    local pending = queue[key]
    queue[key] = nil
    if pending and (pending.tick ~= game.tick or existing or previous or not actor or actor ~= pending.actor
        or (pending.target and pending.target ~= def.machine) or (pending.quality and pending.quality ~= shell.quality.name)) then
        end_pending(pending)
        pending = nil
    end
    if pending then config = config or pending.config end
    local stale
    if not existing and not pending then
        stale = take_over_stale(shell, previous)
        if stale == false then return record(shell) end
    end
    if stale then
        if not valid(shell) or record(shell) or position_key(shell) ~= key then
            end_pending(stale)
            return record(shell)
        end
        config = config or stale.config
    end
    -- Validate untrusted tags before passing a mode to create_entity or using it for orientation.
    local mode = config and loader_mode(config.mode, "output") or def.mode
    -- Scripts and robots keep the old direction; a player may place the item rotated.
    -- The same container end (also the opposite-mode sprite of the same loader) keeps
    -- everything; another end keeps the mode and settings but takes the new orientation.
    local direction = shell.direction
    if pending then
        if shell.direction == pending.direction
            or container_side(def.mode, shell.direction) == container_side(mode, pending.direction) then
            direction = pending.direction
        else
            direction = container_side(def.mode, shell.direction)
            if mode ~= "input" then direction = (direction + 8) % 16 end
        end
    elseif stale then
        direction = stale.direction
    end
    local machine = existing or shell.surface.create_entity {
        name = def.machine, position = shell.position, direction = shell.direction,
        type = mode, force = shell.force, quality = shell.quality,
        create_build_effect_smoke = false,
    }
    if not valid(machine) then
        -- Never crash the game: leave a plain shell that still mines back into its item.
        log("Paranoidal loader: cannot create native loader " .. def.machine .. " at " .. position_key(shell))
        if stale then put_contents(nil, stale.contents, shell) end
        if pending and pending.contents then put_contents(nil, pending.contents, shell) end
        report_failure(shell)
        return nil
    end
    machine.destructible = false
    machine.minable_flag = false
    machine.operable = true
    if not existing then
        configure(machine, config or { mode = def.mode }, direction)
        local energy = (pending and pending.energy) or (stale and stale.energy)
        if energy then machine.energy = math.min(energy, machine.electric_buffer_size) end
        if stale then put_contents(machine, stale.contents, shell) end
        if pending and pending.contents then put_contents(machine, pending.contents, shell) end
        if not config and not no_snap then snap(machine) end
    end
    local r = { shell = shell, machine = machine }
    register(r)
    if pending and pending.wires and not restore_wires(shell, pending.wires) then
        log("Paranoidal loader: could not reconnect all upgrade wires at " .. key)
    end
    connect_pair(r)
    replace_shell(r, true) -- also syncs disabled_by_script
    -- Belt-aware mods (Factorissimo connections, statistics) see the worker being built.
    if not existing then script.raise_script_built { entity = machine } end
    return r
end

local function wrap(machine)
    if record(machine) then return record(machine) end
    local shell = machine.surface.create_entity {
        name = defs.shell(machine.name, machine.loader_type), position = machine.position,
        direction = machine.direction, force = machine.force, quality = machine.quality,
        create_build_effect_smoke = false,
    }
    if not valid(shell) then
        log("Paranoidal loader: cannot wrap existing native loader " .. machine.name)
        return nil
    end
    shell.health = machine.health
    shell.last_user = machine.last_user
    local wires = external_wires(machine)
    local r = attach(shell, nil, machine, true)
    if not r then return nil end
    restore_wires(shell, wires)
    sync_link(r)
    -- Never sever a working edge until both legs of its replacement exist.
    for _, wire in ipairs(wires) do
        if wire.target.valid then
            local a = shell.get_wire_connector(wire.id, false)
            local b = machine.get_wire_connector(wire.id, false)
            if a and b and a.is_connected_to(wire.target, wire.origin)
                and a.is_connected_to(b, defines.wire_origin.script) then
                b.disconnect_from(wire.target, wire.origin)
            end
        end
    end
    return r
end

-- A zero count across both prototype sets and all forces proves that both surface scans would be empty.
local function has_loaders()
    for _, force in pairs(game.forces) do
        for _, name in ipairs(shell_names) do
            if force.get_entity_count(name) > 0 then return true end
        end
        for _, name in ipairs(machine_names) do
            if force.get_entity_count(name) > 0 then return true end
        end
    end
    return false
end

-- Only adopt an unclaimed native worker of the same prototype and quality.
-- An incompatible worker already occupying the site is not a free slot.
local function find_worker(shell)
    local conflict
    for _, machine in pairs(shell.surface.find_entities_filtered {
        name = defs.shells[shell.name].machine, position = shell.position, force = shell.force,
    }) do
        if not record(machine) and same_site(shell, machine) then
            if matching_worker(shell, machine) then return machine end
            conflict = machine
        end
    end
    return nil, conflict
end

function M.init()
    state()
    if not has_loaders() then return end
    -- Reconcile only this feature's native 1x2 loaders.
    -- Existing native machines are wrapped in place: contents, energy and filters survive.
    for _, surface in pairs(game.surfaces) do
        local conflicts = {}
        for _, shell in pairs(#shell_names > 0 and surface.find_entities_filtered {
            type = "constant-combinator", name = shell_names,
        } or {}) do
            if valid(shell) and defs.shells[shell.name] then
                local r = record(shell)
                if not r or not valid(r.machine) then
                    if r then unregister(r) end
                    local existing, conflict = find_worker(shell)
                    if conflict then
                        conflicts[conflict.unit_number] = true
                        log("Paranoidal loader: incompatible worker quality at " .. position_key(shell))
                    else
                        attach(shell, nil, existing, true)
                    end
                elseif matching_worker(shell, r.machine) and record(r.machine) == r then
                    r.machine.destructible = false
                    r.machine.operable = true
                    connect_pair(r)
                    replace_shell(r, true)
                end
            end
        end
        for _, machine in pairs(#machine_names > 0 and surface.find_entities_filtered {
            type = "loader", name = machine_names,
        } or {}) do
            if valid(machine) and defs.machines[machine.name] and not conflicts[machine.unit_number] then
                local r = record(machine)
                if not r then wrap(machine)
                elseif r.unreleased and not valid(r.shell) then remove(r, nil, false, false) end
            end
        end
    end
end

-- Pure prototype cache (identical on every peer): names whose entities have no wire connectors.
local wireless = {}
local function built(event)
    local shell = event.entity
    if not valid(shell) then return end
    if defs.shells[shell.name] then
        attach(shell, event.tags and event.tags[TAG], nil, nil, nil, event.player_index or event.robot or event.platform)
    elseif defs.machines[shell.name] then
        -- A script may explicitly create the native prototype rather than the placing shell.
        wrap(shell)
    elseif not wireless[shell.name] and next(state().shells) then
        -- A revived blueprint neighbour may bring a wire to an existing shell.
        local ok, connectors = pcall(shell.get_wire_connectors, false)
        if not ok then
            -- Different inner prototypes share the same entity-ghost name.
            if shell.type ~= "entity-ghost" then wireless[shell.name] = true end
            return
        end
        if not connectors then return end
        local synced
        for _, connector in pairs(connectors) do
            for _, wire in pairs(connector.connections) do
                local r = wire.target.valid and record(wire.target.owner)
                if r and not (synced and synced[r]) then
                    synced = synced or {}
                    synced[r] = true
                    sync_link(r)
                end
            end
        end
    end
end
local function cloned(event)
    local source, destination = event.source, event.destination
    if not valid(destination) then return end
    if defs.shells[destination.name] then
        local source_record = active_record(source)
        local config = source_record and configuration(source_record.machine)
        local existing, conflict = find_worker(destination)
        if conflict or record(destination) then return end
        local pair = attach(destination, config, existing, true)
        if not pair or record(destination) ~= pair or record(pair.machine) ~= pair then return end
        if not existing and source_record then
            state().pending["shell-clone:" .. pair.shell_id] = {
                tick = game.tick, placeholder = pair.machine, source_id = source_record.machine_id,
            }
        end
        if source_record and source_record.held_for_removal then
            pair.held_for_removal = true
            sync_disabled(pair)
        end
    elseif defs.machines[destination.name] then
        -- clone_area may clone both members in either order. Prefer the engine's native
        -- clone, which already contains the exact transport-line contents and energy.
        local shells = destination.surface.find_entities_filtered { type = "constant-combinator", position = destination.position, force = destination.force }
        for _, shell in pairs(shells) do
            local r = record(shell)
            local key = r and ("shell-clone:" .. r.shell_id)
            local pending = key and state().pending[key]
            if pending and pending.tick == game.tick and valid(source) and pending.source_id == source.unit_number
                and pending.placeholder == r.machine and matching_worker(shell, destination) and matching_worker(shell, r.machine) then
                local old = r.machine
                if old == destination or record(destination) then return end
                state().pending[key] = nil
                close_viewers(r)
                if not matching_worker(shell, old) or not matching_worker(shell, destination)
                    or record(shell) ~= r or record(old) ~= r or record(destination) or not old.can_be_destroyed() then break end
                -- attach may have restored cargo from a pending upgrade or a stale
                -- worker here. It belongs to this site, not to the native clone.
                local contents = take_contents(old)
                if not contents then break end
                local origin = { surface = old.surface, position = old.position, force = old.force }
                unregister(r)
                local removed = old.destroy { raise_destroy = true }
                if not removed and valid(old) then
                    if matching_worker(shell, old) and not record(shell) and not record(old) then register(r) end
                    put_contents(record(old) == r and old or nil, contents, origin)
                    break
                end
                -- Same disposition as pending cargo when the native clone arrives first.
                put_contents(nil, contents, origin)
                if not matching_worker(shell, destination) or record(shell) or record(destination) then break end
                r.machine = destination
                local source_record = active_record(source)
                r.held_for_removal = source_record and source_record.held_for_removal or nil
                destination.destructible = false; destination.minable_flag = false; destination.operable = true
                register(r); connect_pair(r); replace_shell(r, true)
                return
            end
        end
        -- Leave until the end of this tick: its shell clone may follow it.
        if valid(destination) and not record(destination) then
            state().pending["clone:" .. destination.unit_number] = { tick = game.tick, clone = destination }
        end
    end
end

local function update_status(r)
    if not paired(r) then return end
    local status = r.machine.status
    local diode = status == nil and defines.entity_status_diode.green
        or status_diodes[status] or defines.entity_status_diode.yellow
    local label = "entity-status." .. (status_keys[status] or "working")
    -- Compare the actual entity property: replacement/reload/other writers need no cache invalidation.
    local current = r.shell.custom_status
    if current and current.diode == diode and type(current.label) == "table"
        and #current.label == 1 and current.label[1] == label then return end
    r.shell.custom_status = { diode = diode, label = { label } }
end

-- Planners list the input and output shells as two identical entries: see loader-planners.
local function extend_cursor_planner(player)
    if not (player and player.valid) then return end
    local stack = player.cursor_stack
    if stack and stack.valid_for_read then
        planners.extend(stack)
    elseif player.cursor_record then
        planners.extend(player.cursor_record)
    end
end

-- Mining by hand loses settings that the undo ghost would need: tag the undo action.
local function tag_undo(entry)
    local player = game.get_player(entry.player_index)
    if not (player and player.valid) then return end
    local stack = player.undo_redo_stack
    for i = 1, math.min(stack.get_undo_item_count(), 3) do
        for j, action in ipairs(stack.get_undo_item(i)) do
            local target = action.target
            if action.type == "removed-entity" and target and target.name == entry.name
                and (not action.surface_index or action.surface_index == entry.surface_index)
                and near(target.position, entry.position) and not (action.tags and action.tags[TAG]) then
                stack.set_undo_tag(i, j, TAG, entry.config)
                return
            end
        end
    end
end
local function undo_applied(e)
    local player = game.get_player(e.player_index)
    for _, action in ipairs(e.actions or {}) do
        local config = action.type == "removed-entity" and action.tags and action.tags[TAG]
        local target = action.target
        if type(config) == "table" and target and defs.shells[target.name] then
            local surface = game.get_surface(action.surface_index or (player and player.surface_index) or 1)
            if surface then
                for _, ghost in pairs(surface.find_entities_filtered { ghost_name = target.name, position = target.position }) do
                    local tags = ghost.tags or {}
                    tags[TAG] = config
                    ghost.tags = tags
                end
                -- Restored instantly (editor, cheat mode): configure the live worker.
                for _, shell in pairs(surface.find_entities_filtered { name = target.name, position = target.position }) do
                    local r = active_record(shell)
                    if r then
                        configure(r.machine, config, r.machine.direction)
                        replace_shell(r, true)
                    end
                end
            end
        end
    end
end

-- Preserve earlier zzz handlers; this module never takes over lifecycle registration.
local function on(event, callback)
    local previous = script.get_event_handler(event)
    script.on_event(event, function(e)
        if previous then previous(e) end
        callback(e)
    end)
end
on(defines.events.on_forces_merging, function(e)
    cargo.merge_force(e)
    -- Unclaimed upgrades are not held pages yet. Their spill must use
    -- the surviving force even if the replacement never arrives.
    for _, pending in pairs(state().pending) do
        if pending.force == e.source then pending.force = e.destination end
    end
end)
local entities = require("controls.entity-events")
local loader_filters = {}
for _, names in ipairs({shell_names, machine_names}) do
    for _, name in ipairs(names) do loader_filters[#loader_filters + 1] = {filter = "name", name = name} end
end
entities.built(built) -- Any new neighbour can bring a circuit wire to a shell.
entities.on(defines.events.on_entity_cloned, cloned, loader_filters)
-- A hand fast-replace announces itself with on_pre_build at the replaced position.
on(defines.events.on_pre_build, function(e)
    local s = state()
    if not next(s.shells) then return end
    s.pre_build = s.pre_build or {}
    local player = game.get_player(e.player_index)
    s.pre_build[e.player_index] = player and { tick = e.tick, position = e.position, surface = player.surface_index } or nil
end)
entities.on(defines.events.on_player_mined_entity, function(e)
    local r = record(e.entity)
    if not r then return end
    local s = state()
    local p = s.pre_build and s.pre_build[e.player_index]
    local replacing = p and p.tick == e.tick and valid(r.shell) and p.surface == r.shell.surface.index and near(p.position, r.shell.position)
    if replacing then s.pre_build[e.player_index] = nil end
    if not replacing and paired(r) then
        s.undo_queue = s.undo_queue or {}
        s.undo_queue[#s.undo_queue + 1] = {
            tick = e.tick, player_index = e.player_index, surface_index = r.shell.surface.index,
            name = r.shell.name, position = r.shell.position, config = configuration(r.machine),
        }
    end
    remove(r, e.buffer, replacing and {actor = e.player_index})
end, loader_filters)
local function mined_automatically(e)
    local r = record(e.entity)
    if not r then return end
    -- A robot upgrade mines the old shell while its upgrade order is still set.
    local replacement
    if valid(r.shell) and r.shell.to_be_upgraded() then
        local target, quality = r.shell.get_upgrade_target()
        local def = target and defs.shells[target.name]
        replacement = {actor = e.robot or e.platform, target = def and def.machine, quality = quality and quality.name}
    end
    remove(r, e.buffer, replacement)
end
entities.on(defines.events.on_robot_mined_entity, mined_automatically, loader_filters)
entities.on(defines.events.on_space_platform_mined_entity, mined_automatically, loader_filters)
on(defines.events.on_undo_applied, undo_applied)
-- The engine leaves a ghost of the dying shell. Drop the internal script link first,
-- otherwise the ghost keeps dangling red/green connections to the destroyed loader.
-- The loader settings are handed to that ghost so robots rebuild it configured.
on(defines.events.on_entity_died, function(e)
    local r = record(e.entity)
    if not r then return end
    if paired(r) then
        local s = state()
        s.dying = s.dying or {}
        s.dying[r.shell_id] = configuration(r.machine)
        for _, id in ipairs(wire_ids) do
            local a = r.shell.get_wire_connector(id, false)
            local b = r.machine.get_wire_connector(id, false)
            if a and b then a.disconnect_from(b, defines.wire_origin.script) end
        end
    end
    remove(r, nil, false)
end)
on(defines.events.on_post_entity_died, function(e)
    local s = state()
    local config = s.dying and e.unit_number and s.dying[e.unit_number]
    if not config then return end
    s.dying[e.unit_number] = nil
    local ghost = e.ghost
    if not valid(ghost) then return end
    for _, connector in pairs(ghost.get_wire_connectors(false)) do
        connector.disconnect_all(defines.wire_origin.script)
    end
    local tags = ghost.tags or {}
    tags[TAG] = config
    ghost.tags = tags
end)
on(defines.events.script_raised_destroy, function(e)
    local r = record(e.entity)
    if r then
        local shell = r.shell
        if detach_split(r) then return end
        remove(r, nil, nil, true, e.entity)
        if valid(shell) and shell ~= e.entity and not record(shell) then shell.destroy() end
    end
end)
-- A shell on the worker's tile that has no worker of its own.
local function unattached_shell(machine)
    for _, shell in pairs(machine.surface.find_entities_filtered {
        type = "constant-combinator", position = machine.position, force = machine.force,
    }) do
        if defs.shells[shell.name] and not record(shell) and near(machine.position, shell.position) then return shell end
    end
end
on(defines.events.on_object_destroyed, function(e)
    local entry = state().registrations[e.registration_number]
    if not entry then return end
    local r = entry.record
    if detach_split(r) then return end
    -- The shell was fast-replaced by a script without any built event:
    -- hand this worker's state over to the new shell instead of dropping it.
    if entry.kind == "shell" and valid(r.machine) then
        local orphan = unattached_shell(r.machine)
        if orphan and attach(orphan, nil, nil, false, r) then return end
        if r.unreleased or record(r.machine) ~= r then return end
    end
    local shell = r.shell
    remove(r, nil, false, true)
    if valid(shell) and not record(shell) then shell.destroy() end
end)
on(defines.events.on_player_rotated_entity, function(e)
    local r = active_record(e.entity)
    if r then
        if e.entity == r.shell then
            -- The player rotated a combinator, not a loader. Let the native loader
            -- perform its own rotation (including input/output switching at a chest).
            -- No by_player: avoid recursively raising this event for the worker.
            local reverse = (r.shell.direction - e.previous_direction) % 16 == 12
            if r.machine.rotate { reverse = reverse } then
                -- A mode reversal can leave the worker facing the chest but detached.
                r.machine.update_connections()
            end
        end
        -- Also restores the shell if native rotation was refused. An event raised
        -- directly for the worker has already rotated it: do not rotate it twice.
        replace_shell(r)
    end
end)
-- Flipping a combinator only toggles its mirrored sprite, or also reverses it when the
-- flip runs along its axis. A loader is symmetric across its axis: keep only the reversal,
-- with the same mode, so the container end moves exactly as in a flipped blueprint.
on(defines.events.on_player_flipped_entity, function(e)
    local r = active_record(e.entity)
    if not r then return end
    clear_mirroring(r.shell)
    if e.entity == r.shell and r.shell.direction ~= r.machine.direction then
        r.machine.direction = r.shell.direction
        r.machine.update_connections()
    end
    replace_shell(r)
end)
-- Rebuild the worker under its moved shell with the same settings, energy and belt items.
-- If it cannot stand there, it is rebuilt where it was; returns whether it followed.
local function relocate_worker(r)
    local old, shell = r.machine, r.shell
    if not old.can_be_destroyed() or old.force ~= shell.force or old.surface ~= shell.surface then return false end
    local surface, from, expected = old.surface, old.position, shell.position
    local saved = {
        config = configuration(old), energy = old.energy, contents = take_contents(old),
        name = old.name, quality = old.quality, force = old.force, direction = old.direction,
    }
    if not saved.contents then return false end
    local origin = {surface = surface, position = from, force = saved.force}
    local function still_here(entity, position)
        return valid(entity) and surface.valid and saved.force.valid and entity.surface == surface
            and entity.force == saved.force and near(entity.position, position)
    end
    close_viewers(r)
    if not still_here(old, from) or not still_here(shell, expected) or record(old) ~= r or record(shell) ~= r then
        put_contents(still_here(old, from) and record(old) == r and old or nil, saved.contents, origin)
        return false
    end
    unregister(r)
    local retired = old.destroy { raise_destroy = true }
    if not retired and valid(old) then
        if still_here(old, from) and still_here(shell, expected) and not record(shell) and not record(old) then
            register(r)
            put_contents(old, saved.contents, origin)
        else
            put_contents(nil, saved.contents, origin)
        end
        return false
    end
    if not still_here(shell, expected) or record(shell) then
        put_contents(nil, saved.contents, origin)
        return false
    end
    local function create(position, direction)
        return surface.create_entity {
            name = saved.name, position = position, direction = direction, type = saved.config.mode,
            force = saved.force, quality = saved.quality, create_build_effect_smoke = false,
        }
    end
    local direction = shell.direction
    local machine = create(shell.position, direction)
    local followed = valid(machine)
    if not followed then
        direction = saved.direction
        machine = create(from, direction)
    end
    if not valid(machine) then
        log("Paranoidal loader: worker lost while moving its shell")
        put_contents(nil, saved.contents, { surface = surface, position = from, force = saved.force })
        return false
    end
    machine.destructible = false
    machine.minable_flag = false
    machine.operable = true
    configure(machine, saved.config, direction)
    machine.energy = math.min(saved.energy, machine.electric_buffer_size)
    put_contents(machine, saved.contents, machine)
    r.machine = machine
    register(r)
    connect_pair(r)
    sync_disabled(r)
    script.raise_script_built { entity = machine }
    return followed
end
on(defines.events.script_raised_teleported, function(e)
    local r = record(e.entity)
    if r and valid(r.machine) and valid(r.shell) then
        if record(r.shell) ~= r or record(r.machine) ~= r or r.machine.force ~= r.shell.force
            or r.machine.quality ~= r.shell.quality then return end
        local moved, other = e.entity, e.entity == r.shell and r.machine or r.shell
        if other.surface.index ~= moved.surface.index then
            r.split = true
            close_viewers(r)
            log("Paranoidal loader: unsupported cross-surface teleport event")
            return
        end
        -- Passing a surface argument is forbidden for these entity types, even
        -- for the current surface. Do not raise another teleport event recursively.
        -- The engine never teleports belt-connectable entities: a moved shell gets its
        -- worker rebuilt at the new place instead.
        if not other.teleport(moved.position) and not (moved == r.shell and relocate_worker(r)) then
            if not valid(moved) or (record(moved) and record(moved) ~= r) then return end
            if not moved.teleport(e.old_position) then
                r.split = true
                close_viewers(r)
                log("Paranoidal loader: paired teleport and rollback both refused")
                return
            end
            log("Paranoidal loader: rejected an unsupported paired teleport")
            -- A rotate-and-move (dollies) may have turned the shell: follow the worker again.
            if paired(r) then
                r.split = nil
                connect_pair(r)
                replace_shell(r)
            end
            return
        end
        if not (valid(r.machine) and valid(r.shell) and record(r.machine) == r and record(r.shell) == r
            and r.shell.force == r.machine.force and r.shell.surface == r.machine.surface
            and near(r.shell.position, r.machine.position)) then return end
        r.split = nil
        r.machine.direction = r.shell.direction
        r.machine.update_connections()
        connect_pair(r)
    end
end)
on(defines.events.on_marked_for_deconstruction, function(e)
    local r = record(e.entity); if r then sync_disabled(r) end
end)
on(defines.events.on_cancelled_deconstruction, function(e)
    local r = record(e.entity); if r then sync_disabled(r) end
end)
on(defines.events.on_entity_settings_pasted, function(e)
    local source, destination = active_record(e.source), active_record(e.destination)
    -- Any source (e.g. an ordinary constant combinator) may paste signal sections.
    if destination and valid(destination.shell) and e.destination == destination.shell then
        clear_shell_signals(destination.shell)
    end
    if source and destination and valid(source.machine) and valid(destination.machine) then
        local config = configuration(source.machine)
        local direction = destination.machine.direction
        if config.mode ~= destination.machine.loader_type then direction = (direction + 8) % 16 end
        configure(destination.machine, config, direction)
        replace_shell(destination, true); sync_link(destination)
    end
end)
on_blueprint(on, function(blueprint, index, entity)
    local r = active_record(entity)
    if r then blueprint.set_blueprint_entity_tag(index, TAG, configuration(r.machine)) end
end)
-- The shell has no window of its own: redirect to the native loader window.
-- The machine also raises on_gui_opened; only the shell is redirected.
local function sync_viewed(index, seen)
    local r = state().viewers[index]
    if r and valid(r.shell) and valid(r.machine) and not (seen and seen[r]) then
        if seen then seen[r] = true end
        replace_shell(r); update_status(r)
    end
end
on(defines.events.on_gui_opened, function(e)
    local entity = e.entity
    local r = record(entity)
    if not paired(r) then return end
    local player = game.get_player(e.player_index)
    if not player or not r.machine.operable or not r.shell.operable then return end
    if entity == r.shell then
        sync_link(r) -- drop a stale link whose external wire's other end is gone
        player.opened = r.machine
    elseif entity == r.machine then
        state().viewers[e.player_index] = r
        lane_actions.open(player, r.machine)
    end
end)
on(defines.events.on_gui_click, function(e) lane_actions.click(e, active_record) end)
on(defines.events.on_gui_closed, function(e)
    if e.item then planners.extend(e.item) end
    local r = state().viewers[e.player_index]
    if r and e.entity and r.machine == e.entity then
        lane_actions.close(game.get_player(e.player_index))
        -- The native window may toggle input/output: follow it with the shell.
        sync_viewed(e.player_index)
        state().viewers[e.player_index] = nil
    end
end)
on(defines.events.on_selected_entity_changed, function(e)
    local r = record(game.get_player(e.player_index).selected)
    if r then update_status(r) end
end)
-- Constant-time idle cost: update only players' inspected loaders, not every loader.
-- No wire-connected event exists: watch the selected shell and the actual drag source.
-- Flush previous endpoints once, rather than retaining every shell hovered this session.
local circuit_wires = { ["red-wire"] = true, ["green-wire"] = true }
local function wiring()
    local s = state()
    if not s.wiring then s.wiring = {} end
    return s.wiring
end
local function stop_wiring(index)
    local w = wiring()
    for _, r in pairs(w[index] or {}) do sync_link(r) end
    w[index] = nil
end
on(defines.events.on_player_cursor_stack_changed, function(e)
    local player = game.get_player(e.player_index)
    local stack = player and player.cursor_stack
    local w = wiring()
    if stack and stack.valid_for_read and circuit_wires[stack.name] then
        w[e.player_index] = w[e.player_index] or {}
    elseif w[e.player_index] then
        stop_wiring(e.player_index)
    end
    extend_cursor_planner(player)
end)
-- A player who leaves keeps nothing watched or viewed.
for _, event in ipairs({ defines.events.on_player_left_game, defines.events.on_player_removed }) do
    on(event, function(e)
        stop_wiring(e.player_index)
        state().viewers[e.player_index] = nil
        local s = state()
        if s.pre_build then s.pre_build[e.player_index] = nil end
    end)
end
on(defines.events.on_tick, function(e)
    local s = state()
    -- No queues or wiring work: only the twice-per-second inspection pass
    -- remains, and even that is unnecessary when no loaders exist.
    if not (s.wiring and next(s.wiring) or s.replace_queue and next(s.replace_queue)
        or s.undo_queue and s.undo_queue[1] or s.retries and s.retries[e.tick] or next(s.pending)
        or e.tick % 30 == 0 and (next(s.shells) or next(s.viewers))) then return end
    local linked
    for index, watched in pairs(wiring()) do
        local player = game.get_player(index)
        local selected, dragged
        if player and player.connected then
            selected = record(player.selected)
            local target = player.drag_target
            dragged = target and record(target.target_entity)
        end
        if selected then watched[selected.shell_id] = selected end
        if dragged then watched[dragged.shell_id] = dragged end
        for id, w in pairs(watched) do
            if valid(w.shell) and valid(w.machine) and id == w.shell_id then
                linked = linked or {}
                if not linked[w] then sync_link(w); linked[w] = true end
                if w ~= selected and w ~= dragged then watched[id] = nil end
            else
                watched[id] = nil
            end
        end
    end
    if s.replace_queue and next(s.replace_queue) then
        local queue = s.replace_queue
        s.replace_queue = {}
        for id, r in pairs(queue) do
            if s.shells[id] == r and replace_shell(r) == false and s.shells[id] == r then
                -- Retry a transient refusal just once, not every tick on a blocked site.
                local due = e.tick + 30
                s.retries = s.retries or {}
                s.retries[due] = s.retries[due] or {}
                s.retries[due][id] = r
            end
        end
    end
    local retries = s.retries and s.retries[e.tick]
    if retries then
        s.retries[e.tick] = nil
        for id, r in pairs(retries) do
            if s.shells[id] == r then replace_shell(r) end
        end
        if not next(s.retries) then s.retries = nil end
    end
    if s.undo_queue and #s.undo_queue > 0 then
        local queue = s.undo_queue
        s.undo_queue = {}
        for _, entry in ipairs(queue) do
            local ok, err = pcall(tag_undo, entry)
            if not ok then log("Paranoidal loader: undo tag failed: " .. tostring(err)) end
        end
    end
    for key, pending in pairs(s.pending) do
        if pending.tick < e.tick then
            s.pending[key] = nil
            if valid(pending.clone) and not record(pending.clone) then wrap(pending.clone) end
            -- An upgrade that never arrived: its belt items are not lost.
            end_pending(pending)
        end
    end
    if e.tick % 30 == 0 then
        local seen
        for index, r in pairs(s.viewers) do
            local player = game.get_player(index)
            if player and player.connected and valid(r.machine) and player.opened == r.machine then
                seen = seen or {}
                sync_viewed(index, seen)
            else
                s.viewers[index] = nil
                if player then lane_actions.close(player) end
            end
        end
        for _, player in pairs(game.connected_players) do
            local r = record(player.selected)
            if r and not (seen and seen[r]) then
                seen = seen or {}
                seen[r] = true
                update_status(r)
            end
        end
    end
end)
return M
