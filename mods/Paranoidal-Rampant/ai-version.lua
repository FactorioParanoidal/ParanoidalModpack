-- Only startup settings are available when the entry point chooses its imports.
-- Saved state arrives later, immediately before on_load. Never hand a map to
-- the other engine, even on a configuration change or a multiplayer join.
local legacy = settings.startup["rampantFixed--legacyAI"].value
local version = {legacy = legacy}

function version.bind(init, load)
    script.on_init(function()
        init()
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
