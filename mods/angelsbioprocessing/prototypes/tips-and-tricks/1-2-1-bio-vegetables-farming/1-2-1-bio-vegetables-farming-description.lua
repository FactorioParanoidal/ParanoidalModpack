local tnt = angelsmods.functions.TNT
local items = { "" }
local separator = { "", " ", { "tips-and-tricks-sub.angels-crop-seed-pair" }, " " }

for _, climate in ipairs({ "temperate", "swamp", "desert" }) do
  local prefix = "angels-" .. climate .. "-"
  items[#items + 1] = tnt.get_item_from_name(prefix .. "garden", "item", "\n[font=default-bold]")
  for i = 1, 5 do
    local crop = prefix .. i
    items[#items + 1] = tnt.get_items_from_name({ crop, crop .. "-seed" }, "item", separator)
  end
end
items[#items + 1] = { "", { "tips-and-tricks-sub.angels-farm-seeds-to-crops" }, "\n" }

return { "", { "tips-and-tricks-description.angels-vegetables-farming" }, items }
