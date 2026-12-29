-- Final data of the BnL start (before prototypes/wreck-standard.lua, so the invisible mining
-- targets copy the new health):
-- * every wreck of the start crash and the ship: x10 health, containers at least N slots (room
--   for the ammo that cooks off in a fire, scripts/fire.lua); the ship x1.25 (config.ship_health_multiplier);
-- * only the salvaged lab from the starliner takes the flight recorder (no other lab, also when an
--   earlier stage copied the lab inputs; after ic-more-qualities, before stack sizes and tooltips);
-- * characters can hand-craft "hand-crafting" recipes (scrap recycling; Factorio 2.1 replaced the 2.0 category
--   "recycling-or-hand-crafting" by the categories "recycling" and "hand-crafting").
local config = require("bnl-config")
local shipwreck = require("shipwreck-config")

local names = {[shipwreck.ship] = true}
for name in pairs(shipwreck.wrecks) do names[name] = true end
for _, kind in ipairs({"container", "simple-entity", "simple-entity-with-owner"}) do
    local group = data.raw[kind] or {}
    for name in pairs(names) do
        local wreck = group[name]
        if wreck then
            wreck.max_health = (wreck.max_health or 10)
                * (name == shipwreck.ship and config.ship_health_multiplier or config.wreck_health_multiplier)
            if kind == "container" and name ~= shipwreck.ship then
                wreck.inventory_size = math.max(wreck.inventory_size or 1, config.wreck_min_slots)
            end
        end
    end
end

local RECORDER, RECORDER_LAB = "bnl-flight-recorder", "salvaged-lab"
for name, lab in pairs(data.raw.lab or {}) do
    local inputs = lab.inputs or {}
    local expected = name == RECORDER_LAB and 1 or 0
    local found = 0
    for _, input in ipairs(inputs) do
        if input == RECORDER then
            found = found + 1
            if found > expected then break end
        end
    end
    if found ~= expected then
        -- A cloned lab can still share this list with its template.
        local copy = {}
        for _, input in ipairs(inputs) do
            if input ~= RECORDER then copy[#copy + 1] = input end
        end
        if expected == 1 then copy[#copy + 1] = RECORDER end
        lab.inputs = copy
    end
end

for _, character in pairs(data.raw.character or {}) do
    local categories = character.crafting_categories or {}
    local present = false
    for _, category in ipairs(categories) do
        if category == "hand-crafting" then present = true; break end
    end
    if not present then
        local copy = {table.unpack(categories)}
        copy[#copy + 1] = "hand-crafting"
        character.crafting_categories = copy
    end
end

-- The dollies of paranoidal-picker-tools (from Even Pickier Dollies) move entities of the player's force by teleport: the start wrecks, the
-- starliner, the reactor compartment (a portable atomic bomb), the safe and the other start objects
-- stay where they fell (the mod-data blacklist, still named even-pickier-dollies, read at runtime).
local dollies = data.raw["mod-data"] and data.raw["mod-data"]["even-pickier-dollies"]
if dollies and dollies.data then
    dollies.data.blacklist_names = dollies.data.blacklist_names or {}
    local list = dollies.data.blacklist_names -- a set: name -> true (scripts/dollies/tools.lua of that mod)
    local function add(name) list[name] = true end
    for name in pairs(names) do add(name) end
    for _, spec in ipairs(config.trail.compartments) do add(spec.name) end
    for _, name in ipairs({"bnl-captain-safe", "bnl-escape-pod", "bnl-old-expedition"}) do add(name) end
end
