--------------------------------------------------------------------
-- If startup settings have been changed, we need to check some stuff.
-- Keep that in a separate file so the main control.lua is easier to
-- read!
--------------------------------------------------------------------


local settings_changed = {}

-- Adjust the force of hidden poles on Musk floor!
-- Runs only when the setting "BI_Show_musk_floor_in_mapview" differs from the state
-- the poles were last set for (any startup setting change of any mod calls this).
settings_changed.musk_floor = function()
    local musk = storage.bi_musk_floor_table
    if not musk or musk.use_musk_force == BioInd.UseMuskForce then
        return
    end
    log("Entered function settings_changed.musk_floor!")
    -- Look for solar panels on every surface. They determine the force poles will use
    -- if the electric grid overlay will be shown in mapview.
    local sm_panel_name = "bi-musk-mat-hidden-panel"
    local sm_pole_name = "bi-musk-mat-hidden-pole"

    -- Show the panel owner's network; do not assign all known panels to a
    -- single force. Only the historical enemy-owner workaround can use the
    -- sole populated force. A saved dummy panel cannot identify its builder.
    local old_enemy_fallback
    if not BioInd.UseMuskForce then
        for _, f in pairs(game.forces) do
            if #f.players > 0 then
                if old_enemy_fallback then old_enemy_fallback = nil; break end
                old_enemy_fallback = f.name
            end
        end
        if not game.is_multiplayer() and not old_enemy_fallback then old_enemy_fallback = "player" end
    end

    if prototypes.entity[sm_panel_name] and prototypes.entity[sm_pole_name] then
        for name, surface in pairs(game.surfaces) do
            local sm_panel = surface.find_entities_filtered { name = sm_panel_name }

            -- Look for hidden poles on position of hidden panels
            for p, panel in ipairs(sm_panel) do
                local sm_pole = surface.find_entities_filtered {
                    name = sm_pole_name,
                    position = panel.position,
                    radius = 0.01, -- by centre: hidden entities have an empty collision box
                }

                -- If more than one hidden pole exists at that position for some reason, remove all but the first!
                for i = 2, #sm_pole do
                    sm_pole[i].destroy()
                end

                -- Set force of the pole
                if sm_pole[1] then
                    local owner = panel.force
                    sm_pole[1].force = BioInd.UseMuskForce and BioInd.MuskForceName or
                        (owner.name == "enemy" and old_enemy_fallback or owner)
                end
            end
        end
    end
    musk.use_musk_force = BioInd.UseMuskForce
    log(string.format("Electric grid overlay of musk floor will be %s in map view.",
        BioInd.UseMuskForce and "hidden" or "displayed"))
end

return settings_changed
