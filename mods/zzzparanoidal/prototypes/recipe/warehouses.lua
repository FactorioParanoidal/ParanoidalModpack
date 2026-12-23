-- Warehousing is a required dependency. Patch its recipes in place; replacing whole
-- prototypes used to discard category, icon and recycling metadata from earlier owners.
-- The early storehouse upgrades deliberately contain no retired Angels chests. The
-- selected Beta 8 chest costs are applied later by batch01/02 before recycling refresh.
local function item(name, amount) return {type = 'item', name = name, amount = amount} end
local function ingredients(name, items)
    local recipe = data.raw.recipe[name]
    if recipe then recipe.ingredients = items end
end

ingredients('warehouse-basic', {
    item('storehouse-basic', 2), item('steel-plate', 200), item('stone-brick', 40), item('iron-stick', 85)
})
ingredients('storehouse-basic', {
    item('steel-chest', 10), item('steel-plate', 50), item('stone-brick', 10), item('iron-stick', 16)
})
for _, mode in ipairs({'passive-provider', 'storage', 'active-provider', 'requester', 'buffer'}) do
    ingredients('storehouse-' .. mode, {item('storehouse-basic', 1), item('iron-stick', 16)})
end
