--[[
Try to keep the dectorio brick wall texture.
Progression is then:
Stone
Concrete Block
Refined Concrete
Steel
]]
local util = require("data-util")
local original_wall = require("__aai-industry__/prototypes/phase-3/compatibility/dectorio/vanilla-wall")
local concrete_wall = data.raw.wall["concrete-wall"]
local dectorio_wall = data.raw.wall["dect-concrete-wall"]
local function link_upgrade(wall, target, target_item)
  if wall.fast_replaceable_group and wall.fast_replaceable_group == target.fast_replaceable_group
    and table.compare(wall.collision_box or {}, target.collision_box or {})
    and table.compare(wall.collision_mask or {}, target.collision_mask or {})
    and target_item and not target_item.hidden and target_item.place_result == target.name then
    wall.next_upgrade = target.name
  end
end

if dectorio_wall and concrete_wall and data.raw.wall["stone-wall"]
    and data.raw.item["stone-wall"] and data.raw.item["dect-concrete-wall"]
    and data.raw.recipe["dect-concrete-wall"] and data.raw.recipe["concrete-wall"]
    and data.raw.technology["dect-advanced-wall"] and data.raw.technology["concrete-walls"] then
  local original_wall_pictures = table.deepcopy(original_wall.pictures) -- concrete
  local dectorio_wall_pictures = table.deepcopy(data.raw.wall["stone-wall"].pictures)
  local stone_wall_pictures = original_wall_pictures
  util.replace_filenames_recursive(stone_wall_pictures, "__base__/graphics/entity/wall/", "__aai-industry__/graphics/entity/stone-wall/")

  local stone_wall = data.raw.wall["stone-wall"]
  stone_wall.pictures = stone_wall_pictures
  stone_wall.icons = nil
  stone_wall.icon = "__aai-industry__/graphics/icons/stone-wall.png"
  stone_wall.icon_size = 64
  stone_wall.max_health = 250
  local stone_wall_item = data.raw.item["stone-wall"]
  stone_wall_item.icons = nil
  stone_wall_item.icon = "__aai-industry__/graphics/icons/stone-wall.png"
  stone_wall_item.icon_size = 64

  dectorio_wall.pictures = dectorio_wall_pictures
  dectorio_wall.icons = nil
  dectorio_wall.icon = "__Dectorio__/graphics/icons/stone-brick-wall.png"
  dectorio_wall.icon_size = 64
  dectorio_wall.localised_name = {"entity-name.concrete-block-wall"}
  dectorio_wall.max_health = 400
  local dectorio_wall_item = data.raw.item["dect-concrete-wall"]
  dectorio_wall_item.icons = nil
  dectorio_wall_item.icon = "__Dectorio__/graphics/icons/stone-brick-wall.png"
  dectorio_wall_item.icon_size = 64
  dectorio_wall_item.localised_name = {"entity-name.concrete-block-wall"}

  data.raw.recipe["dect-concrete-wall"].ingredients = {
    {type = "item", name = "stone-wall", amount = 1},
    {type = "item", name = "concrete", amount = 4},
  }

  util.remove_recipes_from_technologies("dect-concrete-wall-from-stone-wall")
  data.raw.recipe["dect-concrete-wall-from-stone-wall"] = nil
  util.tech_remove_ingredients ("dect-advanced-wall", {"military-science-pack"})

  util.tech_add_ingredients ("concrete-walls", {"military-science-pack"})
  util.tech_remove_prerequisites("concrete-walls", {"stone-wall"})
  util.tech_add_prerequisites("concrete-walls", {"dect-advanced-wall"})


  link_upgrade(stone_wall, dectorio_wall, dectorio_wall_item)
  link_upgrade(dectorio_wall, concrete_wall, data.raw.item["concrete-wall"])
  concrete_wall.max_health = 600
  concrete_wall.localised_name = {"entity-name.refined-concrete-wall"}
  data.raw.recipe["concrete-wall"].ingredients = {
    {type = "item", name = "dect-concrete-wall", amount = 1},
    {type = "item", name = "iron-stick", amount = 4},
    {type = "item", name = "refined-concrete", amount = 4},
  }
end
