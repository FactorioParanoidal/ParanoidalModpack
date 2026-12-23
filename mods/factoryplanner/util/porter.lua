if helpers.stage ~= "runtime" then return {} end

local migrator = require("backend.migrations.migrator")
local Object = require("backend.data.Object")
local Factory = require("backend.data.Factory")

local _porter = {}

---@class ExportTable
---@field export_modset ModToVersion
---@field factories PackedFactory[]

---@class ImportTable
---@field export_modset ModToVersion
---@field factories Factory[]

---@param export_table table
---@return ExportString export_string
function _porter.pack_export_string(export_table)
    return helpers.encode_string(helpers.table_to_json(export_table)) ---@as ExportString
end

---@param export_string ExportString
---@return table export_table
function _porter.unpack_export_string(export_string)
    return helpers.json_to_table(helpers.decode_string(export_string)--[[@as string]]) ---@as table
end


-- Converts the given factories into a factory exchange string
---@param factories Factory[]
---@return ExportString
function _porter.generate_export_string(factories)
    local export_table = {
        export_modset = storage.installed_mods,
        factories = {}
    }

    for _, factory in ipairs(factories) do
        table.insert(export_table.factories, factory:pack(false))
    end

    return _porter.pack_export_string(export_table)  ---@as ExportString
end

-- Converts the given factory exchange string into a temporary Factory
---@param player LuaPlayer
---@param export_string ExportString
---@return ImportTable?
---@return string?
function _porter.process_export_string(player, export_string)
    local export_table = nil  ---@type AnyBasic?

    if not pcall(function()
        export_table = _porter.unpack_export_string(export_string)
        assert(type(export_table) == "table")
    end) then return nil, "decoding_failure" end
    ---@cast export_table ExportTable

    if not pcall(function()
        -- Works for any old version of the mod, which is not the case for other migrations
        migrator.migrate_export_table(export_table)
        assert(type(export_table.export_modset) == "table" and type(export_table.factories) == "table")
        for name, version in pairs(export_table.export_modset) do
            assert(type(name) == "string" and type(version) == "string")
        end
    end) then return nil, "migration_failure" end

    -- Include the modset at export time to be displayed to the user if a factory is invalid
    local import_table = {export_modset = export_table.export_modset, factories = {}}  ---@type ImportTable

    if not Object.try_without_index(function()
        for _, packed_factory in pairs(export_table.factories) do
            local unpacked_factory = Factory.unpack(packed_factory)
            table.insert(import_table.factories, unpacked_factory)
            -- The string can come from a save that has different substitutions applied
            unpacked_factory:refresh_lines(player)
            unpacked_factory:validate(player)
        end
    end) then
        for _, factory in ipairs(import_table.factories) do factory:destroy_blueprints() end
        return nil, "unpacking_failure"
    end

    -- This is not strictly a decoding failure, but close enough
    if #import_table.factories == 0 then return nil, "decoding_failure" end

    return import_table, nil
end

-- A preview owns only the factories that have not been accepted into a district.
---@param modal_data PorterDialogModalData?
function _porter.discard_import(modal_data)
    if not modal_data then return end
    for _, factory in pairs(modal_data.factories or {}) do
        if not factory.parent then factory:destroy_blueprints() end
    end
    modal_data.factories = nil
end

---@alias UpdatedMods table<string, { old: VersionString, current: VersionString }>

-- Creates a nice tooltip laying out which mods were added, removed and updated since the factory became invalid
---@param old_modset ModToVersion
---@return LocalisedString
function _porter.format_modset_diff(old_modset)
    if not old_modset then return "" end

    ---@type { added: ModToVersion, removed: ModToVersion, updated: UpdatedMods }
    local changes = {added={}, removed={}, updated={}}
    local new_modset = script.active_mods

    -- Determine changes by running through both sets of mods once each
    for name, current_version in pairs(new_modset) do
        local old_version = old_modset[name]
        if not old_version then
            changes.added[name] = current_version
        elseif old_version ~= current_version then
            changes.updated[name] = {old=old_version, current=current_version}
        end
    end

    for name, old_version in pairs(old_modset) do
        if not new_modset[name] then
            changes.removed[name] = old_version
        end
    end

    -- Compose tooltip from all three types of changes
    local tooltip = {"", {"fp.factory_modset_changes"}}  ---@type LocalisedString
    local current_table, next_index = tooltip, 3

    if next(changes.added) then
        current_table, next_index = lib.format.build_localised_string(
            {"fp.factory_mod_added"}, current_table, next_index)
        for name, version in pairs(changes.added) do
            current_table, next_index = lib.format.build_localised_string(
                {"fp.factory_mod_and_version", name, version}, current_table, next_index)
        end
    end

    if next(changes.removed) then
        current_table, next_index = lib.format.build_localised_string(
            {"fp.factory_mod_removed"}, current_table, next_index)
        for name, version in pairs(changes.removed) do
            current_table, next_index = lib.format.build_localised_string(
                {"fp.factory_mod_and_version", name, version}, current_table, next_index)
        end
    end

    if next(changes.updated) then
        current_table, next_index = lib.format.build_localised_string(
            {"fp.factory_mod_updated"}, current_table, next_index)
        for name, versions in pairs(changes.updated) do
            current_table, next_index = lib.format.build_localised_string(
                {"fp.factory_mod_and_versions", name, versions.old, versions.current}, current_table, next_index)
        end
    end

    -- Return an empty string if no changes were found, ie. the tooltip is still only the header
    return (table_size(tooltip--[[@as table]]) == 2) and "" or tooltip
end

-- Adds given export_string-factories to the current factory
---@param player LuaPlayer
---@param export_string ExportString
function _porter.add_factories(player, export_string)
    local district = lib.context.get(player, "District")
    if not district then return false end
    local import_table = lib.porter.process_export_string(player, export_string)
    if not import_table then return false end
    local first_factory = nil

    for _, factory in ipairs(import_table.factories) do
        district:insert(factory)
        if not factory.valid then factory:repair(player) end
        solver.update(player, factory)
        first_factory = first_factory or factory
    end
    ---@cast first_factory Factory

    lib.context.set(player, first_factory)
    return true
end

return _porter
