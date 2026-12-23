local items = {}
for _, grade in ipairs(require("prototypes.nuclear.grades")) do
  if grade.item ~= "uranium-235" then
    items[#items + 1] = {
      type = "item", name = grade.item, stack_size = 100,
      subgroup = "clowns-uranium-centrifuging", order = grade.item_order,
      icons = {
        {icon = grade.icon .. "-uranium.png", icon_size = 32, scale = 1.75},
        {icon = grade.icon .. ".png", icon_size = 32, scale = 1.2, shift = {-12, -12}},
      },
    }
  end
end
data:extend(items)
