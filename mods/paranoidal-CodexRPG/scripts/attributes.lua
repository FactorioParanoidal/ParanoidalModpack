-- The order of the first twelve fields is the historical RPG.CopyPlayerStats format.
-- Keep a single mapping for respawn, gifts, purchases and the compatibility hook.
local A = {}
local fields = {
    {"character_crafting_speed_modifier", "LV_Craft_Speed", 100},
    {"character_mining_speed_modifier", "LV_Mining_Speed", 100},
    {"character_running_speed_modifier", "LV_Run_Speed", 100},
    {"character_build_distance_bonus", "LV_Reach_Dist"},
    {"character_reach_distance_bonus", "LV_Reach_Dist"},
    {"character_item_drop_distance_bonus", "LV_Reach_Dist"},
    {"character_resource_reach_distance_bonus", "LV_Reach_Dist"},
    {"character_inventory_slots_bonus", "LV_Inv_Bonus"},
    {"character_trash_slot_count_bonus", "LV_InvTrash_Bonus"},
    {"character_maximum_following_robot_count_bonus", "LV_Robot_Bonus"},
    {"character_health_bonus", "LV_Health_Bonus"},
    {"character_item_pickup_distance_bonus"},
    {"character_loot_pickup_distance_bonus"},
}
local by_skill, by_field = {}, {}
for i, row in ipairs(fields) do
    local field, skill = row[1], row[2]
    by_field[field] = row
    if skill then
        local list = by_skill[skill] or {}
        list[#list + 1] = row
        by_skill[skill] = list
    end
end

local function add(body, row, levels)
    if levels == 0 then return end
    local field = row[1]
    local value = body[field] + levels * storage.RPG_Bonus[row[2]] / (row[3] or 1)
    -- Distance and slot bonuses are unsigned. Another character mod may have
    -- already removed some of the bonus before an administrator reset points.
    if not row[3] and field ~= "character_health_bonus" then value = math.max(0, value) end
    body[field] = value
end

function A.change(body, skill, levels)
    local rows = by_skill[skill]
    if body and body.valid and rows then
        for _, row in ipairs(rows) do add(body, row, levels) end
    end
end

function A.pickup(body, enabled)
    if not (body and body.valid) then return end
    local delta = enabled and 20 or -20
    body.character_item_pickup_distance_bonus = math.max(0, body.character_item_pickup_distance_bonus + delta)
    body.character_loot_pickup_distance_bonus = math.max(0, body.character_loot_pickup_distance_bonus + delta)
end

function A.adjust(player, field)
    local body, row = player.character, by_field[field]
    if not (body and row) then return end
    if row[2] then
        add(body, row, storage.personalxp[row[2]][player.name] or 0)
    elseif storage.personalxp.opt_Pick_Extender[player.name] then
        body[field] = body[field] + 20
    end
end

function A.restore(player, skip_inventory)
    local body, name = player.character, player.name
    if not body then return end
    storage.rpg_restored = storage.rpg_restored or {}
    if storage.rpg_restored[player.index] == body then return end
    storage.rpg_restored[player.index] = body
    for _, row in ipairs(fields) do
        local skill = row[2]
        if skill and not (skip_inventory and skill == "LV_Inv_Bonus") then
            add(body, row, storage.personalxp[skill][name] or 0)
        end
    end
    if storage.personalxp.opt_Pick_Extender[name] then A.pickup(body, true) end
end

function A.reset(player, full, fresh, gifted)
    local name, px = player.name, storage.personalxp
    local body = player.character or player.cutscene_character
    -- Preserve the explicit administrator full reset. A normal point refund
    -- only removes paid levels, never the player's gifts or unrelated bonuses.
    if body and full and not fresh then
        for _, row in ipairs(fields) do body[row[1]] = 0 end
    end
    for _, skill in ipairs(storage.Player_Attributes) do
        local given = gifted(skill, name)
        local previous = px[skill][name] or 0
        px[skill][name] = given
        A.change(body, skill, full and not fresh and given or (given - previous))
    end
    if not full and px.opt_Pick_Extender[name] then A.pickup(body, false) end
    px.opt_Pick_Extender[name] = false
    if body then
        storage.rpg_restored = storage.rpg_restored or {}
        storage.rpg_restored[player.index] = body
    end
end

function A.copy(body)
    local out = {}
    if body then
        for i, row in ipairs(fields) do out[i] = body[row[1]] end
    end
    return out
end

function A.paste(player, values)
    local body = player.character or player.cutscene_character
    if not (body and values and values[1] ~= nil) then return end
    -- Snapshots taken without a character contain an empty array. Older
    -- snapshots lack the last field: keep that bonus instead of writing nil.
    for i, row in ipairs(fields) do
        if type(values[i]) == "number" then body[row[1]] = values[i] end
    end
    storage.rpg_restored = storage.rpg_restored or {}
    storage.rpg_restored[player.index] = body
end

function A.spend(player, button, spent)
    local skill = button:match("^btLVU_global%.personalxp%.(.+)$")
    local name, px = player.name, storage.personalxp
    if not (player.character and by_skill[skill] and storage.RPG_Bonus[skill] ~= 0) then return end
    local level = px[skill][name] or 0
    if level >= storage.setting_max_level_ability or spent(name) >= (px.Level[name] or 1) - 1 then return end
    px[skill][name] = level + 1
    A.change(player.character, skill, 1)
    return skill
end

return A
