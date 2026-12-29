-- Late data-stage integration of the defect system. Runs after the defect
-- qualities are registered (data-final-fixes). Returns prototypes and log lines.
local classify = require("scripts.defects.classify")
local model = require("scripts.defects.model")
local M = {}

M.mod_data_name = "ic-defects-classification"
M.crafting_machine_types = {"assembling-machine", "furnace", "rocket-silo"}

-- Paranoidal (user decision 2026-10-14): upgrade chains whose recipes take only finished products
-- never get defects; the hazmat suit (user decision 2026-10-15) neither. Absent names are skipped.
M.exempt_items = {"memory-unit", "fluid-memory-unit", "memory-unit-with-tags", "fluid-memory-unit-with-tags",
    "vehicle-fuel-cell-2-equipment", "vehicle-fuel-cell-3-equipment", "vehicle-fuel-cell-4-equipment", "hazmat-suit",
    -- Flow Control restricted pipes (user decision 2026-10-18): made 1:1 from a plain pipe, always standard.
    "pipe-straight", "pipe-elbow", "pipe-junction"}
-- Logistic memory units (deep-storage-unit 9.8.0): the same upgrade chain as the memory unit.
for _, mode in ipairs({"passive-provider", "storage", "buffer", "requester"}) do
    M.exempt_items[#M.exempt_items + 1] = "logistic-memory-unit-" .. mode
    M.exempt_items[#M.exempt_items + 1] = "logistic-memory-unit-" .. mode .. "-with-tags"
end
for _, tank in ipairs({"L", "M", "H", "SH", "F"}) do
    for _, suffix in ipairs({"", "-mk1", "-mk2"}) do
        M.exempt_items[#M.exempt_items + 1] = "Schall-tank-" .. tank .. suffix
    end
end
for tier = 1, 3 do
    M.exempt_items[#M.exempt_items + 1] = "bet-charger-" .. tier
    M.exempt_items[#M.exempt_items + 1] = "bet-charger-tertiary-" .. tier
end
-- Factorissimo factory buildings are immune to defects and quality (user decision 2026-10-15); the factory
-- recipes forbid quality themselves (allow_quality = false in Factorissimo).
for tier = 1, 3 do
    for _, prefix in ipairs({"factory-", "space-factory-"}) do
        M.exempt_items[#M.exempt_items + 1] = prefix .. tier
        M.exempt_items[#M.exempt_items + 1] = prefix .. tier .. "-instantiated"
    end
end
-- Factory building 4 is a Paranoidal addition to Factorissimo (no space variant).
M.exempt_items[#M.exempt_items + 1] = "factory-4"
M.exempt_items[#M.exempt_items + 1] = "factory-4-instantiated"

-- Groups where defects have no effect or make no sense (user decisions 2026-10-18), always standard.
-- A finished item is exempt when its place_result has one of `entity_types`, its item type is one of
-- `item_types`, it places equipment (`equipment`), or it is listed in `items`. Large storage tanks, lamps,
-- pumps, radars, boilers, generators, solar panels, burner generators and walls keep defects.
M.exempt_groups = {
    {name = "valves and small fluid tanks", entity_types = {"valve"},
        items = {"angels-valve-inspector", "bob-small-inline-storage-tank", "bob-small-storage-tank"}},
    {name = "fluid level indicators", items = {"fluid-level-indicator", "fluid-level-indicator-straight"}},
    {name = "circuit logic", entity_types = {"constant-combinator", "arithmetic-combinator", "decider-combinator",
        "selector-combinator", "power-switch", "programmable-speaker", "display-panel"}},
    {name = "rail signals, stops, supports", entity_types = {"rail-signal", "rail-chain-signal", "train-stop",
        "rail-support"}},
    {name = "heat pipes", entity_types = {"heat-pipe"}},
    {name = "beacons", entity_types = {"beacon"}},
    {name = "mines", entity_types = {"land-mine"}},
    {name = "cliff explosives, artillery remote", items = {"cliff-explosives", "artillery-targeting-remote"}},
    {name = "debug", entity_types = {"infinity-container", "infinity-pipe", "infinity-cargo-wagon", "heat-interface"},
        items = {"electric-energy-interface"}},
    {name = "modules", item_types = {"module"}},
    -- Bob module parts that are also lab-module science packs (tool): with defects they could not enter the
    -- always-standard module recipes.
    {name = "module parts", items = {"bob-speed-processor", "bob-efficiency-processor", "bob-productivity-processor",
        "bob-pollution-clean-processor", "bob-pollution-create-processor", "module-combining-case", "bob-module-case",
        "bob-module-circuit-board"}},
    {name = "equipment", equipment = true},
    -- The Helion kit now places an RSC machine, but still builds a reactor.
    {name = "reactors", entity_types = {"reactor"}, items = {"pnuc-helion"}},
    {name = "wind turbines", items = {"texugo-wind-turbine", "texugo-wind-turbine2", "texugo-wind-turbine3"}},
    {name = "vehicles", entity_types = {"car", "locomotive", "spider-vehicle"}},
    {name = "roboports", entity_types = {"roboport"}},
}

-- Build from this pass's prototypes. The first matching group owns the
-- diagnostic count, even when several selectors match the same item.
local function group_lookup(raw)
    local items, types, placed, equipment = {}, {}, {}
    for index, group in ipairs(M.exempt_groups) do
        for _, name in ipairs(group.items or {}) do items[name] = items[name] or index end
        for _, kind in ipairs(group.item_types or {}) do types[kind] = types[kind] or index end
        if group.equipment and not equipment then equipment = index end
        for _, kind in ipairs(group.entity_types or {}) do
            for name, entity in pairs(raw[kind] or {}) do
                if entity then placed[name] = placed[name] or index end
            end
        end
    end
    return function(kind, name, item)
        local index = math.min(items[name] or math.huge, types[kind] or math.huge,
            placed[item.place_result] or math.huge, item.place_as_equipment_result and equipment or math.huge)
        if index < math.huge then return index end
    end
end

-- Paranoidal (user decision 2026-10-18): the logistic science pack technology requires quality control 10,
-- so nothing that can only be made after green science gets defects (a craft from defective older
-- ingredients comes out standard). An item is "after the gate" when it has at least one recipe that is
-- unlocked only by the gate technology or its descendants and no recipe available earlier (enabled from
-- the start or unlocked by any other technology). Recycling recipes do not count; technologies that are
-- hidden or disabled unlock nothing.
M.gate_technology = "logistic-science-pack"

function M.after_gate_items(raw, gate)
    local technologies = raw.technology or {}
    local result = {}
    if not technologies[gate] then return result end
    -- Walk children from the gate. Disabled technologies still take part in
    -- prerequisite paths, but do not grant any recipes themselves.
    local children, behind = {}, {[gate] = true}
    for name, technology in pairs(technologies) do
        for _, parent in pairs(technology.prerequisites or {}) do
            local list = children[parent]
            if not list then list = {}; children[parent] = list end
            list[#list + 1] = name
        end
    end
    local pending, head = {gate}, 1
    while head <= #pending do
        for _, child in ipairs(children[pending[head]] or {}) do
            if not behind[child] then
                behind[child], pending[#pending + 1] = true, child
            end
        end
        head = head + 1
    end

    -- true = late, false = at least one early path, nil = no known source.
    local unlocks = {}
    for name, technology in pairs(technologies) do
        if technology.hidden ~= true and technology.enabled ~= false then
            for _, effect in pairs(technology.effects or {}) do
                local id = effect.type == "unlock-recipe" and effect.recipe
                if id and unlocks[id] ~= false then unlocks[id] = behind[name] == true end
            end
        end
    end
    local launches, era, queue = {}, {}, {}
    for _, kind in ipairs(classify.item_types) do
        for name, item in pairs(raw[kind] or {}) do
            if item.rocket_launch_products then launches[name] = item.rocket_launch_products end
        end
    end
    local function offer(name, late)
        if name and (era[name] == nil or (era[name] and not late)) then
            era[name] = late
            if launches[name] then queue[#queue + 1] = name end
        end
    end
    -- Hidden fixed recipes can run without appearing in a crafting menu.
    -- Hidden legacy duplicates, on the other hand, must not make a late
    -- product look like a starting item merely because enabled defaults true.
    local fixed = {}
    for _, kind in ipairs(M.crafting_machine_types) do
        for _, machine in pairs(raw[kind] or {}) do
            if machine.fixed_recipe then fixed[machine.fixed_recipe] = true end
        end
    end
    for name, recipe in pairs(raw.recipe or {}) do
        local late = unlocks[name]
        if recipe.enabled ~= false and (not recipe.hidden or fixed[name]) then late = false end
        if late ~= nil and not classify.is_recycling(recipe) then
            for _, product in pairs(recipe.results or classify.products(recipe)) do
                offer(classify.item_product(product), late)
            end
        end
    end
    -- A launch product may be launched in turn. Only a new or earlier path
    -- propagates; even cyclic payload chains enqueue each payload at most twice.
    head = 1
    while head <= #queue do
        local name = queue[head]
        for _, product in pairs(launches[name]) do offer(classify.item_product(product), era[name]) end
        head = head + 1
    end
    for name, late in pairs(era) do if late then result[name] = true end end
    return result
end

local function sorted_keys(map)
    local list = {}
    for key in pairs(map) do list[#list + 1] = key end
    table.sort(list)
    return list
end

-- Drills must not create positive-quality ores (intermediates/raw stay white).
-- Productivity, speed, efficiency and pollution modules remain allowed.
function M.without_quality(effects)
    if effects == nil then return {"speed", "productivity", "consumption", "pollution"} end
    if type(effects) == "string" then return effects == "quality" and {} or {effects} end
    local result = {}
    for _, effect in pairs(effects) do
        if effect ~= "quality" then result[#result + 1] = effect end
    end
    return result
end

-- Effect and category filters are independent. Nil categories are unrestricted;
-- nil effects mean all effects on a drill and none on a crafting machine.
local function include_quality(list)
    if type(list) == "string" then list = {list} end
    local copy = {}
    for _, value in ipairs(list) do
        if value == "quality" then return end
        copy[#copy + 1] = value
    end
    copy[#copy + 1] = "quality"
    return copy
end

function M.with_quality(machine, drill)
    if (machine.module_slots or 0) <= 0 then return false end
    local effects = machine.allowed_effects
    if not drill and effects == nil then effects = {} end
    local categories = machine.allowed_module_categories
    local new_effects = effects and include_quality(effects)
    local new_categories = categories and include_quality(categories)
    if new_effects then machine.allowed_effects = new_effects end
    if new_categories then machine.allowed_module_categories = new_categories end
    return new_effects ~= nil or new_categories ~= nil
end

-- Defect penalty: 1/m energy (and pollution) for every crafting machine.
-- Machines that previously ignored quality keep exactly 1 for all other qualities.
function M.machine_energy(raw)
    -- Share only the inputs. Each machine still owns its multiplier dictionary.
    local ordinary, defects, penalties = {}, {}, {}
    for name in pairs(raw.quality or {}) do
        if not model.is_defect(name) then ordinary[#ordinary + 1] = name end
    end
    for tier = 1, 5 do
        defects[tier] = model.quality_name(-tier)
        penalties[tier] = 1 / model.multiplier(-tier)
    end
    local changed = 0
    for _, kind in ipairs(M.crafting_machine_types) do
        for _, machine in pairs(raw[kind] or {}) do
            local original = machine.energy_usage_quality_multiplier
            if not machine.quality_affects_energy_usage or original then
                -- Never extend a shared donor dictionary in place. Unspecified
                -- qualities on an already opted-in machine retain native fallback.
                local dictionary = {}
                if machine.quality_affects_energy_usage then
                    for name, value in pairs(original) do dictionary[name] = value end
                else
                    machine.quality_affects_energy_usage = true
                    for _, name in ipairs(ordinary) do dictionary[name] = 1 end
                end
                for tier, key in ipairs(defects) do
                    -- An explicit owner factor wins, notably for Bio gardens.
                    dictionary[key] = original and original[key] or penalties[tier]
                end
                machine.energy_usage_quality_multiplier = dictionary
            end
            changed = changed + 1
        end
    end
    return changed
end

-- Uniform reduction in tiles. Quality bonuses must be >= 0 and cannot be
-- disabled per pole, so all base radii shrink by D and standard/positive
-- qualities receive +D. Poles with base < D are clamped and reported.
function M.poles(raw, supply, wire)
    local clamped = {}
    for name, pole in pairs(raw["electric-pole"] or {}) do
        local base_supply = pole.supply_area_distance or 0
        local base_wire = pole.maximum_wire_distance or 0
        if base_supply < supply or base_wire < wire then
            clamped[#clamped + 1] = name .. " (supply " .. base_supply .. ", wire " .. base_wire .. ")"
        end
        pole.supply_area_distance = math.max(0, base_supply - supply)
        pole.maximum_wire_distance = math.max(0, base_wire - wire)
    end
    for name, quality in pairs(raw.quality) do
        local tier = -model.grade_of(name)
        if tier > 0 then
            quality.electric_pole_supply_area_distance_bonus = supply * (5 - tier) / 5
            quality.electric_pole_wire_reach_bonus = wire * (5 - tier) / 5
        else
            local level = quality.level or 0
            quality.electric_pole_supply_area_distance_bonus = (quality.electric_pole_supply_area_distance_bonus or level) + supply
            quality.electric_pole_wire_reach_bonus = (quality.electric_pole_wire_reach_bonus or 2 * level) + wire
        end
    end
    table.sort(clamped)
    return clamped
end

-- Positive-quality rules shared by the game with and without defects. everywhere off: recipes of
-- intermediates, raw materials and mixed outputs get no positive quality, drills take no quality
-- modules; on: quality modules fit every crafting machine and drill with slots.
-- Returns the counts of white recipes, changed drills and opened machines.
function M.positive_quality(raw, finished, everywhere)
    local white = 0
    if not everywhere then
        for _, recipe in pairs(raw.recipe or {}) do
            -- Native recycling keeps the input quality or a better one.
            if recipe.allow_quality ~= false and not classify.is_recycling(recipe) then
                local allowed, has_item = classify.quality_allowed(recipe, finished)
                if has_item and not allowed then
                    recipe.allow_quality = false
                    white = white + 1
                end
            end
        end
    end
    local drills = 0
    for _, drill in pairs(raw["mining-drill"] or {}) do
        if everywhere then
            if M.with_quality(drill, true) then drills = drills + 1 end
        else
            drill.allowed_effects = M.without_quality(drill.allowed_effects)
            drills = drills + 1
        end
    end
    local opened = 0
    if everywhere then
        local registry = raw["mod-data"] and raw["mod-data"][require("scripts.expansion.names").quality_closed]
        local closed = registry and registry.data.machines or {}
        for _, kind in ipairs({"assembling-machine", "furnace"}) do
            for _, machine in pairs(raw[kind] or {}) do
                if not closed[machine.name] and M.with_quality(machine, false) then opened = opened + 1 end
            end
        end
    end
    return white, drills, opened
end

-- Quality without defects: only the positive-quality rules. Returns log lines.
function M.quality_rules(raw, finished, everywhere)
    local white, drills, opened = M.positive_quality(raw, finished, everywhere)
    return {"IC quality without defects: recipes forced white " .. white .. ", quality everywhere "
        .. tostring(everywhere == true) .. ", machines opened for quality " .. opened .. "; drills changed: " .. drills}
end

-- Recycling of an item that can be defective takes at least this many seconds (Paranoidal, 2026-10-19).
-- A defective input must give standard results, so the scheduler has to see every such craft while it
-- runs; an idle recycler is looked at within half of the shortest of these recipes at its actual speed
-- (scripts/defects/crafter.lua). Without the floor the 0.00625 s torch recycling would need a look on
-- every tick. Other recycling recipes (ammo, materials, exempt items) keep their time.
M.recycling_minimum = 0.0625

function M.slow_recycling(raw, finished, no_defect, minimum)
    local slowed = 0
    -- No insertion and no ordered diagnostics here: only short cycles can
    -- need work. Do not sort the whole recipe registry to change a few times.
    for _, recipe in pairs(raw.recipe or {}) do
        if (recipe.energy_required or 0.5) < minimum and classify.watched_recycling(recipe, finished, no_defect) then
            recipe.energy_required = minimum
            slowed = slowed + 1
        end
    end
    return slowed
end

function M.apply(raw, options)
    options = options or {}
    local mode = options.mode or "materials"
    local supply = options.supply_reduction or 0
    local wire = options.wire_reduction or 0
    assert(supply >= 0 and wire >= 0, "Снижение параметров столбов должно быть неотрицательным")
    for tier = 1, 5 do assert(raw.quality["ic-defect-" .. tier], "Сначала необходимо зарегистрировать качества дефектов") end

    local finished, reasons = classify.classify(raw, mode)
    local white, drills, opened = M.positive_quality(raw, finished, options.everywhere)
    local machines = M.machine_energy(raw)
    local clamped = M.poles(raw, supply, wire)

    local finished_count, excluded = 0, {}
    for _ in pairs(finished) do finished_count = finished_count + 1 end
    for _, name in ipairs(sorted_keys(reasons)) do
        local reason = reasons[name]
        if reason ~= "raw" and reason ~= "parameter" then
            excluded[reason] = excluded[reason] or {}
            table.insert(excluded[reason], name)
        end
    end
    local report = {
        "IC defects: mode " .. mode .. ", finished products with defects: " .. finished_count,
        "IC defects: recipes forced white (allow_quality=false): " .. white,
        "IC defects: quality everywhere " .. tostring(options.everywhere == true) .. ", machines opened for quality " .. opened
            .. "; drills changed: " .. drills .. "; crafting machines with defect energy: " .. machines,
        "IC defects: pole reduction supply " .. supply .. ", wire " .. wire .. "; clamped poles: "
            .. (#clamped > 0 and table.concat(clamped, ", ") or "none"),
    }
    for _, reason in ipairs(sorted_keys(excluded)) do
        report[#report + 1] = "IC defects: excluded " .. reason .. " (" .. #excluded[reason] .. "): "
            .. table.concat(excluded[reason], ", ")
    end
    -- Weapons, ammo and turrets get no defects unless the "defects for weapons" setting is on.
    local no_defect, exempt = {}, 0
    if not options.weapons then
        local turrets = {["ammo-turret"] = true, ["electric-turret"] = true, ["fluid-turret"] = true,
            ["artillery-turret"] = true, turret = true, ["artillery-wagon"] = true}
        local placed = {}
        for kind in pairs(turrets) do
            for name in pairs(raw[kind] or {}) do placed[name] = true end
        end
        for _, kind in ipairs(classify.item_types) do
            for name, item in pairs(raw[kind] or {}) do
                if finished[name] and (kind == "gun" or kind == "ammo" or placed[item.place_result or ""]) then
                    no_defect[name] = true
                    exempt = exempt + 1
                end
            end
        end
    end
    report[#report + 1] = "IC defects: weapons/ammo/turrets without defects: " .. exempt
    -- Paranoidal: belt logistics (belts, underground belts, splitters, loaders, including the
    -- zzzparanoidal loader shells) never get defects; positive quality from modules is kept.
    local belt_types = {"transport-belt", "underground-belt", "splitter", "lane-splitter", "linked-belt",
        "loader", "loader-1x1"}
    local belts = {}
    for _, kind in ipairs(belt_types) do
        for name in pairs(raw[kind] or {}) do belts[name] = true end
    end
    local belt_items = 0
    for _, kind in ipairs(classify.item_types) do
        for name, item in pairs(raw[kind] or {}) do
            local result = item.place_result or ""
            if finished[name] and not no_defect[name]
                and (belts[result] or result:find("loader%-shell", 1) ~= nil) then
                no_defect[name] = true
                belt_items = belt_items + 1
            end
        end
    end
    report[#report + 1] = "IC defects: belts/undergrounds/splitters/loaders without defects: " .. belt_items
    local chain_items = 0
    for _, name in ipairs(M.exempt_items) do
        if finished[name] and not no_defect[name] then
            no_defect[name] = true
            chain_items = chain_items + 1
        end
    end
    report[#report + 1] = "IC defects: Paranoidal upgrade chains without defects (tanks, fuel cells, chargers, memory units, hazmat suit, factory buildings, Flow Control pipes): "
        .. chain_items
    local group_counts, group_of = {}, group_lookup(raw)
    for _, kind in ipairs(classify.item_types) do
        for name, item in pairs(raw[kind] or {}) do
            if finished[name] and not no_defect[name] then
                local index = group_of(kind, name, item)
                if index then
                    no_defect[name] = true
                    group_counts[index] = (group_counts[index] or 0) + 1
                end
            end
        end
    end
    local group_total, group_parts = 0, {}
    for index, group in ipairs(M.exempt_groups) do
        group_total = group_total + (group_counts[index] or 0)
        group_parts[#group_parts + 1] = group.name .. " " .. (group_counts[index] or 0)
    end
    report[#report + 1] = "IC defects: groups without defects (" .. group_total .. "): " .. table.concat(group_parts, ", ")
    local gate_items = 0
    for name in pairs(M.after_gate_items(raw, M.gate_technology)) do
        if finished[name] and not no_defect[name] then
            no_defect[name] = true
            gate_items = gate_items + 1
        end
    end
    local defective = 0
    for name in pairs(finished) do
        if not no_defect[name] then defective = defective + 1 end
    end
    report[#report + 1] = "IC defects: made only after " .. M.gate_technology .. " without defects: " .. gate_items
        .. "; finished products that can still get defects: " .. defective
    report[#report + 1] = "IC defects: recycling of items that can be defective takes at least " .. M.recycling_minimum
        .. " s: recipes slowed " .. M.slow_recycling(raw, finished, no_defect, M.recycling_minimum)
    local prototypes = {{
        type = "mod-data",
        name = M.mod_data_name,
        data_type = "ic-more-qualities.defects",
        data = {mode = mode, finished = finished, no_defect = no_defect},
    }}
    return prototypes, report, finished, reasons, no_defect
end

return M
