-- One holed static frame plus a synchronized full-size or compact motion sheet.
-- Run after reskins and IC's previews/mode twins. No entity, recipe or runtime behaviour changes.
local sources = require("__zzzparanoidal__/tweaks/custom/graphics-static-animation-data")
local M = {sources = sources}

-- The atlas sees the original sheets, but splitting them there would break
-- IC's first-frame extraction. Pass only identities to the late owner; require
-- caches are mod-local. Never put this disposable index into a prototype.
function M.begin_index(raw)
    local index = {raw = raw, roots = {}, sheets = {}}
    if paralib then paralib.pending_animation_index = index end
    return index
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
        if type(node) ~= "table" or seen[node] then return end
        seen[node] = true
        local source = sources[node.filename]
        if source then
            local width, height = dimensions(node)
            local filename = node.filename
            local function check(condition, reason)
                assert(condition, "graphics-static-animation: " .. filename .. ": " .. reason)
            end
            check(not node.layers and not node.stripes and not node.filenames, "expected a single sheet")
            check(width == source.width and height == source.height, "frame dimensions changed")
            check((node.x or 0) == 0 and (node.y or 0) == 0 and not node.position, "unexpected sheet offset")
            check((node.direction_count or 1) == 1, "multi-direction sheet is not supported")
            local frames = node.frame_count or 1
            local count = counts[filename] or {animations = 0, pictures = 0}
            counts[filename] = count
            if frames == 1 then
                -- IC defect silhouettes use the intact reference frame, not a holed base by itself.
                check(not node.frame_sequence, "unexpected sequence on a single picture")
                node.filename = source.reference
                count.pictures = count.pictures + 1
            else
                check(frames == source.frames and node.line_length == source.columns, "frame layout changed")
                check(not node.run_mode or node.run_mode == "forward", "unsupported playback mode")
                check(not node.allow_reducing_frames, "frame reduction would desynchronise layers")
                local cycle = frames
                if node.frame_sequence then
                    cycle = #node.frame_sequence
                    check(cycle > 0, "empty sequence")
                    for _, frame in ipairs(node.frame_sequence) do
                        check(frame >= 1 and frame <= frames and frame == math.floor(frame), "sequence frame out of range")
                    end
                end
                local repeats = cycle * (node.repeat_count or 1)
                check(repeats >= 1 and repeats <= 255 and repeats == math.floor(repeats), "static repeat_count exceeds uint8")
                local base, animation = table.deepcopy(node), table.deepcopy(node)
                animation.filename = source.animation
                if source.crop then
                    local x, y, w, h = table.unpack(source.crop)
                    check(x >= 0 and y >= 0 and x+w <= width and y+h <= height, "crop outside frame")
                    local shift, k = node.shift or {0, 0}, (node.scale or 1) / 32
                    animation.shift = {(shift.x or shift[1]) + (x + (w-width)/2)*k,
                        (shift.y or shift[2]) + (y + (h-height)/2)*k}
                    animation.size, animation.width, animation.height = nil, w, h
                end
                base.filename = source.static
                base.frame_count, base.repeat_count, base.line_length = 1, repeats, 1
                base.frame_sequence = nil
                -- Nested Animation.layers are native. Parent WorkingVisualisation flags (fadeout,
                -- always_draw, recipe tint) stay outside this node and still apply to both layers.
                -- Only the motion rectangle's local origin changes.
                for key in pairs(node) do node[key] = nil end
                node.layers = {base, animation}
                count.animations = count.animations + 1
            end
            return
        end
        for _, child in pairs(node) do
            if type(child) == "table" then walk(child) end
        end
    end
    local index = paralib and paralib.pending_animation_index
    if index and index.raw == raw then
        paralib.pending_animation_index = nil
        -- No transformations before IC has made its copies. The atlas already
        -- located each shared sheet once. Check its current filename again.
        for _, node in ipairs(index.sheets) do walk(node) end
    else
        index = nil -- standalone use, or a different catalogue
    end
    -- New/replaced prototypes in any family, including silhouettes and twins.
    -- Machine graphics can also be edited in place by late integrations.
    local live = {['assembling-machine'] = true, furnace = true, generator = true, ['mining-drill'] = true}
    for kind, prototypes in pairs(raw) do
        local roots = index and not live[kind] and index.roots
        for _, prototype in pairs(prototypes) do
            if not roots or not roots[prototype] then walk(prototype) end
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
