-- Replace the same item slot Bob used. Keep additional charges introduced
-- alongside it by other providers; never remove a same-named fluid.
local api, raw = bobmods.lib.recipe, data.raw
local function head(name, level, replaced)
    local bit = "mining-drill-bit-mk" .. level
    local recipe = raw.recipe[name]
    if not (recipe and raw.recipe[bit] and raw.item[bit]) then return end
    local changes = {{"new", {type = "item", name = bit, amount = 1}}}
    if replaced then changes[2] = {"remove", replaced, "item"} end
    local inputs = api.prepare_changes(recipe, changes)
    if inputs then recipe.ingredients = inputs end
end
local function first_gear()
    local recipe = raw.recipe["bob-mining-drill-1"]
    local gear
    for _, part in ipairs(recipe and recipe.ingredients or {}) do
        local id = part.name or part[1]
        if (part.type or "item") == "item" and (id == "iron-gear-wheel" or id == "bob-steel-gear-wheel") then
            -- Both branches use five gears. With a mixed or expanded bill
            -- their origin is ambiguous, so do not erase either charge.
            if gear or (part.amount or part[2]) ~= 5 then return end
            gear = id
        end
    end
    return gear
end
head("burner-mining-drill", 0, "iron-plate")
-- Marathon supplies the complete electric drill bill, including 100 plates.
head("electric-mining-drill", 1)
local metals = {[1] = first_gear(), [3] = "bob-titanium-plate", [4] = "tungsten-carbide"}
for level = 1, 4 do
    head("bob-mining-drill-" .. level, level + 1, metals[level])
    head("bob-area-mining-drill-" .. level, level + 1)
end
