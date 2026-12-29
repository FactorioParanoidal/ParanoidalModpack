local icons = "__bobtech__/graphics/icons/"
local function sound(id, volume)
  return {filename = "__base__/sound/item/" .. id .. ".ogg", volume = volume}
end

local function lab(name, sprite, order)
  return {
    type = "item", name = name, icon = icons .. sprite .. ".png", place_result = name,
    subgroup = "production-machine", order = order, stack_size = 10, weight = 100000,
    drop_sound = sound("lab-inventory-move", 0.8), inventory_move_sound = sound("lab-inventory-move", 0.8),
    pick_sound = sound("lab-inventory-pickup", 0.6),
  }
end

local function science_tool(name, icon, order, share_move_sound)
  local move = sound("science-inventory-move", 0.6)
  return {
    type = "tool", name = name, icon = icon, subgroup = "science-pack", order = order,
    stack_size = 200, weight = kg, durability = 1,
    durability_description_key = "description.science-pack-remaining-amount-key",
    factoriopedia_durability_description_key = "description.factoriopedia-science-pack-remaining-amount-key",
    durability_description_value = "description.science-pack-remaining-amount-value",
    drop_sound = move, inventory_move_sound = share_move_sound and move or sound("science-inventory-move", 0.6),
    pick_sound = sound("science-inventory-pickup", 0.6),
  }
end

return {lab = lab, science_tool = science_tool}
