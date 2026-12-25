local metal = require("prototypes.recipes.metallurgy")
local function oxygen(amount) return { type = "fluid", name = "angels-gas-oxygen", amount = amount } end
metal.remelt("steel", "angels-plate-steel", 15)
-- The first steel recipe has no numeric suffix; saved machines refer to that ID.
metal.mix("steel", nil, "aa", 60, { { "iron", 240 }, oxygen(60) })
metal.mix("steel", 2, "ab", 240, { { "iron", 480 }, { "silicon", 120 }, oxygen(120) })
metal.mix("steel", 3, "ac", 240, { { "iron", 480 }, { "manganese", 120 }, oxygen(120) })
metal.mix("steel", 4, "ad", 440, {
  { "iron", 240 }, { "chrome", 120 }, oxygen(60),
  { type = "item", name = "angels-powder-tungsten", amount = 12 },
})
