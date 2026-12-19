-- Modern Angel's ingots bypass atlas downscaling. Only the artwork map is pack-specific.
if mods["angelssmelting"] and reskins and reskins.angels
    and reskins.angels.triggers.smelting.items
    and reskins.lib.settings.get_value("reskins-angels-use-item-variations") then
    local metals = require("__reskins-library__.internal.metal-pictures")
    metals.angels_ingots("angels-ingot-", require("tweaks.custom.reskins-overrides-data"))
end
