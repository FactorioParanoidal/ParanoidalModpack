-- The lab, technologies, tools and recipes are one optional family. Keep the
-- uncoloured artifact in the gate: the lab itself consumes it as well.
local packs = {}
for i, suffix in ipairs({"", "-blue", "-orange", "-purple", "-yellow", "-green", "-red"}) do
  local artifact = "bob-alien-artifact" .. suffix
  if not data.raw.item[artifact] then return {} end
  packs[i] = {
    artifact = artifact,
    name = "bob-alien-science-pack" .. suffix,
    icon = "__bobtech__/graphics/icons/alien-science-pack" .. suffix .. ".png",
    order = "g[science-pack-6-" .. string.char(96 + i) .. "]",
  }
end
return packs
