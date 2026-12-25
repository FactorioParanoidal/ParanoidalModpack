-- Equipment conversion and rollback adapted from Shortcuts-ick control.lua.
-- Copyright (c) 2022 npc_strider, ickputzdirwech. See LICENSE.txt.
local sync = require("scripts.on-player-created")
local switch = {}
local supported = { ["active-defense-equipment"]=true, ["belt-immunity-equipment"]=true, ["night-vision-equipment"]=true }

local function same_layout(a, b)
    local x, y = a.shape, b.shape
    if x.width ~= y.width or x.height ~= y.height or (x.points == nil) ~= (y.points == nil) then return false end
    if x.points then
        if #x.points ~= #y.points then return false end
        for i, point in ipairs(x.points) do
            if point.x ~= y.points[i].x or point.y ~= y.points[i].y then return false end
        end
    end
    local ac, bc = a.equipment_categories, b.equipment_categories
    if #ac ~= #bc then return false end
    local allowed = {}
    for _, name in ipairs(ac) do allowed[name] = true end
    for _, name in ipairs(bc) do if not allowed[name] then return false end end
    return true
end

-- A disabled prototype may have zero buffer capacity. Park its charge with
-- that exact piece, not an armor slot or player index that could be reused.
local function save_charge(piece, amount)
    if amount <= 0 then return end
    storage.shortcuts_charge = storage.shortcuts_charge or {}
    local id = script.register_on_object_destroyed(piece)
    storage.shortcuts_charge[id] = {energy=amount, kind=piece.type}
end

local function put(grid, name, position, quality, energy)
    if not grid.valid then return end
    local ok, piece = pcall(grid.put, {name=name, position=position, quality=quality})
    if not (ok and piece and piece.valid) then return end
    if energy > piece.max_energy then return piece, false end
    local written = pcall(function() piece.energy = energy end)
    return piece, written and piece.valid and piece.energy == energy
end

local function replace(player, grid, piece, name, was_disabled)
    local old, new = piece.prototype, prototypes.equipment[name]
    if not (grid.valid and new and new.type == old.type and not new.burner_prototype and not piece.burner
        and not piece.to_be_removed and old.take_result and new.take_result == old.take_result
        and same_layout(old, new)) then return false end
    local position, quality = piece.position, piece.quality.name
    local old_name, grid_id, energy = piece.name, grid.unique_id, piece.energy
    local charge = storage.shortcuts_charge
    local id = was_disabled and charge and next(charge) and script.register_on_object_destroyed(piece)
    local parked = id and charge[id] and charge[id].energy or 0
    local receipt = grid.take{equipment=piece}
    if not receipt then return false end
    if id then charge[id] = nil end
    local replacement, accepted = put(grid, name, position, quality, was_disabled and energy + parked or 0)
    if accepted then
        if not was_disabled then save_charge(replacement, energy) end
        return true
    end

    -- Restore the exact old item and paused charge on a failed conversion.
    local installed = replacement and replacement.valid and replacement or nil
    if installed and grid.valid and grid.take{equipment=installed} then installed = nil end
    if not installed and grid.valid and not grid.get(position) then
        local original, restored = put(grid, old_name, position, quality, energy)
        if restored then
            save_charge(original, parked)
            return false
        end
        installed = original and original.valid and original or nil
    end
    local recovery = storage.shortcuts_uninstall_recovery or {}
    storage.shortcuts_uninstall_recovery = recovery
    recovery[#recovery+1] = {player_index=player.index, player_name=player.name,
        grid_id=grid_id, equipment=old_name, position=position, quality=quality, energy=energy + parked,
        item=not installed and receipt or nil, installed_as=installed and installed.name or nil}
    player.print({"Shortcuts-ick.recovery-needed", old_name})
    return false
end

local function set_group(player, grid, kinds, enable)
    local changed, refused = 0, 0
    for _, piece in ipairs(grid.equipment) do
        if not grid.valid then return changed, refused + 1 end
        if piece.valid and kinds[piece.type] then
            local name, disabled = sync.counterpart(piece)
            if name and disabled == enable then
                if replace(player, grid, piece, name, disabled) then changed = changed + 1
                else refused = refused + 1 end
            elseif not name and piece.name:sub(1,9) == "disabled-" then
                refused = refused + 1
            end
        end
    end
    sync.equipment(player)
    return changed, refused
end

function switch.toggle(player, kind)
    if not player.character or not supported[kind] then return end
    local grid, active = sync.equipment(player)
    if not grid then return end
    local _, refused = set_group(player, grid, {[kind]=true}, not active[kind])
    if refused > 0 then player.print({"Shortcuts-ick.switch-refused", refused}) end
end

function switch.prepare(event)
    if event.setting_type ~= "runtime-global" or event.setting ~= "ick-prepare-uninstall" then return end
    local mode = settings.global[event.setting].value
    if mode == "" then return end
    local kinds = mode == "uninstall" and supported or supported[mode] and {[mode]=true}
    if not kinds then
        game.print({"Shortcuts-ick.unknown-mode"})
    else
        local ready = not next(storage.shortcuts_uninstall_recovery or {})
        for _, player in pairs(game.players) do
            local grid = sync.armor(player)
            if grid then
                local changed, refused = set_group(player, grid, kinds, true)
                if refused > 0 then ready = false end
                if changed > 0 then player.print({"Shortcuts-ick.switch-count", changed}) end
            elseif not player.connected then
                -- Disconnected characters can be inaccessible through LuaPlayer.
                ready = false
            end
        end
        for _, record in pairs(storage.shortcuts_charge or {}) do
            if kinds[record.kind] then ready = false; break end
        end
        game.print({ready and "Shortcuts-ick.equipped-restored" or "Shortcuts-ick.uninstall-incomplete"})
    end
    settings.global[event.setting] = {value=""}
end

return switch
