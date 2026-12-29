local viewsettings = { hide_minimap_on = {} }

------------------------------------------------------------------
                        -- Mod settings --
------------------------------------------------------------------

-- These settings determine for which entities to hide the minimap
viewsettings.hide_minimap_on["logistic-container"] = true
viewsettings.hide_minimap_on["roboport"] = true
viewsettings.hide_minimap_on["locomotive"] = true
viewsettings.hide_minimap_on["cargo-wagon"] = true
viewsettings.hide_minimap_on["fluid-wagon"] = true
viewsettings.hide_minimap_on["arithmetic-combinator"] = true
viewsettings.hide_minimap_on["constant-combinator"] = true
viewsettings.hide_minimap_on["decider-combinator"] = true
viewsettings.hide_minimap_on["furnace"] = true
viewsettings.hide_minimap_on["assembling-machine"] = true
viewsettings.hide_minimap_on["lab"] = true
viewsettings.hide_minimap_on["storage-tank"] = true
viewsettings.hide_minimap_on["pump"] = true
viewsettings.hide_minimap_on["electric-turret"] = true
viewsettings.hide_minimap_on["mining-drill"] = true

-- These settings enable/disable individual hotkeys
viewsettings.enable_minimap_hotkey = true
viewsettings.enable_research_hotkey = true
viewsettings.enable_toolbar_hotkey = true
viewsettings.enable_alerts_hotkey = true

-- Data and control must agree on enabled input IDs. The minimap has a
-- saved preference; the other inputs toggle their view setting directly.
viewsettings.hotkeys = {
	{enabled=viewsettings.enable_minimap_hotkey, name="toggle_view_map", sequence="CONTROL + M"},
	{enabled=viewsettings.enable_research_hotkey, name="toggle_view_research", sequence="CONTROL + T", field="show_research_info"},
	{enabled=viewsettings.enable_toolbar_hotkey, name="toggle_view_toolbar", sequence="CONTROL + B", field="show_controller_gui"},
	{enabled=viewsettings.enable_alerts_hotkey, name="toggle_view_alerts", sequence="CONTROL + N", field="show_alert_gui"},
}

return viewsettings