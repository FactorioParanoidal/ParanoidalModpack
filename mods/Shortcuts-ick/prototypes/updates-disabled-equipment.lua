--[[ Copyright (c) 2022 npc_strider, ickputzdirwech
    * Original mod by npc_strider. See LICENSE.txt for more information.
    * This mod may contain modified code sourced from base/core Factorio.
    * This mod has been modified by ickputzdirwech.
]]

local generated = {}
local function dim(sprite)
    if sprite.layers then
        for _, layer in ipairs(sprite.layers) do dim(layer) end
    else
        sprite.tint = {0.5, 0.5, 0.5}
    end
end

local function add_disabled(kind, original, prototypes)
    local name = original.name
    -- Preserve the GunEquipment and Nullius exclusions, including old inactive variants.
    if name:sub(1, 8) == "disabled" or name:sub(1, 16) == "personal-turret-" or name:sub(1, 8) == "nullius-" then return end
    local manual = kind == "active-defense-equipment" and not original.automatic
    local variant = (manual and "disabledinactive-" or "disabled-") .. name
    if prototypes[variant] then return end
    local disabled = util.table.deepcopy(original)
    disabled.name = variant
    local title = original.localised_name or {"?", {"equipment-name." .. name}, {"item-name." .. (original.take_result or name)}}
    disabled.localised_name = manual and title or {"", title, " (", {"gui-constant.off"}, ")"}
    -- An equipment prototype may be placed by a differently named item.
    disabled.take_result = original.take_result or name
    dim(disabled.sprite)
    if kind == "night-vision-equipment" then
        disabled.energy_input = "0kW"
        -- The switch parks the original charge separately. Disabling only the
        -- consumer leaves the native buffer charging; the sum may then no
        -- longer fit when the player tries to re-enable this same piece.
        -- Keep the capacity for previously installed equipment.
        disabled.energy_source.input_flow_limit = "0W"
    elseif not manual then
        disabled.energy_source.input_flow_limit = "0W"
        disabled.energy_source.buffer_capacity = "0J"
        disabled.energy_source.drain = "0W"
    end
    generated[#generated+1] = disabled
end

-- data:extend mutates data.raw: never insert into the table being traversed.
for _, kind in ipairs({"night-vision-equipment", "belt-immunity-equipment", "active-defense-equipment"}) do
    if settings.startup[kind].value then
        local prototypes = data.raw[kind] or {}
        for _, original in pairs(prototypes) do add_disabled(kind, original, prototypes) end
    end
end
if #generated > 0 then data:extend(generated) end
