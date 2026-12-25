require("prototypes.smelting-override-global")

-- EXECUTE OVERRIDES
angelsmods.functions.OV.execute()

-- Keep the original descriptors for the pack's post-IC conversion when present.
if not mods["zzzparanoidal"] then
  require("prototypes.split-smelting-sheets")
end
