local util = require("data-util")

local derive = require("prototypes.derived-entity")
local stone = data.raw.wall["stone-wall"]
stone.icons = nil
stone.icon = "__aai-industry__/graphics/icons/stone-wall.png"
stone.icon_size = 64
stone.pictures = table.deepcopy(stone.pictures)
util.replace_filenames_recursive(stone.pictures, "__base__/graphics/entity/wall/", "__aai-industry__/graphics/entity/stone-wall/")
data.raw.wall["stone-wall"].fast_replaceable_group = data.raw.wall["stone-wall"].fast_replaceable_group or "wall"
data.raw.wall["stone-wall"].max_health = 350
data.raw.wall["stone-wall"].next_upgrade = "concrete-wall"
data.raw.wall["stone-wall"].hide_resistances = false
data.raw.wall["stone-wall"].resistances = {
 {
   percent = 20,
   type = "physical"
 },
 {
   decrease = 45,
   percent = 60,
   type = "impact"
 },
 {
   percent = 30,
   type = "explosion"
 },
 {
   percent = 100,
   type = "fire"
 },
 {
   percent = 70,
   type = "acid"
 },
 {
   percent = 70,
   type = "laser"
 },
 {
   percent = 70,
   type = "poison"
 }
}

local concrete = derive(stone, "concrete-wall")
util.replace_filenames_recursive(concrete.pictures, "__aai-industry__/graphics/entity/stone-wall/", "__aai-industry__/graphics/entity/concrete-wall/")
concrete.max_health = 800
concrete.next_upgrade = "steel-wall"
concrete.resistances = {
 {
   percent = 50,
   type = "physical"
 },
 {
   decrease = 50,
   percent = 70,
   type = "impact"
 },
 {
   percent = 50,
   type = "explosion"
 },
 {
   percent = 100,
   type = "fire"
 },
 {
   percent = 80,
   type = "acid"
 },
 {
   percent = 80,
   type = "laser"
 },
 {
   percent = 80,
   type = "poison"
 }
}
data:extend({concrete})

local steel = derive(concrete, "steel-wall")
local steel_path = "__aai-industry__/graphics/entity/steel-wall/"
util.replace_filenames_recursive(steel.pictures, "__aai-industry__/graphics/entity/concrete-wall/", steel_path)
-- Only these AAI sheets need the pixel correction. Some wall providers share
-- shift tables between segments; never move their shadows or other variants.
for key, pixels in pairs({corner_right_down = 2, straight_horizontal = 2, ending_left = 1, ending_right = 1}) do
  local picture = steel.pictures[key]
  local layer = picture and (picture.layers and picture.layers[1] or picture)
  if layer and layer.filename and layer.filename:sub(1, #steel_path) == steel_path then
    local shift = layer.shift or {0, 0}
    layer.shift = {shift.x or shift[1], (shift.y or shift[2]) - pixels / 32}
  end
end
steel.max_health = 1000
steel.next_upgrade = nil
steel.resistances = {
 {
   percent = 90,
   type = "physical"
 },
 {
   decrease = 100,
   percent = 90,
   type = "impact"
 },
 {
   decrease = 10,
   percent = 70,
   type = "explosion"
 },
 {
   percent = 100,
   type = "fire"
 },
 {
   percent = 90,
   type = "acid"
 },
 {
   percent = 90,
   type = "laser"
 },
 {
   percent = 90,
   type = "poison"
 }
}


-- this kind of code can be used for having walls mirror the effect
-- there can be multiple reaction items
steel.attack_reaction =
{
  {
    ---- how far the mirroring works
    range = 2,
    ---- what kind of damage triggers the mirroring
    ---- if not present then anything triggers the mirroring
    damage_type = "physical",
    ---- caused damage will be multiplied by this and added to the subsequent damages
    reaction_modifier = 0.1,
    action =
    {
      type = "direct",
      action_delivery =
      {
        type = "instant",
        target_effects =
        {
          type = "damage",
          ---- always use at least 0.1 damage
          damage = {amount = 0.1, type = "physical"}
        }
      }
    },
  }
}
steel.mined_sound = { filename = "__base__/sound/metallic-chest-close.ogg", volume = 0.7 }
steel.vehicle_impact_sound =  { filename = "__base__/sound/car-metal-impact.ogg", volume = 1.0 }
data:extend({steel})
