-- Dispatch by prototype group, not by the spelling of an item's ID.
local targets = {technology = "technology", recipe = "recipe", tile = "tile", fluid = "fluid"}
for _, kind in ipairs({"virtual-signal", "optimized-decorative", "asteroid-chunk", "planet",
                       "space-location", "space-connection"}) do
  targets[kind] = "other"
end
for kind in pairs(defines.prototypes.item) do targets[kind] = "item" end
for kind in pairs(defines.prototypes.entity) do targets[kind] = "entity" end
for kind in pairs(defines.prototypes.equipment) do targets[kind] = "equipment" end

-- Proxies show their contents. Effects can be nested in an attack tooltip.
for _, kind in ipairs({
  "entity-ghost", "tile-ghost", "equipment-ghost", "item-entity", "item-request-proxy", "deconstructible-tile-proxy",
  "fire", "sticker", "stream", "beam", "explosion", "projectile", "artillery-projectile",
  "smoke-with-trigger", "particle-source", "artillery-flare", "highlight-box", "speech-bubble", "arrow",
}) do targets[kind] = nil end
return targets
