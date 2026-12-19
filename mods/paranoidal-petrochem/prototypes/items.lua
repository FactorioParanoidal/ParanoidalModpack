local root = "__paranoidal-petrochem__/graphics/icons/"
local function item(name, subgroup, order, file)
  return {
    type = "item", name = name,
    icon = root .. (file or name) .. ".png", icon_size = 32,
    subgroup = "angels-petrochem-" .. subgroup, order = order,
    stack_size = 100,
  }
end

data:extend({
  item("solid-pc", "solids-fluids", "d[solid-pc]", "solid-polycarbonate"),
  item("solid-pmma", "solids-fluids", "d[solid-pmma]", "solid-polymethyl-methacrylate"),
  item("solid-ammonium-sulphate", "sulfur", "a[solid-ammonium-sulphate]"),
  item("catalyst-metal-cyan", "catalysts", "e[catalyst-metal-cyan]"),
})

local rubbers = {}
for _, stage in ipairs({"additive", "block", "slab", "pellet", "powder", "vulcanised", "waste"}) do
  local part = item("solid-rubber-" .. stage, "solids", "f[rubber-" .. stage .. "]")
  if stage == "vulcanised" then
    part.icon = "__angelspetrochemgraphics__/graphics/icons/solid-rubber.png"
  else
    part.icon_size = 64
  end
  rubbers[#rubbers + 1] = part
end
rubbers[#rubbers + 1] = {
  type = "item", name = "angels-roll-rubber",
  icons = {{icon = root .. "roll-blank.png", tint = {r = 0, g = 0, b = 0}, icon_size = 32}},
  subgroup = "angels-petrochem-solids", order = "ya", stack_size = 200,
}
data:extend(rubbers)
