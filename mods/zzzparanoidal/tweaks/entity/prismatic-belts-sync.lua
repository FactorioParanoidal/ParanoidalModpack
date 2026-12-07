-- Prismatic Belts: one belt sheet set per tier across all belt-connectable prototypes.
-- Details and acceptance notes: zzzparanoidal/README.md, section "Prismatic Belts".
-- 1. Copies made before Prismatic (Subterranean, hidden lane-splitter/loader-1x1) still point
--    at vanilla sheets: they get the final set of the matching vanilla belt.
-- 2. Factorissimo factory-linked-* copies (data-updates, before final belt speeds and before
--    Prismatic) get the final speed and belt graphics of their source prototype.
-- 3. Audit: logs any remaining reference to superseded belt sheets.
if not mods["prismatic-belts"] then return end

local CONNECTABLE = { "transport-belt", "underground-belt", "splitter", "lane-splitter", "loader-1x1", "loader", "linked-belt" }
-- Same order as Factorissimo's data-updates loop: with duplicate names the last type wins there.
local FACTORISSIMO_SOURCES = { "linked-belt", "transport-belt", "underground-belt", "loader-1x1", "loader", "splitter", "lane-splitter" }
local VANILLA_SHEETS = {
    ["__base__/graphics/entity/transport-belt/transport-belt.png"] = "transport-belt",
    ["__base__/graphics/entity/fast-transport-belt/fast-transport-belt.png"] = "fast-transport-belt",
    ["__base__/graphics/entity/express-transport-belt/express-transport-belt.png"] = "express-transport-belt",
}

local function layers_of(set)
    local animation = set and set.animation_set
    if not animation then return {} end
    return animation.layers or { animation }
end

local function normalize(color)
    if not color then return nil end
    local r, g, b = color.r or color[1] or 0, color.g or color[2] or 0, color.b or color[3] or 0
    local a = color.a or color[4] or 1
    if r > 1 or g > 1 or b > 1 or a > 1 then r, g, b, a = r / 255, g / 255, b / 255, a / 255 end
    return { r, g, b, a }
end

local function identity(set)
    local parts = {}
    for _, layer in ipairs(layers_of(set)) do
        local tint = normalize(layer.tint)
        parts[#parts + 1] = (layer.filename or "?") .. (tint and string.format("@%.4f,%.4f,%.4f,%.4f", tint[1], tint[2], tint[3], tint[4]) or "")
            .. (layer.tint_as_overlay and "+overlay" or "") .. (layer.blend_mode and ("+" .. layer.blend_mode) or "")
    end
    return table.concat(parts, "|")
end

local function each_connectable(callback)
    for _, type_name in ipairs(CONNECTABLE) do
        for _, entity in pairs(data.raw[type_name] or {}) do
            if entity.belt_animation_set then callback(entity) end
        end
    end
end

-- Replaces every set equal to `old_key` (all connectable types) with a copy of `new_set`.
local function replace_everywhere(old_key, new_set)
    local count = 0
    each_connectable(function(entity)
        if identity(entity.belt_animation_set) == old_key then
            entity.belt_animation_set = table.deepcopy(new_set)
            count = count + 1
        end
    end)
    return count
end

-- 1. Vanilla sheets left on copies made before Prismatic.
for file, belt_name in pairs(VANILLA_SHEETS) do
    local belt = data.raw["transport-belt"][belt_name]
    local layers = belt and layers_of(belt.belt_animation_set)
    if belt and not (#layers == 1 and layers[1].filename == file) then
        local key = identity({ animation_set = { filename = file } })
        local count = replace_everywhere(key, belt.belt_animation_set)
        log("[prismatic-sync] " .. belt_name .. ": vanilla sheet replaced on " .. count .. " prototype(s)")
    end
end

-- 2. Factorissimo linked copies: final speed and graphics of the source prototype.
local synced = 0
for name, linked in pairs(data.raw["linked-belt"] or {}) do
    local source_name = name:match("^factory%-linked%-(.+)$")
    local source
    for _, type_name in ipairs(FACTORISSIMO_SOURCES) do
        local candidate = source_name and data.raw[type_name] and data.raw[type_name][source_name]
        if candidate then source = candidate end
    end
    if source then
        linked.speed = source.speed
        linked.belt_animation_set = table.deepcopy(source.belt_animation_set)
        synced = synced + 1
    end
end
if synced > 0 then log("[prismatic-sync] factory-linked: " .. synced .. " prototype(s) synced") end

-- 3. Audit: superseded belt sheets must not stay in the atlas.
local superseded = {
    "^__base__/graphics/entity/[%w%-]*transport%-belt/[%w%-]*transport%-belt%.png$",
    "^__reskins%-library__/graphics/entity/base/transport%-belt/transport%-belt%-",
}
local uses = {}
each_connectable(function(entity)
    for _, layer in ipairs(layers_of(entity.belt_animation_set)) do
        local file = layer.filename or "?"
        uses[file] = uses[file] or {}
        table.insert(uses[file], entity.type .. "/" .. entity.name)
    end
end)
local files = {}
for file in pairs(uses) do files[#files + 1] = file end
table.sort(files)
for _, file in ipairs(files) do
    local stale = false
    for _, pattern in ipairs(superseded) do
        if file:find(pattern) then stale = true end
    end
    log("[prismatic-sync] " .. (stale and "STALE " or "") .. file .. ": " .. #uses[file]
        .. (stale and (" (" .. table.concat(uses[file], ", ") .. ")") or ""))
end
