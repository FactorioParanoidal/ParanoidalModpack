-- Only the common row operation. Each menu still runs at its own point in final fixes.
local M = {}

function M.set_icon(prototype, icon)
    prototype.icon = icon.icon
    prototype.icon_size = icon.icon_size
    prototype.icons = icon.icons and table.deepcopy(icon.icons) or nil
    prototype.icon_mipmaps = nil
end

function M.group_icons(groups)
    for _, entry in ipairs(groups) do
        local group = data.raw["item-group"][entry.name]
        if group then M.set_icon(group, entry.icon) end
    end
end

function M.subgroup(name, group, order)
    if not data.raw["item-subgroup"][name] then
        data:extend({{type = "item-subgroup", name = name, group = group, order = order}})
    end
end

-- A fixed tab was checked or created by its owner. Mixed menus check each row.
-- A missing artwork provider suppresses only the icon, never placement.
function M.rows(label, rows, fixed_group, icon_available)
    local moved, icons, missing = 0, 0, 0
    for _, row in ipairs(rows) do
        local group = fixed_group or row.group
        if fixed_group or data.raw["item-group"][group] then
            M.subgroup(row.subgroup, group, row.order)
            local recipes = data.raw.recipe
            for _, entry in ipairs(row.recipes) do
                local recipe = recipes[entry.name]
                if recipe then
                    recipe.subgroup = row.subgroup
                    recipe.order = entry.order
                    local icon = entry.icon
                    if icon and (not icon_available or icon_available(icon)) then
                        M.set_icon(recipe, icon)
                        icons = icons + 1
                    end
                    moved = moved + 1
                else
                    missing = missing + 1
                    log("[" .. label .. "] missing approved recipe: " .. entry.name)
                end
            end
        else
            missing = missing + #row.recipes
            log("[" .. label .. "] missing target group: " .. group)
        end
    end
    return moved, icons, missing
end

function M.approved(label, rows, fixed_group)
    local moved, icons, missing = M.rows(label, rows, fixed_group)
    log(string.format("[%s] approved=%d icons=%d missing=%d", label, moved, icons, missing))
end

function M.themed(label, layout, icon_available)
    M.group_icons(layout.groups)
    local moved, icons, missing = M.rows(label, layout.rows, nil, icon_available)
    log(string.format("[%s] moved=%d icons=%d missing=%d", label, moved, icons, missing))
end

return M
