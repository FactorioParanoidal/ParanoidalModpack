-- Reskins Bob 1.1: purple fourth tier and green fifth tier, on current 2.0 assets.
-- Run after the recipe/item menu icons settle, before technology icon markers.
local triggers = reskins and reskins.bobs and reskins.bobs.triggers
if not (triggers and triggers.mining and triggers.mining.entities) then return end
local drills = data.raw["mining-drill"]

local function recolor(value, tint, animation_speed)
    if type(value) ~= "table" then return end
    if value.filename and value.filename:find("pumpjack", 1, true) then
        if value.filename:find("mask", 1, true) then value.tint = table.deepcopy(tint) end
        if animation_speed and value.frame_count then value.animation_speed = animation_speed end
    end
    for _, child in pairs(value) do
        if type(child) == "table" then recolor(child, tint, animation_speed) end
    end
end

-- Technology baking uses both tuple and named tints. Preserve the mask's own
-- opacity (zero for a baked mask), even when the new RGB uses a different range.
local function range(color)
    return math.max(color.r or color[1] or 0, color.g or color[2] or 0,
        color.b or color[3] or 0, color.a or color[4] or 0) > 1 and 255 or 1
end

local function technology_mask(tint, old)
    local alpha = old and (old.a or old[4])
    if alpha == nil then return table.deepcopy(tint) end
    local scale = range(tint)
    return {r = (tint.r or tint[1] or 0) / scale, g = (tint.g or tint[2] or 0) / scale,
        b = (tint.b or tint[3] or 0) / scale, a = alpha / range(old)}
end

for _, entry in ipairs({
    {"paranoidal-pumpjack-4", 4, 1.625, "paranoidal-pumpjacks-4"},
    {"bob-pumpjack-3", 5, 2, "bob-pumpjacks-4"},
}) do
    local name, tier, animation_speed = entry[1], entry[2], entry[3]
    local entity = drills[name]
    if entity then
        local tint = reskins.lib.tiers.get_tint(tier)
        reskins.lib.setup_standard_entity(name, tier, {
            type = "mining-drill", icon_name = "pumpjack", icon_base = "pumpjack",
            base_entity_name = "pumpjack", mod = "bobs", group = "mining",
            tint = tint, particles = {small = 3}, make_remnants = false,
        })
        recolor(entity.graphics_set, tint, animation_speed)
        recolor(entity.graphics_set_flipped, tint, animation_speed)
        local corpse = data.raw.corpse[entity.corpse]
        if corpse then recolor(corpse.animation, tint) end
        local recipe = data.raw.recipe[name]
        if recipe then
            recipe.icon = nil
            recipe.icons = table.deepcopy(entity.icons)
        end
        local technology = data.raw.technology[entry[4]]
        if technology then
            for _, icon in pairs(technology.icons or {}) do
                if icon.icon:find("pumpjack%-technology%-mask") then
                    icon.tint = technology_mask(tint, icon.tint)
                elseif icon.icon:find("/graphics/icons/tiers/", 1, true) then
                    icon.icon = icon.icon:gsub("/%d+%.png$", "/" .. tier .. ".png")
                    if icon.tint then
                        icon.tint = table.deepcopy(tint)
                        icon.tint.a = 0.75
                    end
                end
            end
        end
    end
end
