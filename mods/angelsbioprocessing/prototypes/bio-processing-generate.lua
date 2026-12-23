local make = angelsmods.functions.make_void_batch
local crops = {
  "wood", {"angels-cellulose-fiber", 2}, {"angels-algae-green", 4}, {"angels-algae-brown", 3},
  {"angels-algae-red", 2}, "angels-algae-blue",
}
local regions = {"angels-temperate-", "angels-desert-", "angels-swamp-"}
for _, prefix in ipairs(regions) do crops[#crops + 1] = {prefix .. "garden", 2} end
for _, prefix in ipairs(regions) do
  for tier = 1, 5 do
    local plant = prefix .. tier
    crops[#crops + 1] = {plant, 2}
    crops[#crops + 1] = {plant .. "-seed", 20}
    if tier >= 3 then crops[#crops + 1] = {plant .. "-seed-dormant", 20} end
  end
end
make("bio", crops)
make("chemical", {"angels-gas-ethanol", "angels-alien-spores"})
make("bio", {"angels-alien-bacteria", {"angels-bio-puffer-egg-shell", 10}})
