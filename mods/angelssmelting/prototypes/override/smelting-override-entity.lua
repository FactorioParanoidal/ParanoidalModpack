local api, trigger = angelsmods.functions, angelsmods.trigger
local OV = api.OV
if trigger.sintering_tech and trigger.early_sintering_oven then return end

-- Either remove the whole family or expose IV and V as the first two ovens.
-- Internal IDs must stay unchanged for recipes, circuit connections and saves.
local first_hidden = {"angels-sintering-oven", "angels-sintering-oven-2", "angels-sintering-oven-3"}
if not trigger.sintering_tech then
  first_hidden[4], first_hidden[5] = "angels-sintering-oven-4", "angels-sintering-oven-5"
end
OV.disable_recipe(first_hidden)
api.hide(first_hidden)
local graphics = "__angelssmeltinggraphics__/graphics/"
for tier = 2, 5 do
  local technology = data.raw.technology["angels-powder-metallurgy-" .. tier]
  if technology then
    if tier <= #first_hidden then technology.icon = graphics .. "technology/powder-mixer-tech.png" end
    technology.localised_name = {"", {"technology-name.angels-powder-metallurgy"}, " " .. (tier - 1)}
  end
end
OV.remove_prereq("angels-powder-metallurgy-2", "angels-powder-metallurgy-1")
OV.disable_technology("angels-powder-metallurgy-1")
OV.remove_prereq("angels-stone-smelting-1", "angels-powder-metallurgy-1")
OV.add_prereq("angels-stone-smelting-1", "angels-metallurgy-1")
if not trigger.sintering_tech then return end
for _, name in ipairs(first_hidden) do api.set_next_upgrade("assembling-machine", name, nil) end
for tier = 1, 2 do
  local name = "angels-sintering-oven-" .. (tier + 3)
  for _, kind in ipairs({"assembling-machine", "item", "recipe"}) do
    local prototype = data.raw[kind][name]
    if prototype then
      if kind ~= "recipe" then
        prototype.icons = api.add_number_icon_layer({{
          icon = graphics .. "icons/sintering-oven.png", icon_size = 64, scale = 0.5,
        }}, tier, angelsmods.smelting.number_tint)
      end
      if kind ~= "item" then prototype.localised_name = {"entity-name." .. first_hidden[tier]} end
    end
  end
end
