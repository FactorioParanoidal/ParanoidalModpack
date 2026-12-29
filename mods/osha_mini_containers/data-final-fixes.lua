-- A later owner can deliberately supply an icon stack (tier overlays, reskins).
-- Keep it intact; the original donor's icons were removed when making the copies.
local function restore_icon(kind, spec)
    local prototype = data.raw[kind] and data.raw[kind][spec.id]
    if not prototype or prototype.icons then return end
    if not prototype.icon or (prototype.icon == spec.icon and prototype.icon_size ~= 64) then
        prototype.icon, prototype.icon_size = spec.icon, 64
    end
end

for _, spec in ipairs(require('prototypes.item.variants')) do
    restore_icon('item', spec)
    restore_icon('recipe', spec)
    restore_icon(spec.kind, spec)
end
