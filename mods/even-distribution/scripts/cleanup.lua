-- Inventory cleanup (Shift+C). Candidate records and request/recipe metadata
-- live for one key press; quantities are read again when items actually move.
local this = {}
local util = scripts.util
local protocache = require("scripts.protocache")
local itemstate = require("scripts.itemstate")
local qualities = require("scripts.quality")
local wrap = scripts.helpers.on
local CRAFTING = {furnace=true, ["assembling-machine"]=true, ["rocket-silo"]=true}
local CHESTS = {container=true, ["logistic-container"]=true}
local TURRETS = {["ammo-turret"]=true, ["artillery-turret"]=true, ["artillery-wagon"]=true}
local VEHICLES = {car=true, ["spider-vehicle"]=true}
local labInputs = {}

local function labAccepts(proto, item)
    local set = labInputs[proto.name]
    if not set then
        set = {}
        for _, name in pairs(proto.lab_inputs or {}) do set[name] = true end
        labInputs[proto.name] = set
    end
    return set[item] == true
end

local function recipeSets(rec)
    if not rec.ingredients then
        local inputs, outputs = {}, {}
        local recipe = rec.w:recipe():toPlain()
        if recipe and recipe.valid then
            for _, ingredient in pairs(recipe.ingredients) do
                if ingredient.type == "item" and ingredient.amount > 0 then inputs[ingredient.name] = true end
            end
            for _, product in pairs(recipe.products) do
                if product.type == "item" and product.independent_probability ~= 0
                    and (product.amount or product.amount_max or product.amount_min or 1) > 0 then
                    outputs[product.name] = true
                end
            end
        end
        rec.ingredients, rec.products = inputs, outputs
    end
    return rec.ingredients, rec.products
end

