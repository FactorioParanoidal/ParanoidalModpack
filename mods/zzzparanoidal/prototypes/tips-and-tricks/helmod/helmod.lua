-- The lessons use the pack's current recipes. This category is a reference, not a series of unlocks.
if not mods["helmod"] then return end

local simulations = require("__zzzparanoidal__/prototypes/tips-and-tricks/helmod/simulations")
local category = "zzz-helmod"
local entries = {
    {"first", "[img=helmod-group]"},
    {"chain", "[item=iron-gear-wheel]"},
    {"belts", "[item=transport-belt]"},
    {"limits", "[item=assembling-machine-1]"},
    {"search", "[img=helmod-search_white]"},
    {"machines", "[item=speed-module]"},
    {"blocks", "[img=helmod-plugged_white]"},
    {"fluids", "[fluid=water]"},
    {"solver", "[img=helmod-parameter_white]"},
    {"plans", "[img=helmod-list_view_white]"},
    {"checks", "[img=helmod-status_help_white]"},
    {"tools", "[img=helmod-settings_white]"},
}
local tips = {{type = "tips-and-tricks-item-category", name = category, order = "b-e"}}
for index, entry in ipairs(entries) do
    tips[#tips + 1] = {
        type = "tips-and-tricks-item",
        name = index == 1 and category or category .. "-" .. entry[1],
        category = category,
        order = string.format("%02d", index),
        indent = index == 1 and 0 or 1,
        is_title = index == 1,
        tag = entry[2],
        starting_status = "unlocked",
        simulation = assert(simulations[entry[1]], entry[1]),
    }
end

data:extend(tips)
