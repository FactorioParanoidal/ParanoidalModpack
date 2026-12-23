-- In 2.1 the first recipe category is not the whole machine list. A mixed
-- route (notably BnL scrap) is a reverse process but is not ours to rebuild.
local M = {}
function M.any(recipe)
    for _, name in ipairs(recipe.categories or {}) do
        if name == "recycling" or name == "recycling-or-hand-crafting" then return true end
    end
    return false
end
function M.pure(recipe)
    local categories = recipe.categories
    if not categories or categories[1] ~= "recycling" then return false end
    for i = 2, #categories do if categories[i] ~= "recycling" then return false end end
    return true
end
return M
