local packs = require("prototypes.alien-packs")
if not packs[1] then return end

local inputs = {"bob-science-pack-gold"}
for _, pack in ipairs(packs) do inputs[#inputs + 1] = pack.name end
inputs[#inputs + 1] = "space-science-pack"

local make_lab = require("prototypes.entity.lab")
make_lab{
  name = "bob-lab-alien", sprite = "lab-alien", mining_time = 1, health = 200,
  speed = 1.5, slots = 3, inputs = inputs,
}
