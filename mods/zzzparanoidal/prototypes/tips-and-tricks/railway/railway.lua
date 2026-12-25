-- «Советы и подсказки»: железная дорога сборки (деревянные рельсы, светофоры, станции, подвижной состав,
-- топливо, перегруз, спарка, электровозы, надземные рельсы). Тексты: locale/{en,ru}/tips-railway.cfg;
-- Поезда на рельсах: simulations.lua. Анимированные схемы: diagrams.lua.
-- Все пункты видны сразу (справочник); триггер исследования показывает уведомление, когда механика появляется.
local simulations = require("__zzzparanoidal__/prototypes/tips-and-tricks/railway/simulations")

local CATEGORY = "zzz-railway"
local diagrams = require("prototypes.tips-and-tricks.railway.diagrams")

local function research(technology)
    if data.raw.technology[technology] then return {type = "research", technology = technology} end
end

-- name, order, tag, simulation, trigger technology
local items = {
    {"zzz-railway", "a", "[item=rail]", diagrams.path, "JunkTrain_tech"},
    {"zzz-railway-wood", "b", "[item=scrap-rail]", simulations.wood, "JunkTrain_tech"},
    {"zzz-railway-signals", "c", "[entity=rail-signal]", simulations.signals, "automated-scrap-rail-transportation"},
    {"zzz-railway-chain", "d", "[entity=rail-chain-signal]", simulations.crossing, "automated-scrap-rail-transportation"},
    {"zzz-railway-stations", "e", "[entity=train-stop]", simulations.stations, "automated-scrap-rail-transportation"},
    {"zzz-railway-rolling-stock", "f", "[entity=locomotive]", diagrams.stock, "railway"},
    {"zzz-railway-fuel", "g", "[item=rocket-fuel]", diagrams.fuel, "railway"},
    {"zzz-railway-overload", "h", "[entity=cargo-wagon]", diagrams.overload, "railway"},
    {"zzz-railway-mu", "i", "[technology=multiple-unit-train-control]", diagrams.mu, "multiple-unit-train-control"},
    {"zzz-railway-electric", "j", "[entity=bet-locomotive]", diagrams.electric, "bet-tech"},
    {"zzz-railway-elevated", "k", "[entity=rail-ramp]", diagrams.elevated, "elevated-rail"},
    {"zzz-railway-control", "l", "[img=utility/train_stop_placement_indicator]", nil, "automated-rail-transportation"},
}

local list = {{type = "tips-and-tricks-item-category", name = CATEGORY, order = "b-c"}}
for _, entry in ipairs(items) do
    local title = entry[1] == CATEGORY
    list[#list + 1] = {
        type = "tips-and-tricks-item",
        name = entry[1],
        category = CATEGORY,
        order = entry[2],
        indent = title and 0 or 1,
        is_title = title or nil,
        tag = entry[3],
        starting_status = "unlocked",
        trigger = research(entry[5]),
        simulation = entry[4],
    }
end

data:extend(list)
