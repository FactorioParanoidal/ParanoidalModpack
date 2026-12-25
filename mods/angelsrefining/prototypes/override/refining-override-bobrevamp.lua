local OV = angelsmods.functions.OV

if mods["bobrevamp"] then
  -----------------------------------------------------------------------------
  -- LIMESTONE ----------------------------------------------------------------
  -----------------------------------------------------------------------------
  if mods["bobplates"] and settings.startup["bobmods-revamp-hardmode"].value then
    if angelsmods.trigger.washing_tech and data.raw.item["angels-solid-limestone"] then
      OV.global_replace_item("bob-limestone", "angels-solid-limestone")
      angelsmods.functions.hide("bob-limestone")
      OV.disable_recipe({ "bob-limestone" })
      if data.raw.technology["angels-stone-smelting-1"] then OV.add_prereq("concrete", "angels-stone-smelting-1") end
    else
      -- Without washing, Revamp's limestone remains the actual ingredient.
      for _, kind in ipairs({"item", "recipe"}) do
        local limestone = data.raw[kind]["bob-limestone"]
        if limestone then
          limestone.icon, limestone.icon_size = nil, nil
          limestone.icons = {{icon = "__angelsrefininggraphics__/graphics/icons/solid-limestone.png", icon_size = 32}}
        end
      end
    end
  end
end
