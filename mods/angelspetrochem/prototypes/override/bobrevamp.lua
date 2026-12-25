local OV = angelsmods.functions.OV
local move_item = angelsmods.functions.move_item

if mods["bobrevamp"] and mods["bobplates"] then
  -----------------------------------------------------------------------------
  -- SOLID FUEL ---------------------------------------------------------------
  -----------------------------------------------------------------------------
  local hydrogen = data.raw.recipe["bob-solid-fuel-from-hydrogen"]
  if hydrogen then
    hydrogen.icon = nil
    hydrogen.icons = angelsmods.functions.create_solid_recipe_icon({
      { "__angelspetrochemgraphics__/graphics/icons/molecules/hydrogen.png", 72 },
    }, "solid-fuel")
  end

  -----------------------------------------------------------------------------
  -- RTG ----------------------------------------------------------------------
  -----------------------------------------------------------------------------
  local cobaltate = data.raw.item["bob-sodium-cobaltate"]
  if settings.startup["bobmods-revamp-rtg"].value and cobaltate and data.raw.recipe["bob-sodium-cobaltate"] then
    cobaltate.icon, cobaltate.icons, cobaltate.icon_size =
      "__angelspetrochemgraphics__/graphics/icons/solid-sodium-cobaltate.png", nil, 32
    move_item("bob-sodium-cobaltate", "angels-petrochem-sodium", "b[sodium]-d[solid-sodium-cobaltate]")

    OV.patch_recipes({
      {
        name = "bob-sodium-cobaltate",
        icon = "__angelspetrochemgraphics__/graphics/icons/solid-sodium-cobaltate.png",
        icon_size = 32,
        subgroup = "angels-petrochem-sodium",
        order = "b[sodium]-d[solid-sodium-cobaltate]",
      },
    })
    if settings.startup["bobmods-revamp-hardmode"].value then
      OV.patch_recipes({
        {
          name = "angels-solid-calcium-chloride",
          icons = angelsmods.functions.create_solid_recipe_icon(
            nil,
            "angels-solid-calcium-chloride",
            { "angels-gas-hydrogen-chloride" }
          ),
          order = "e[solid-calcium-chloride]-a",
        },
      })
    end
    if data.raw.technology["bob-rtg"] and data.raw.technology["angels-sodium-processing-2"] then
      OV.add_prereq("bob-rtg", "angels-sodium-processing-2")
    end
  end
end
