-- Curated Beta 8 interface icons, after Reskins/OV and the pack's local overrides.
-- Never create prototypes or guess renamed IDs. Gameplay stays intact; ore ground pictures follow Beta 8.
local entries = require("tweaks.custom.bobicons-beta8-data")
local chemical = require("tweaks.technology.chemical-elements-data")
local icon_available = require("tweaks.custom.pipe-graphics").icon_available
-- Эти назначения выведены из старого каталога: у C2 один поздний владелец.
-- Удаляем из самой таблицы, чтобы повторное require тоже не вернуло старые назначения.
for i = #entries, 1, -1 do
    if entries[i].type == "technology" and chemical[entries[i].name] then
        table.remove(entries, i)
    end
end

local function current_icon(prototype)
    local layers = prototype.icons
    if layers and next(layers) then
        -- Comparison is read-only. Copy the whole graph only when normalising it,
        -- so aliases within the stack survive without touching a retained icon.
        local normalized
        for i, layer in ipairs(layers) do
            if not layer.icon_size or layer.icon_mipmaps ~= nil then
                normalized = normalized or table.deepcopy(layers)
                local copy = normalized[i]
                copy.icon_size = copy.icon_size or prototype.icon_size or 64
                copy.icon_mipmaps = nil
            end
        end
        if prototype.type == "technology" and prototype.name == "bob-advanced-logistic-science-pack" then
            -- Reskins' baked mask stores the same tint as a positional RGBA array.
            normalized = normalized or table.deepcopy(layers)
            local mask = normalized[2]
            local tint = mask and mask.tint
            if tint and #tint == 4 and table_size(tint) == 4 then
                mask.tint = {r = tint[1], g = tint[2], b = tint[3], a = tint[4]}
            end
        end
        return {icons = normalized or layers}
    end
    if prototype.icon then
        return {icon = prototype.icon, icon_size = prototype.icon_size or 64}
    end
    return {}
end

local function equal(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) == "number" then return math.abs(a - b) < 1e-12 end
    if type(a) ~= "table" then return a == b end
    for key, value in pairs(a) do
        if not equal(value, b[key]) then return false end
    end
    for key in pairs(b) do
        if a[key] == nil then return false end
    end
    return true
end

local applied, missing, changed, unavailable = 0, 0, 0, 0
for _, entry in ipairs(entries) do
    local prototypes = data.raw[entry.type]
    local prototype = prototypes and prototypes[entry.name]
    if not prototype then
        missing = missing + 1 -- An optional owner is not installed; do not resurrect it.
    elseif not equal(current_icon(prototype), entry.before) then
        changed = changed + 1 -- A newer owner/override needs a new review, not a blind overwrite.
        log("[bobicons-beta8] retained changed icon: " .. entry.type .. "/" .. entry.name)
    elseif not icon_available(entry.after) then
        unavailable = unavailable + 1 -- Keep the original icon if any optional artwork owner is absent.
    else
        prototype.icon = entry.after.icon
        prototype.icon_size = entry.after.icon_size
        prototype.icons = entry.after.icons and table.deepcopy(entry.after.icons) or nil
        prototype.icon_mipmaps = nil -- 1.1 metadata; the original PNG tiles remain unchanged.
        applied = applied + 1
    end
end
log(string.format("[bobicons-beta8] applied=%d missing=%d changed=%d unavailable=%d", applied, missing, changed, unavailable))

-- Beta 8 bobicons also replaced the ground/belt pictures of ores; match them to the restored icons.
-- The data keeps the 1.1 scale (32 px per tile); 2.0 renders 64 px per tile, so double it
-- (vanilla 2.0 ores: size 64, scale 0.5), otherwise ores on the ground/belts are half-sized.
local pictures = 0
for name, list in pairs(require("tweaks.custom.bobicons-beta8-ore-pictures-data")) do
    local item = data.raw.item[name]
    if item then
        item.pictures = table.deepcopy(list)
        for _, picture in pairs(item.pictures) do
            picture.scale = (picture.scale or 1) * 2
        end
        pictures = pictures + 1
    end
end
log("[bobicons-beta8] ore pictures=" .. pictures)
