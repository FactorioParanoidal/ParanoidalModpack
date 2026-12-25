-- A later owner can deliberately supply an icon stack (tier overlays, reskins).
-- Keep it intact; the original donor's icons were removed when making the copies.
for _, spec in ipairs(require('prototypes.item.variants')) do
    for _, kind in ipairs({'item', 'recipe', spec.kind}) do
        local prototype = data.raw[kind] and data.raw[kind][spec.id]
        if prototype and not prototype.icons and (not prototype.icon or prototype.icon == spec.icon) then
            prototype.icon, prototype.icon_size = spec.icon, 64
        end
    end
end
