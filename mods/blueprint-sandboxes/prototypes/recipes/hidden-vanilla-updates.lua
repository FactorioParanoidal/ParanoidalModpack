-- Hidden helpers are offered through locked, self-returning sandbox recipes.
local function unlockable(name)
    local item = data.raw.item[name]
    if not item then return end
    item.hidden = false
    data:extend{{
        type = "recipe", name = BPSB.pfx .. name,
        localised_name = {"entity-name." .. name},
        hidden_in_factoriopedia = true, hide_from_signal_gui = true,
        energy_required = 1, enabled = false,
        ingredients = {{type = "item", name = name, amount = 1}},
        results = {{type = "item", name = name, amount = 1}},
    }}
end

-- A mod can expose only some tiers. Do not steal the placement of any tier
-- that already has a visible recipe, or hide the rest because one is present.
local tiers = {"loader", "fast-loader", "express-loader", "turbo-loader"}
local hidden, remaining = {}, 0
for _, name in ipairs(tiers) do
    if data.raw.item[name] then hidden[name], remaining = true, remaining + 1 end
end
for _, recipe in pairs(data.raw.recipe) do
    if remaining == 0 then break end
    if not recipe.hidden and recipe.results then
        for _, product in pairs(recipe.results) do
            if product.type ~= "fluid" and hidden[product.name] then
                hidden[product.name], remaining = nil, remaining - 1
            end
        end
    end
end
for _, name in ipairs(tiers) do if hidden[name] then unlockable(name) end end
for _, name in ipairs({"heat-interface", "electric-energy-interface", "infinity-chest", "infinity-pipe", "infinity-cargo-wagon"}) do
    unlockable(name)
end
