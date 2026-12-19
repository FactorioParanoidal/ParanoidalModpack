local inputs = {"bob-science-pack-gold"}
for _, suffix in ipairs({"", "-blue", "-orange", "-purple", "-yellow", "-green", "-red"}) do
  if not data.raw.item["bob-alien-artifact" .. suffix] then return end
  inputs[#inputs + 1] = "bob-alien-science-pack" .. suffix
end
inputs[#inputs + 1] = "space-science-pack"

local make_lab = require("prototypes.entity.lab")
make_lab{
  name = "bob-lab-alien", sprite = "lab-alien", mining_time = 1, health = 200,
  speed = 1.5, slots = 3, inputs = inputs,
}
