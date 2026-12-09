---@diagnostic disable

local blueprint_store = require("backend.blueprint_store")
local migration = {}

local function migrate_beacon(line)
    local beacon = line.beacon
    if not beacon or beacon.total_amount == nil then return end

    local machine_amount = line.machine and line.machine.amount
    if beacon.amount_per_machine == nil then
        if line.active ~= false and line.valid ~= false and type(machine_amount) == "number"
                and machine_amount > 0 and machine_amount < math.huge then
            beacon.amount_per_machine = beacon.total_amount / machine_amount
        else
            -- Normal exports did not include machine.amount. Keep the actual total
            -- until the player supplies a build ratio; don't guess a solver input.
            beacon.legacy_total_amount = beacon.total_amount
        end
    end
    beacon.total_amount = nil
end

function migration.player_table(player_table)
    local preferences = player_table.preferences.item_views
    if preferences and not preferences.selected then
        local selected = preferences.views[preferences.selected_index]
        preferences.selected = {primary=selected.name}
        preferences.selected_index = nil
    end

    local function migrate_floor(floor)
        for line in floor:iterator() do
            if line.class == "Floor" then
                migrate_floor(line)
            else
                if line.percentage == 0 then line.active = false end
                line.percentage = nil
                migrate_beacon(line)
            end
        end
    end

    for district in player_table.realm:iterator() do
        for factory in district:iterator() do
            migrate_floor(factory.top_floor)
            blueprint_store.shrink(factory)
        end
    end
end

function migration.packed_factory(packed_factory)
    local function migrate_floor(floor)
        for _, line in pairs(floor.lines) do
            if line.class == "Floor" then
                migrate_floor(line)
            else
                if line.percentage == 0 then line.active = false end
                line.percentage = nil
                migrate_beacon(line)
            end
        end
    end
    migrate_floor(packed_factory.top_floor)

    blueprint_store.migrate_packed(packed_factory)
end

return migration
