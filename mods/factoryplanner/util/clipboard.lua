if helpers.stage ~= "runtime" then return {} end

local Object = require("backend.data.Object")
local unpackers = {
    FactoryItem = require("backend.data.FactoryItem").unpack,
    Floor = require("backend.data.Floor").unpack,
    Line = require("backend.data.Line").unpack,
    Machine = require("backend.data.Machine").unpack,
    Beacon = require("backend.data.Beacon").unpack,
    Fuel = require("backend.data.Fuel").unpack,
    Module = require("backend.data.Module").unpack
}

local _clipboard = {}

---@alias CopyableObject FactoryItem | Floor | Line | Machine | Beacon | Module | Fuel | SimpleItem
---@alias CopyableObjectClass "FactoryItem" | "Floor" | "Line" | "Machine" | "Beacon" | "Module" | "Fuel" | "SimpleItem"
---@alias CopyableObjectParent Factory | Floor | Line | ModuleSet | Machine

---@class ClipboardEntry
---@field class CopyableObjectClass
---@field packed_object PackedObject
---@field parent CopyableObjectParent? Legacy copies only

-- Copies the given object into the player's clipboard as a packed object
---@param player LuaPlayer
---@param object CopyableObject
---@param cut boolean? Whether the object is about to be removed
function _clipboard.copy(player, object, cut)
    local player_table = lib.globals.player_table(player)
    player_table.clipboard = {
        class = object.class,
        -- A clipboard must not keep an entire deleted plan and its inventories alive.
        packed_object = object:pack(true)
    }  ---@as ClipboardEntry

    local message = (cut) and "fp.cut_into_clipboard" or "fp.copied_into_clipboard"
    lib.cursor.create_flying_text(player, {message, {"fp.pu_" .. object.class:lower(), 1}})
    lib.gui.run_refresh(player, "paste_button")
end

-- Resolve the packed snapshot against the new owner, never the transient state of
-- the source line. A machine/beacon may lose a subset of its modules on paste.
local function prepare(clip, target, player)
    local class, packed = clip.class, clip.packed_object
    local unpacker = unpackers[class]
    if class == "SimpleItem" then
        local item = lib.flib.shallow_copy(packed)
        item.proto = prototyper.util.validate_prototype_object(item.proto, "type")
        if not item.proto.simplified then return item end
    elseif class == "Fuel" then
        local fuel = unpacker(packed, nil)
        fuel.proto = prototyper.util.validate_prototype_object(fuel.proto, "combined_category")
        if not fuel.proto.simplified then return fuel end
    elseif class == "Module" then
        local set = target.class == "Module" and target.parent or target.module_set
        if not set or set.parent.proto.simplified then return nil end
        local module = unpacker(packed, set)
        if module:validate(player) then return module end
    elseif class == "Machine" or class == "Beacon" then
        if target.class ~= class or not target.parent then return nil end
        local candidate = unpacker(packed, target.parent)
        candidate:validate(player)
        if not candidate.proto.simplified and not candidate.quality_proto.simplified then return candidate end
    elseif unpacker then
        local candidate = unpacker(packed)
        if candidate:validate(player) then return candidate end
    end
end

local accepts = {
    FactoryItem = {SimpleItem=true, FactoryItem=true, Fuel=true},
    Line = {Line=true, Floor=true}, Machine = {Machine=true, Module=true},
    Beacon = {Beacon=true, Module=true}, Module = {Module=true}
}
accepts.SimpleItem, accepts.Fuel, accepts.Floor = accepts.FactoryItem, accepts.FactoryItem, accepts.Line

-- Tries pasting the player's clipboard content onto the given target
---@param player LuaPlayer
---@param target CopyableObject
---@return boolean success
function _clipboard.paste(player, target)
    local clip = lib.globals.player_table(player).clipboard

    if clip == nil then
        lib.cursor.create_flying_text(player, {"fp.clipboard_empty"})
        return false
    else
        local success, error = false, "incompatible_class"
        if accepts[target.class] and accepts[target.class][clip.class] then
            local clone = Object.detached(prepare, clip, target, player)
            if clone then success, error = target:paste(clone, player)
            else error = "incompatible" end
        end

        if success then  -- objects in the clipboard are always valid since it resets on_config_changed
            local message = {"fp.pasted_from_clipboard", {"fp.pu_" .. clip.class--[[@as string]]:lower(), 1}}
            lib.cursor.create_flying_text(player, message--[[@as LocalisedString]])

            solver.update(player)
            lib.gui.run_refresh(player, "production")
        else
            local object_lower = {"fp.pl_" .. clip.class--[[@as string]]:lower(), 1}
            local target_lower = {"fp.pl_" .. target.class:lower(), 1}

            if error == "incompatible_class" then
                lib.cursor.create_flying_text(player, {"fp.clipboard_incompatible_class", object_lower, target_lower})
            elseif error == "incompatible" then
                lib.cursor.create_flying_text(player, {"fp.clipboard_incompatible", object_lower})
            elseif error == "already_exists_as_product" or error == "already_exists_as_ingredient" then
                local category = (error == "already_exists_as_product") and "product" or "ingredient"
                lib.cursor.create_flying_text(player, {"fp.item_already_defined_" .. category})
            elseif error == "no_empty_slots" then
                lib.cursor.create_flying_text(player, {"fp.clipboard_no_empty_slots"})
            elseif error == "temperature_not_set" then
                lib.cursor.create_flying_text(player, {"fp.clipboard_temperature_not_set"})
            end
        end
        return success
    end
end

---@param player LuaPlayer
---@param dummy FactoryItem | Line
---@param parent Factory | Floor
function _clipboard.dummy_paste(player, dummy, parent)
    ---@diagnostic disable-next-line: param-type-mismatch
    parent:insert(dummy)
    if not _clipboard.paste(player, dummy) then
        -- Prevent collapsing the floor on `Floor:remove()`
        ---@diagnostic disable-next-line: param-type-mismatch
        parent:remove(dummy, true)
    end
end

---@param player LuaPlayer
---@param classes table<CopyableObjectClass, boolean>
---@return boolean present
function _clipboard.check_classes(player, classes)
    local clip = lib.globals.player_table(player).clipboard
    return (clip ~= nil and classes[clip.class] == true)
end

return _clipboard
