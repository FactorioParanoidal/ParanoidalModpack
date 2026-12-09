-- Only pre-2.1.15 plans may need a reserve. Players can deposit into the eight
-- regular slots, never into the reserve. Moving an item releases its old slot.
local Store = {}
local regular, legacy = MAGIC_NUMBERS.blueprint_limit, 12
local extra = legacy - regular

-- JSON may represent a sparse numeric table as an object with string keys.
local function slots(strings, limit)
    local result = {}
    for key, value in pairs(strings) do
        local i = type(key) == "string" and tonumber(key) or key
        assert(type(i) == "number" and i >= 1 and i <= limit and i % 1 == 0 and not result[i]
            and type(value) == "string", "Invalid factory blueprint slot")
        result[i] = value
    end
    return result
end

function Store.migrate_packed(plan)
    local main = slots(plan.blueprint_strings, legacy)
    local reserve = slots(plan.blueprint_reserve_strings or {}, extra)
    for i = regular + 1, legacy do
        if main[i] then
            local dest = main
            local j = 1
            while j <= regular and main[j] do j = j + 1 end
            if j > regular then
                dest, j = reserve, i - regular
                assert(not dest[j], "Conflicting legacy blueprint slots")
            end
            dest[j], main[i] = main[i], nil
        end
    end
    plan.blueprint_strings = main
    plan.blueprint_reserve_strings = next(reserve) and reserve or nil
end

function Store.shrink(factory)
    local inv = factory.blueprints_inventory
    if #inv == regular then return end
    assert(#inv <= legacy, "Unexpected size of legacy blueprint inventory")
    for i = regular + 1, #inv do
        local src = inv[i]
        if src.valid_for_read then
            local target, index = inv.find_empty_stack()
            if not index or index > regular then
                local reserve = factory.blueprint_reserve or game.create_inventory(extra)
                factory.blueprint_reserve = reserve
                target = reserve[i - regular]
            end
            assert(not target.valid_for_read and target.swap_stack(src) and not src.valid_for_read,
                "Could not move legacy factory blueprint")
        end
    end
    -- LuaInventory.resize deletes high slots; every one is now confirmed empty.
    inv.resize(regular)
end

function Store.drain(factory)
    local reserve = factory.blueprint_reserve
    if not reserve then return end
    for i = 1, #reserve do
        if reserve[i].valid_for_read then
            local dst = factory.blueprints_inventory.find_empty_stack()
            if not dst or not dst.swap_stack(reserve[i]) then return end
        end
    end
    if reserve.is_empty() then reserve.destroy(); factory.blueprint_reserve = nil end
end

function Store.pack(inventory)
    if not inventory then return nil end
    local strings = {}
    for i = 1, #inventory do
        local item = inventory[i]
        if item.valid_for_read then strings[i] = item.export_stack() end
    end
    return strings
end

function Store.unpack(factory, packed)
    local main = slots(packed.blueprint_strings, regular)
    local reserve = slots(packed.blueprint_reserve_strings or {}, extra)
    local function fill(inv, data)
        for i, blueprint in pairs(data) do
            -- Preserve the existing policy: -1 is an import with unavailable content, not a failed import.
            assert(inv[i].import_stack(blueprint) ~= 1 and inv[i].valid_for_read, "Failed to import a factory blueprint")
        end
    end
    factory.blueprints_inventory = game.create_inventory(regular)
    fill(factory.blueprints_inventory, main)
    if next(reserve) then
        factory.blueprint_reserve = game.create_inventory(extra)
        fill(factory.blueprint_reserve, reserve)
        Store.drain(factory)
    end
end

return Store
