local packs = require("prototypes.alien-packs")
if not packs[1] then return end

local make = require("prototypes.item.constructors")
local items = {
  make.science_tool("bob-science-pack-gold", "__bobtech__/graphics/icons/science-pack-gold.png", "g[science-pack-5-a]"),
}
for _, pack in ipairs(packs) do
  items[#items + 1] = make.science_tool(pack.name, pack.icon, pack.order)
end
items[#items + 1] = make.lab("bob-lab-alien", "lab-alien", "z[lab]-alien")
data:extend(items)
