-- Each ore is an independent roll. The recipe and resource historically use
-- different output orders; the latter also determines the order of bonus rolls.
local M = {}
M.sorting = {"ruby", "sapphire", "emerald", "amethyst", "topaz", "diamond"}
M.mining = {"diamond", "emerald", "amethyst", "ruby", "sapphire", "topaz"}
M.byproducts = {
  {source = "coal", core = "infinite-coal", gems = {"diamond"}},
  {source = "bob-quartz", core = "infinite-quartz", gems = {"emerald", "amethyst"}},
  {source = "bob-bauxite-ore", core = "infinite-bauxite-ore", gems = {"ruby", "sapphire", "topaz"}},
}
function M.key(gem) return gem:sub(1, 1):upper() .. gem:sub(2) .. "Ratio" end
function M.id(gem) return "bob-" .. gem .. "-ore" end
function M.products(order, multiplier)
  local rows = {}
  for i, gem in ipairs(order) do
    rows[i] = {type = "item", name = M.id(gem), amount = 1,
      independent_probability = (multiplier or 1) * bobmods.gems[M.key(gem)]}
  end
  return rows
end
return M
