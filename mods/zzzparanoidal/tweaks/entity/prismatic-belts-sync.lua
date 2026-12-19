-- Final belt copies may predate both the Prismatic pass and the speed tweaks.
if not mods["prismatic-belts"] then return end

local connectables = { "transport-belt", "underground-belt", "splitter", "lane-splitter", "loader-1x1", "loader", "linked-belt" }
-- Mirror Factorissimo's last-writer order if names coincide across types.
local source_types = { "linked-belt", "transport-belt", "underground-belt", "loader-1x1", "loader", "splitter", "lane-splitter" }
local vanilla = {
    { name = "transport-belt", frames = 16 },
    { name = "fast-transport-belt", frames = 32 },
    { name = "express-transport-belt", frames = 32 },
}

local function single_layer(set)
    local animation = set and set.animation_set
    if not animation then return end
    if not animation.layers then return animation end
    if #animation.layers == 1 then return animation.layers[1] end
end

local function vanilla_layout(layer, frames)
    if layer.tint or layer.tint_as_overlay or layer.blend_mode then return false end
    local size = layer.size
    local width = type(size) == "table" and size[1] or size or layer.width
    local height = type(size) == "table" and size[2] or size or layer.height
    local pos = layer.position
    return width == 128 and height == 128 and layer.frame_count == frames and layer.direction_count == 20
        and layer.scale == 0.5 and (layer.x or 0) == 0 and (layer.y or 0) == 0
        and (not pos or (pos[1] == 0 and pos[2] == 0)) and not layer.frame_sequence
        and (not layer.line_length or layer.line_length == 0 or layer.line_length == frames)
end

-- A direct file lookup replaces three full scans and per-layer identity strings.
-- Deliberately ignore speed here: copies may still carry a pre-Bob speed.
local replacements = {}
for _, row in ipairs(vanilla) do
    local file = "__base__/graphics/entity/" .. row.name .. "/" .. row.name .. ".png"
    local belt = data.raw["transport-belt"][row.name]
    local set = belt and belt.belt_animation_set
    local current = single_layer(set)
    if set and set.animation_set and not (current and current.filename == file) then
        row.set, row.count = set, 0
        replacements[file] = row
    end
end

local function each_connectable(fn)
    for _, kind in ipairs(connectables) do
        for _, entity in pairs(data.raw[kind] or {}) do
            if entity.belt_animation_set then fn(entity) end
        end
    end
end

-- A factory copy with a live source will receive its entire set below. Do
-- not first deep-copy a vanilla replacement that would be discarded. Keep
-- original order and first-pass normalization for chained linked sources.
local sources, targets, used_as_source = {}, {}, {}
for name, linked in pairs(data.raw["linked-belt"] or {}) do
    local source_name = name:match("^factory%-linked%-(.+)$")
    if source_name then
        for i = #source_types, 1, -1 do
            local group = data.raw[source_types[i]]
            local source = group and group[source_name]
            if source then
                sources[linked], used_as_source[source] = source, true
                targets[#targets + 1] = linked
                break
            end
        end
    end
end

each_connectable(function(entity)
    if sources[entity] and not used_as_source[entity] then return end
    local layer = single_layer(entity.belt_animation_set)
    local row = layer and replacements[layer.filename]
    if row and vanilla_layout(layer, row.frames) then
        entity.belt_animation_set = table.deepcopy(row.set)
        row.count = row.count + 1
    end
end)
for _, row in ipairs(vanilla) do
    if row.count then log("[prismatic-sync] " .. row.name .. ": vanilla sheet replaced on " .. row.count .. " prototype(s)") end
end
for _, linked in ipairs(targets) do
    local source = sources[linked]
    linked.speed = source.speed
    linked.belt_animation_set = table.deepcopy(source.belt_animation_set)
end
if #targets > 0 then log("[prismatic-sync] factory-linked: " .. #targets .. " prototype(s) synced") end

-- Keep the existing per-sheet diagnostics, retaining object names only for stale sheets.
local usage, files = {}, {}
local function record(entity, layer)
    local file = layer.filename or "?"
    local entry = usage[file]
    if not entry then
        local stale = file:find("^__base__/graphics/entity/[%w%-]*transport%-belt/[%w%-]*transport%-belt%.png$")
            or file:find("^__reskins%-library__/graphics/entity/base/transport%-belt/transport%-belt%-")
        entry = { count = 0, names = stale and {} or nil }
        usage[file] = entry
        files[#files + 1] = file
    end
    entry.count = entry.count + 1
    if entry.names then entry.names[entry.count] = entity.type .. "/" .. entity.name end
end

each_connectable(function(entity)
    local animation = entity.belt_animation_set.animation_set
    if not animation then return end
    if animation.layers then
        for _, layer in ipairs(animation.layers) do record(entity, layer) end
    else
        record(entity, animation)
    end
end)
table.sort(files)
for _, file in ipairs(files) do
    local entry = usage[file]
    log("[prismatic-sync] " .. (entry.names and "STALE " or "") .. file .. ": " .. entry.count
        .. (entry.names and (" (" .. table.concat(entry.names, ", ") .. ")") or ""))
end
