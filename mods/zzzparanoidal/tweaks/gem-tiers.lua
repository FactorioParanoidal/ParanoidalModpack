-- Fixed indices of Angels' refining-override-bobgems, not the Bob menu order.
-- Keep the seedling bill, technology and menu entry on the same stone.
local stones = {}
for i, name in ipairs({"sapphire", "topaz", "ruby", "emerald", "amethyst", "diamond"}) do
    stones[i] = {
        name = name, early = name == "sapphire" or name == "ruby",
        recipe = "angels-ore7-crystallization-" .. i,
        ore = "bob-" .. name .. "-ore",
    }
end
return stones
