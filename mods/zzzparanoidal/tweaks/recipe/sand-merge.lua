-- The AAI recipe is retired, but Bob's glass and research triggers can still
-- refer to its item. Do this before the final Recycler candidate index.
local raw = data.raw
local OLD, NEW = "sand", "angels-solid-sand"
if not (raw.item[OLD] and raw.item[NEW]) then return end
local pure = require("tweaks.recipe.recycling-categories").pure
local aliases = require("tweaks.recipe.item-aliases")
local targets = {[OLD] = NEW}
local ok, conflict = aliases.recipes(raw.recipe, targets, function(name, recipe)
    return name == OLD or (mods.recycler and pure(recipe))
end)
if not ok then
    log("zzzparanoidal: retaining distinct sand ingredients for " .. conflict)
    return
end
aliases.triggers(raw.technology, targets)
aliases.other_products(raw, targets)
require("tweaks.technology.unlock-batch").remove_where(function(name) return name == OLD end)
raw.recipe[OLD], raw.item[OLD] = nil, nil
