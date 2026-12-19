local item = angelsmods.functions.TNT.get_item_from_name
local products = {
  "",
  item("plastic-bar"),
  item("explosives"),
  item(data.raw.item["bob-resin"] and "bob-resin" or "angels-solid-resin"),
  item(data.raw.item["bob-rubber"] and "bob-rubber" or "angels-solid-rubber"),
  item("sulfuric-acid", "fluid"),
  { "", "- [img=item/solid-fuel] ", { "tips-and-tricks-description.angels-petrochem-fuels" }, "\n" },
}

return { "tips-and-tricks-description.angels-petrochem", products, item("angels-natural-gas", "entity", "") }