local function requests(rec)
    if not rec.requests then
        local point = rec.w:requesterPoint()
        rec.requests = {}
        if point and point.valid and point.enabled then
            for _, filter in pairs(point.filters or {}) do
                if filter.name and (not filter.type or filter.type == "item") and filter.count > 0 then
                    local list = rec.requests[filter.name] or {}
                    list[#list+1], rec.requests[filter.name] = filter, list
                end
            end
        end
    end
    return rec.requests
end

local function fuelMatch(rec, prototype)
    if not prototype.fuel_categories then return false end
    if rec.burnerCats == nil then
        local burner = rec.entity.burner
        rec.burnerCats = burner and burner.fuel_categories or false
    end
    if rec.burnerCats then
        for _, category in ipairs(prototype.fuel_categories) do
            if rec.burnerCats[category] then return true end
        end
    end
    return false
end

function this.getEntities(area, player)
    local records = {}
    local ignored = storage.settings[player.index].ignoredEntities
    local remoteIgnored = storage.remoteIgnoredEntities or {}
    local candidates = player.physical_surface.find_entities_filtered{area=area, force=player.force, type=protocache.allowedEntityTypes()}
    for _, entity in pairs(candidates) do
        local name = entity.name
        if protocache.isAllowedEntity(name) and not ignored[name] and not remoteIgnored[name]
            and entity.operable and not entity.to_be_deconstructed() then
            records[#records+1] = {entity=entity, w=wrap(entity), type=entity.type, prototype=entity.prototype}
        end
    end
    return records
end

local function can_insert(rec, role, id)
    local inv = rec.w:inventory(role)
    return inv and inv.valid and inv.can_insert(id) or false
end

-- Use one policy for admission, collection and insertion. In particular a
-- vehicle accepting ammunition is not permission to empty its trunk.
local function policy(rec, item, quality, prototype, options)
    local entity, kind = rec.entity, rec.type
    if not entity.valid then return end
    local id = {name=item, quality=quality}
    local fuel = fuelMatch(rec, prototype) and can_insert(rec, "fuel", id)
    local ammo, input, output, main, roboport, limit = false, false, false, false, false, false
    if CRAFTING[kind] then
        local ingredients, products = recipeSets(rec)
        input = ingredients[item] == true and can_insert(rec, "input", id)
        output = options.dropToOutput and kind ~= "rocket-silo" and products[item] == true
            and can_insert(rec, "output", id)
    elseif kind == "lab" then
        input = labAccepts(rec.prototype, item) and can_insert(rec, "input", id)
    elseif kind == "roboport" then
        if prototype.type == "repair-tool" then roboport = can_insert(rec, "roboport_material", id)
        elseif prototype.place_result and prototype.place_result.max_payload_size ~= nil then
            roboport = can_insert(rec, "roboport_robot", id)
        end
    elseif TURRETS[kind] then
        ammo = prototype.type == "ammo" and protocache.supportsAmmo(rec.prototype, prototype) and can_insert(rec, "ammo", id)
    elseif VEHICLES[kind] then
        ammo = prototype.type == "ammo" and can_insert(rec, "ammo", id)
    end
    if VEHICLES[kind] or rec.prototype.logistic_mode == "requester" then
        local filters = requests(rec)[item]
        if filters then
            local inv = rec.w:inventory("main")
            main = qualities.remaining(filters, inv, item, quality) > 0 and inv.can_insert(id)
            limit = main
        end
    elseif options.dropToChests and CHESTS[kind] then
        rec.contents = rec.contents or rec.w:qualityContents("main")
        main = rec.contents[qualities.key(item, quality)] ~= nil and can_insert(rec, "main", id)
    end
    if not (fuel or ammo or input or output or main or roboport) then return end
    return {fuel=fuel, ammo=ammo, input=input, output=output, modules=false, roboport=roboport, main=main}, limit
end

local function markOnce(player, rec, marked)
    local key = rec.entity.unit_number or rec
    if not marked[key] then rec.w:mark(player); marked[key] = true end
end

function this.processItem(player, records, item, amount, options, offY, marked, quality)
    quality = quality or "normal"
    if amount <= 0 or not itemstate.canRedistribute(item, quality) then return false end
    local targets, controls = {}, {player}
    local prototype = prototypes.item[item]
    for _, rec in ipairs(records) do
        local allowed, limit = policy(rec, item, quality, prototype, options)
        if allowed then
            targets[#targets+1] = {rec=rec, allowed=allowed, limit=limit}
            controls[#controls+1] = rec.entity
        end
    end
    if #targets == 0 or not itemstate.canPool(item, quality, controls) then return false end
    local transfer = itemstate.begin(item, quality, controls)
    local pool, cursorDebit = player:removeItems(item, amount, true, false, true, quality)
    if pool <= 0 then return false end
    local drainOrder = {}
    for _, row in ipairs(targets) do
        local count, removed, inventories = row.rec.w:distributionStock(item, quality, row.allowed, options.balance)
        pool = pool + removed
        drainOrder[#drainOrder+1] = {inventories=inventories}
        row.original, row.current = count, count-removed
        row.assigned = options.balance and row.current or 0
    end
    pool = util.allocate(targets, pool, function(row, wanted)
        local entity = row.rec.entity
        if not (entity.valid and entity.force == player.force and entity.surface == player.physical_surface
            and entity.operable and not entity.to_be_deconstructed()) then return 0 end
        return row.rec.w:customInsert(player, item, wanted, false, true, false, options.useFuelLimit,
            options.useAmmoLimit, row.limit, row.allowed, quality)
    end)
    local spills
    if pool > 0 then spills = player:returnItems(item, pool, false, true, quality, cursorDebit) end
    drainOrder[#drainOrder+1] = player
    itemstate.finish(transfer, drainOrder, spills)
    for _, row in ipairs(targets) do
        local delta = row.current - row.original
        if delta ~= 0 and row.rec.entity.valid then
            row.rec.w:spawnDistributionText(player, item, delta, offY, nil, quality)
            markOnce(player, row.rec, marked)
        end
    end
    return true
end

function this.on_inventory_cleanup(event)
    local player = wrap(game.get_player(event.player_index))
    if player:isnot("valid player") or not player:setting("enableInventoryCleanupHotkey") then return end
    local items = player:trashItems()
    if #items == 0 then return end
    local records = this.getEntities(wrap(player.physical_position):perimeter(player:droprange()), player)
    if #records == 0 then return end
    local options = {dropToChests=player:setting("dropTrashToChests"), dropToOutput=player:setting("dropTrashToOutput"),
        useFuelLimit=player:setting("cleanupUseFuelLimit"), useAmmoLimit=player:setting("cleanupUseAmmoLimit"),
        balance=player:setting("distributionMode") ~= "distribute"}
    local offY, marked = 0, {}
    for _, entry in ipairs(items) do
        if this.processItem(player, records, entry.name, entry.count, options, offY, marked, entry.quality) then offY = offY - 0.5 end
    end
end

return this
