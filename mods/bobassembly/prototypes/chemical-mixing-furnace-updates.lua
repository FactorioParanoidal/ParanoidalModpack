local K = require("prototypes.upgrade-kit")
local first = "bob-electric-chemical-mixing-furnace"
local second = first .. "-2"
-- The producer has several optional Plates gates. A matching technology alone
-- does not guarantee that the corresponding mixing machine exists.
if not (K.option("multipurposefurnaces") and K.machines[first] and data.raw.recipe[first]) then return end
K.link("assembling-machine", "bob-electric-chemical-furnace", first)
K.link("assembling-machine", "bob-electric-mixing-furnace", first)
K.furnace(first, second, "bob-multi-purpose-furnace-1", "bob-multi-purpose-furnace-2")
K.apply(first, "bob-multi-purpose-furnace-1", {{"pipe", "bob-titanium-pipe"}})
K.apply(second, "bob-multi-purpose-furnace-2", {{"pipe", "bob-tungsten-pipe"}})
K.limit(first, 6)
K.limit(second, 8)
for _, tier in ipairs({"stone", "steel", "electric"}) do
  K.limit("bob-" .. tier .. "-chemical-furnace", tier == "stone" and 2 or 4)
  K.limit("bob-" .. tier .. "-mixing-furnace", tier == "electric" and 4 or 2)
end
