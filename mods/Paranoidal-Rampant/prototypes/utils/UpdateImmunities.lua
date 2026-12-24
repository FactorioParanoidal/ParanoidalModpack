local factions = require("__Paranoidal-Rampant__.libs.Constants").FACTION_SET
local immunityUpdates = {}

local families = {
    {"biter", "unit"}, {"flyer", "unit"}, {"spitter", "unit"},
    {"spitter-spawner", "unit-spawner"}, {"biter-spawner", "unit-spawner"},
    {"worm", "turret"}, {"hive", "unit-spawner"}, {"super-hive", "unit-spawner"},
}

-- Keep the generator's order and its first-missing-variant boundary. Do not
-- match champions, unrelated spawners or similarly named third-party units.
local function visit(faction, firstTier, apply)
    for _, family in ipairs(families) do
        local group = data.raw[family[2]]
        local prefix = faction .. "-" .. family[1] .. "-v"
        for tier = firstTier, 10 do
            local suffix = "-t" .. tier .. "-rampant"
            for variant = 1, 20 do
                local entity = group[prefix .. variant .. suffix]
                if not entity then break end
                apply(entity, tier)
            end
        end
    end
end

local function append(entity, damage, percent)
    local rows = entity.resistances or {}
    local row = {type = damage, decrease = 0, percent = percent}
    rows[#rows + 1] = row
    entity.resistances = rows
    return row
end

-- Prototype resistances are arrays. The first matching row owns a change;
-- retain its flat decrease and any other fields unless explicitly overridden.
local function find(entity, damage)
    local rows = entity.resistances
    if rows then
        for i = 1, #rows do
            if rows[i].type == damage then return rows[i] end
        end
    end
end

local function ensure(entity, damage)
    return find(entity, damage) or append(entity, damage, 0)
end

local function raise(row, minimum)
    row.percent = math.max(row.percent or 0, minimum)
end

function immunityUpdates.setPlasmaImmunities()
    local plasma = data.raw["electric-turret"]["bob-plasma-turret-1"]
    local function apply(entity)
        local electric = find(entity, "electric")
        if plasma then
            electric = electric or append(entity, "electric", 0)
            raise(electric, 70)
        end
        append(entity, "bob-plasma", math.max(electric and electric.percent or 0, plasma and 90 or 70))
    end
    for _, name in ipairs({"laser", "electric", "troll", "suicide", "nuclear", "energy-thief"}) do
        visit(name, 1, apply)
    end
    local dummy = data.raw.radar["targetDummyPlasma-rampant"]
    if dummy then append(dummy, "bob-plasma", 100) end
end

local function applyPierce(entity)
    local row = find(entity, "physical")
    local physical = row and row.percent or 0
    if physical > 0 then
        local pierce = physical + math.max((40 - physical) / 4, 0.5)
        append(entity, "bob-pierce", math.min(pierce + 10, 100))
    end
end

function immunityUpdates.setPierceImmunities()
    for _, faction in ipairs(factions) do visit(faction.type, 1, applyPierce) end
    local dummy = data.raw.radar["targetDummyPhysical-rampant"]
    if dummy then ensure(dummy, "bob-pierce").percent = 100 end
end

function immunityUpdates.setArmorLaserElectricImmunities()
    local armor = data.raw.armor
    for _, name in ipairs({"modular-armor", "power-armor", "power-armor-mk2"}) do
        local entity = armor[name]
        if entity then
            local fire = find(entity, "fire")
            local minimum = (fire and fire.percent or 0) * 0.5
            local electric = ensure(entity, "electric")
            raise(electric, minimum)
            if name == "modular-armor" then electric.decrease = 3 end
            raise(ensure(entity, "laser"), minimum)
        end
    end
    local heavy, light = armor["heavy-armor"], armor["light-armor"]
    if heavy then
        local electric = ensure(heavy, "electric")
        electric.percent, electric.decrease = 15, 2
        ensure(heavy, "laser").percent = 10
    end
    if light then
        local electric = ensure(light, "electric")
        electric.percent, electric.decrease = 10, 1
    end
end

local known = {
    impact = true, acid = true, fire = true, poison = true, physical = true,
    laser = true, electric = true, explosion = true, healing = true,
    ["bob-plasma"] = true, ["bob-pierce"] = true,
    ["rampant-longRangeImmunity"] = true, ["rampant-overdamageProtection"] = true,
}

function immunityUpdates.setResistanceToUnknownDamageTypes()
    local extra, wanted = {}, {}
    for damage in pairs(data.raw["damage-type"]) do
        if not known[damage] then
            log("update immunities to " .. damage)
            extra[#extra + 1] = damage
            wanted[damage] = true
        end
    end
    if #extra == 0 then return end

    -- One variant lookup and one scan of existing resistances per enemy,
    -- regardless of how many extra damage types the pack adds. Append in
    -- damage prototype order; allocate an index only on an existing match.
    local function apply(entity, tier)
        local percent = math.min((tier - 1) * 10, 70)
        local rows, existing = entity.resistances, nil
        if rows then
            for i = 1, #rows do
                local row = rows[i]
                if wanted[row.type] then
                    existing = existing or {}
                    existing[row.type] = existing[row.type] or row
                end
            end
        end
        for _, damage in ipairs(extra) do
            local row = existing and existing[damage]
            if row then row.percent = percent else append(entity, damage, percent) end
        end
    end
    for _, faction in ipairs(factions) do
        if faction.type ~= "neutral" then visit(faction.type, 2, apply) end
    end
    local dummies = {"targetDummyPlasma-rampant", "targetDummyFire-rampant",
        "targetDummyPhysical-rampant", "targetDummyLaser-rampant"}
    for _, damage in ipairs(extra) do
        for _, name in ipairs(dummies) do
            local dummy = data.raw.radar[name]
            if dummy then ensure(dummy, damage).percent = 99.99 end
        end
    end
end

return immunityUpdates
