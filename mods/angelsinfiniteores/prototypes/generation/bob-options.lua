if not mods.bobores then return end
local ores = bobmods.ores
local options = ores.settings
local functions = angelsmods.functions
-- A matching ID alone is not permission to change an unrelated core's
-- products or placement. The builder records the exact prototype it made.
local function registered(core, parent)
  local input = functions.store.make[core]
  return input and input.infinite and input.get == parent and not input.inactive
    and input.created_resource and input.created_resource == data.raw.resource[core]
end
local products = require("__bobores__/prototypes/ore-products")
products(true, angelsmods.ores.loweryield, registered)

local function retire(core, parent)
  if registered(core, parent) then functions.remove_resource(core) end
end
if options.GemsFromOtherOres then retire("infinite-gem-ore", ores.gems.name) end
if options.LeadGivesNickel and not ores.nickel.enabled then retire("infinite-nickel-ore", ores.nickel.name) end
if options.NickelGivesCobalt and not ores.cobalt.enabled then retire("infinite-cobalt-ore", ores.cobalt.name) end
