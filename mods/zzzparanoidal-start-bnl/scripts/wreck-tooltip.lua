-- Use one native tooltip field on both containers and small wrecks. The engine has no
-- uncoloured custom-status diode, so show a red dot only in the fire message.
local M = {}
local heading = "bnl.wreck-action"
local fire = "bnl.wreck-action-fire"

-- nil: refresh a selected wreck's cargo advice, leaving fire-owned text alone.
-- true/false: the fire lifecycle sets or removes its warning regardless of selection.
function M.refresh(entity, burning)
    local current
    for _, field in ipairs(entity.get_tooltip_fields()) do
        if type(field.name) == "table" and field.name[1] == heading then
            current = field
            break
        end
    end
    local previous = current and type(current.value) == "table" and current.value[1]
    if burning == nil and previous == fire then return end

    local key
    if burning then
        key = fire
    elseif entity.type == "container" then
        local inventory = entity.operable and entity.get_inventory(defines.inventory.chest)
        if inventory and inventory.is_empty() then
            key = entity.minable and "bnl.wreck-action-empty" or nil
        elseif inventory then
            key = entity.minable and "bnl.wreck-action-cargo-and-mine" or "bnl.wreck-action-cargo"
        elseif entity.minable then
            key = "bnl.wreck-action-mine"
        end
    end -- Small wrecks already explain disassembly in their description.

    if key and key ~= previous then
        entity.set_tooltip_field({id = current and current.id, name = {heading}, value = {key}, order = 1})
    elseif not key and current then
        entity.clear_tooltip_field(current.id)
    end
end

return M
