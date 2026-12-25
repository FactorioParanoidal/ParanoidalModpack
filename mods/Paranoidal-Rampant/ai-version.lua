-- Only startup settings are available when the entry point chooses its imports.
-- Saved state arrives later, immediately before on_load. Never hand a map to
-- the other engine, even on a configuration change or a multiplayer join.
local legacy = settings.startup["rampantFixed--legacyAI"].value
local version = {legacy = legacy}

-- Before 9.3.0 both AI engines' data lived under RampantFixed. Only a new
-- installation imports it; removing an empty bridge must never reset a live AI.
local function takeOverLegacyState()
    local migrated = storage._migrated
    local old = migrated and migrated.RampantFixed
    if type(old) ~= "table" or type(old.universe) ~= "table" then return false end
    for key, value in pairs(old) do
        if key ~= "_migrated" then storage[key] = value end
    end
    migrated.RampantFixed = nil
    log("Paranoidal-Rampant: the Rampant state of RampantFixed is taken over (storage.version " ..
        tostring(storage.version) .. ")")
    return true
end

function version.bind(init, load)
    script.on_init(function()
        init(takeOverLegacyState())
        storage.rampantLegacyAI = legacy
    end)

    script.on_load(function()
        -- Unmarked worlds predate the selector. They cannot opt into legacy.
        -- Do not write to storage from on_load.
        local saved = storage.rampantLegacyAI == true
        if saved ~= legacy then
            local action = saved and "Включите" or "Выключите"
            local english = saved and "Enable" or "Disable"
            error("Rampant: для этой карты выбран другой ИИ. " .. action ..
                " «Старый интеллект Rampant» в настройках запуска и перезапустите игру.\n" ..
                english .. " 'Old Rampant AI' in Startup settings and restart Factorio to load this map.", 0)
        end
        load()
    end)
end

return version
