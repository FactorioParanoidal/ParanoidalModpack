-- Use one native tooltip field on containers and small wrecks. Fire owns
-- the warning; a selection change must not remove it.
local M = {}
local heading = "bnl.wreck-action"
local fire = "bnl.wreck-action-fire"

local function advice(entity)
    if entity.type ~= "container" then return nil end
    local inventory = entity.operable and entity.get_inventory(defines.inventory.chest)
    if inventory and not inventory.is_empty() then
        return entity.minable and "bnl.wreck-action-cargo-and-mine" or "bnl.wreck-action-cargo"
    end
    if entity.minable then return inventory and "bnl.wreck-action-empty" or "bnl.wreck-action-mine" end
end

-- The caller caches only the last advice for the current selection. Explicit
-- fire transitions and fresh selections always reconcile the native field.
function M.refresh(entity, burning, last)
    local key = burning and fire or advice(entity)
    if burning == nil and last == (key or false) then return last end
    local current
    for _, field in ipairs(entity.get_tooltip_fields()) do
        if type(field.name) == "table" and field.name[1] == heading then
            current = field
            break
        end
    end
    local previous = current and type(current.value) == "table" and current.value[1]
    if burning == nil and previous == fire then return key or false end
    if key and key ~= previous then
        entity.set_tooltip_field({id = current and current.id, name = {heading}, value = {key}, order = 1})
    elseif not key and current then
        entity.clear_tooltip_field(current.id)
    end
    return key or false
end

return M
