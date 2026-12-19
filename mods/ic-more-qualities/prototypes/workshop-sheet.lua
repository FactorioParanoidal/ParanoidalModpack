-- Standalone fallback for the workshop sheet that shipped in split form.
-- Run late so a silhouette copied from the original leaf uses the intact reference frame.
local source = "__ic-more-qualities__/graphics/entity/refine-workshop/refine-workshop"

return function(raw)
    local seen = {}
    local function walk(node)
        if type(node) ~= "table" or seen[node] then return end
        seen[node] = true
        if node.filename == source .. ".png" then
            if (node.frame_count or 1) == 1 then
                node.filename = source .. "-gfx-reference.png"
            else
                local base, animation = table.deepcopy(node), table.deepcopy(node)
                base.filename = source .. "-gfx-static.png"
                base.frame_count, base.line_length = 1, 1
                base.repeat_count = (node.frame_sequence and #node.frame_sequence or node.frame_count)
                    * (node.repeat_count or 1)
                base.frame_sequence = nil
                animation.filename = source .. "-gfx-animation.png"
                animation.width, animation.height = 118, 99
                local shift, k = node.shift or {0, 0}, (node.scale or 1) / 32
                animation.shift = {shift[1] - 9*k, shift[2] - 63.5*k}
                for key in pairs(node) do node[key] = nil end
                node.layers = {base, animation}
            end
        else
            for _, child in pairs(node) do walk(child) end
        end
    end
    walk(raw)
end
