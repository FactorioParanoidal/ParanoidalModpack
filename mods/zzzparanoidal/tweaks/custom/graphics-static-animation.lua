-- One holed static frame plus a synchronized full-size or compact motion sheet.
-- Run after reskins and IC's previews/mode twins. No entity, recipe or runtime behaviour changes.
local sources = require("__zzzparanoidal__/tweaks/custom/graphics-static-animation-data")
local sheets = require("__angelsrefininggraphics__/machine-sheets")
local M = {sources = sources}

-- The atlas sees the original sheets, but splitting them there would break
-- IC's first-frame extraction. Pass only identities to the late owner; require
-- caches are mod-local. Never put this disposable index into a prototype.
function M.begin_index(raw)
    local index = {raw = raw, roots = {}, sheets = {}}
    if paralib then paralib.pending_animation_index = index end
    return index
end

local function check(filename, condition, reason)
    if not condition then error("graphics-static-animation: " .. filename .. ": " .. reason) end
end

local function dimensions(node)
    local size = node.size
    local width, height = node.width, node.height
    if type(size) == "number" then
        width, height = width or size, height or size
    elseif type(size) == "table" then
        width, height = width or size[1], height or size[2]
    end
    return width, height
end

function M.apply(raw, logger)
    local seen, counts = {}, {}
    local function walk(node)
        seen[node] = true
        local filename = node.filename
        local source = sources[filename]
        if source then
            local width, height = dimensions(node)
            check(filename, not node.layers and not node.stripes and not node.filenames, "expected a single sheet")
            check(filename, width == source.width and height == source.height, "frame dimensions changed")
            check(filename, (node.x or 0) == 0 and (node.y or 0) == 0 and not node.position, "unexpected sheet offset")
            check(filename, (node.direction_count or 1) == 1, "multi-direction sheet is not supported")
            local frames = node.frame_count or 1
            local count = counts[filename]
            if not count then
                count = {animations = 0, pictures = 0}
                counts[filename] = count
            end
            if frames == 1 then
                -- IC defect silhouettes use the intact reference frame, not a holed base by itself.
                check(filename, not node.frame_sequence, "unexpected sequence on a single picture")
                node.filename = source.reference
                count.pictures = count.pictures + 1
            else
                check(filename, frames == source.frames and node.line_length == source.columns, "frame layout changed")
                check(filename, not node.run_mode or node.run_mode == "forward", "unsupported playback mode")
                check(filename, not node.allow_reducing_frames, "frame reduction would desynchronise layers")
                local cycle = frames
                if node.frame_sequence then
                    cycle = #node.frame_sequence
                    check(filename, cycle > 0, "empty sequence")
                    for _, frame in ipairs(node.frame_sequence) do
                        check(filename, frame >= 1 and frame <= frames and frame == math.floor(frame), "sequence frame out of range")
                    end
                end
                local repeats = cycle * (node.repeat_count or 1)
                check(filename, repeats >= 1 and repeats <= 255 and repeats == math.floor(repeats), "static repeat_count exceeds uint8")
                if source.crop then
                    local x, y, w, h = table.unpack(source.crop)
                    check(filename, x >= 0 and y >= 0 and x+w <= width and y+h <= height, "crop outside frame")
                end
                -- The parent WorkingVisualisation still controls both layers.
                sheets.replace(node, source, repeats)
                if source.crop then node.layers[2].size = nil end
                count.animations = count.animations + 1
            end
            return
        end
        for _, child in pairs(node) do
            if type(child) == "table" and not seen[child] then walk(child) end
        end
    end
    local index = paralib and paralib.pending_animation_index
    if index and index.raw == raw then
        paralib.pending_animation_index = nil
        -- No transformations before IC has made its copies. The atlas already
        -- located each shared sheet once. Check its current filename again.
        for _, node in ipairs(index.sheets) do
            if type(node) == "table" and not seen[node] then walk(node) end
        end
    else
        index = nil -- standalone use, or a different catalogue
    end
    -- New/replaced prototypes in any family, including silhouettes and twins.
    -- Machine graphics can also be edited in place by late integrations.
    local live = {['assembling-machine'] = true, furnace = true, generator = true, ['mining-drill'] = true}
    for kind, prototypes in pairs(raw) do
        local roots = index and not live[kind] and index.roots
        for _, prototype in pairs(prototypes) do
            if (not roots or not roots[prototype]) and type(prototype) == "table" and not seen[prototype] then
                walk(prototype)
            end
        end
    end
    if raw["assembling-machine"] then
        require("__zzzparanoidal__/tweaks/custom/graphics-induction-bodies")(raw["assembling-machine"])
    end
    if logger then
        local parts = {}
        for filename, count in pairs(counts) do
            parts[#parts + 1] = filename .. "=" .. count.animations .. " animations/" .. count.pictures .. " pictures"
        end
        table.sort(parts)
        logger("graphics-static-animation: " .. (#parts > 0 and table.concat(parts, "; ") or "no matching sources"))
    end
    return counts
end

return M
