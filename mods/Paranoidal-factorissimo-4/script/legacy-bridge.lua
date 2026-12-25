-- Factorio transfers storage, render objects and script inventories via migrates_from.
-- Keep render IDs and inventory references intact. Rebuild only the old GUI, whose
-- window structure can differ from the current dispatcher and preview.
local OLD_MOD = "factorissimo-2-notnotmelon"
local GUI_ROOTS = {"top", "left", "center", "screen", "goal", "relative"}
local SHARED = {mod_gui_top_frame = true, mod_gui_button_flow = true, mod_gui_frame_flow = true}

local function reset_migrated_gui()
    for _, player in pairs(game.players) do
        local gui = player.gui
        local top = gui.top
        local bar = top.mod_gui_button_flow or (top.mod_gui_top_frame and top.mod_gui_top_frame.mod_gui_inner_frame)
        local button = bar and bar.factorissimo_dispatch_button
        if button and button.valid and button.get_mod() == script.mod_name then button.destroy() end
        for _, name in ipairs(GUI_ROOTS) do
            for _, element in pairs(gui[name].children) do
                if element.valid and element.get_mod() == script.mod_name and not SHARED[element.name] then
                    element.destroy()
                end
            end
        end
    end
    if storage.dispatch then storage.dispatch.open = {} end
    storage.fancy_preview_active = {}
end

factorissimo.on_event(factorissimo.events.on_init(), function(event)
    local migrated = storage._migrated
    local old = migrated and migrated[OLD_MOD]
    -- An already converted save can contain both IDs. Its old bridge was emptied;
    -- never replace the live registries or reset the GUI on a configuration change.
    if type(old) == "table" and not next(old) then migrated[OLD_MOD] = nil end
    if event ~= nil or storage.factories ~= nil then return end

    if type(old) == "table" and type(old.factories) == "table" then
        -- Copy references, not individual deep copies: multiple indexes point to the same room.
        for key, value in pairs(old) do
            if key ~= "_migrated" then storage[key] = value end
        end
        migrated[OLD_MOD] = nil
        reset_migrated_gui()
        log("Paranoidal-factorissimo-4: Factorissimo state of factorissimo-2-notnotmelon taken over: "
            .. table_size(storage.factories) .. " factories, " .. table_size(storage.saved_factories or {}) .. " packed")
        return
    end

    for _, surface in pairs(game.surfaces) do
        if surface.name:find("%-factory%-floor$") then
            log("Paranoidal-factorissimo-4: factory floor " .. surface.name .. " exists without factory records")
            game.print({"factory-legacy-bridge-missing"}, {color = {r = 1, g = 0.3, b = 0.3}})
            return
        end
    end
end)
