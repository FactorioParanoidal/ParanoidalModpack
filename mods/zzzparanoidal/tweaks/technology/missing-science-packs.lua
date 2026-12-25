-- Недостающие основные пакеты: технология стоит после технологии, требующей/открывающей пакет, но сама его не требует.
-- Пакет добавляется в том же количестве, что красный (или первый пакет цены). Применяется после research-beta8.
if mods["angelsindustries"] and angelsmods.industries.tech then return end
local add = {
    logistic = {"angels-bio-desert-farming-1", "angels-bio-swamp-farming-1", "angels-bio-temperate-farming-1", "phosphorus-processing-1"},
    chemical = {"bob-pumpjacks-2", "bob-solar-panel-equipment-2", "bob-vehicle-solar-panel-equipment-2", "worker-robots-speed-1",
        "bob-pumpjacks-3", "Schall-tank-F-0", "automation-7", "automation-8", "plastic-pmma", "personal-roboport-equipment",
        "texugo-wind-turbine2", "bob-personal-roboport-modular-equipment-1", "bob-vehicle-roboport-modular-equipment-1",
        "k-angels-advanced-chemistry-5"},
    production = {"automation-4", "battery-mk3-equipment", "bob-area-drills-3", "bob-drills-4", "bob-fluid-handling-3",
        "bob-railway-3", "bob-repair-pack-4", "bob-vehicle-big-turret-equipment-2", "mixed-oxide-fuel", "bob-pumpjacks-3",
        "k-angels-advanced-chemistry-5"},
    utility = {"automation-5", "bob-area-drills-4", "bob-drills-5", "bob-fluid-handling-4", "bob-pumpjacks-4", "bob-repair-pack-5",
        "bob-solar-panel-equipment-4", "bob-vehicle-solar-panel-equipment-4", "angels-ironworks-5",
        "angels-bio-farm-advanced-upgrade-2", "follower-robot-count-4", "angels-silver-smelting-3"},
}

-- A copied technology may still use the donor's unit or ingredients. Read
-- the original price once, then detach only owners receiving a new pack.
local prices = {}
for _, pack in ipairs({"logistic", "chemical", "production", "utility"}) do
    local item = pack .. "-science-pack"
    if bobmods.lib.item.exists("item", item) then
        for _, name in ipairs(add[pack]) do
            local tech = data.raw.technology[name]
            local ingredients = tech and not tech.research_trigger and tech.unit and tech.unit.ingredients
            if ingredients and ingredients[1] then
                local price = prices[name]
                if not price then
                    price = {present = {}}
                    prices[name] = price
                    for _, row in ipairs(ingredients) do
                        local id, amount = row[1] or row.name, row[2] or row.amount
                        price.present[id] = true
                        if id == "automation-science-pack" or not price.amount then price.amount = amount end
                    end
                end
                if not price.present[item] and price.amount and price.amount > 0 then
                    if not price.private then
                        tech.unit = table.deepcopy(tech.unit)
                        price.private = tech.unit.ingredients
                    end
                    table.insert(price.private, {item, price.amount})
                    price.present[item] = true
                end
            end
        end
    end
end
