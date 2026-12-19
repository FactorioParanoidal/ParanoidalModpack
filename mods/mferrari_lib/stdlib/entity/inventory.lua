require '__mferrari_lib__/stdlib/core'
require '__mferrari_lib__/stdlib/entity/entity'
Inventory = {}
local Inventory = Inventory

local readable = {__index = {valid = true, valid_for_read = true}}
local function remainder(stack, count)
    local item = {name = stack.name, quality = stack.quality.name, count = count, health = stack.health}
    if stack.is_tool then item.durability = stack.durability end
    if stack.is_ammo then item.ammo = stack.ammo end
    if stack.is_item_with_tags then
        item.tags, item.custom_description = stack.tags, stack.custom_description
    end
    if stack.spoil_tick ~= 0 then item.spoil_percent = stack.spoil_percent end
    return setmetatable(item, readable)
end

--- Copies full native stacks, including equipment and metadata. The return
-- type remains an array of simple stack descriptions; the original inventory
-- retains the authoritative items, including any contents not representable
-- in an ItemStackDefinition.
function Inventory.copy_inventory(src, dest)
    fail_if_missing(src, 'missing source inventory')
    fail_if_missing(dest, 'missing destination inventory')
    local leftovers = {}
    if src == dest then return leftovers end
    for i = 1, #src do
        local stack = src[i]
        if stack.valid_for_read then
            local missing = stack.count - dest.insert(stack)
            if missing > 0 then leftovers[#leftovers + 1] = remainder(stack, missing) end
        end
    end
    return leftovers
end

return Inventory
