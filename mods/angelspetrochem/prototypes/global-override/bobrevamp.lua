local OV = angelsmods.functions.OV
local move_item = angelsmods.functions.move_item

if mods["bobrevamp"] then
  local hard_mode = mods["bobplates"] and settings.startup["bobmods-revamp-hardmode"].value
  -----------------------------------------------------------------------------
  -- SOLID FUEL ---------------------------------------------------------------
  -----------------------------------------------------------------------------
  move_item("solid-fuel-from-light-oil", "angels-petrochem-fuel", "e[bob]-a", "recipe")
  move_item("solid-fuel-from-petroleum-gas", "angels-petrochem-fuel", "e[bob]-b", "recipe")
  move_item("solid-fuel-from-heavy-oil", "angels-petrochem-fuel", "e[bob]-c", "recipe")
  move_item("bob-solid-fuel-from-hydrogen", "angels-petrochem-fuel", "e[bob]-d", "recipe")

  OV.disable_technology({ "solid-fuel" })

  if mods["bobwarfare"] then
    -- Napalm capsules require Liquid fuel / Fuel oil
    OV.add_prereq("military-3", "flammables")
  end

  -----------------------------------------------------------------------------
  -- REGULAR MODE -------------------------------------------------------------
  -----------------------------------------------------------------------------
  OV.disable_recipe("bob-petroleum-gas-sweetening")

  angelsmods.functions.hide("bob-sour-gas")

  OV.hide_recipe("ammonia")
  OV.converter_fluid("ammonia", "angels-gas-ammonia")

  if angelsmods.trigger.disable_bobs_chemical_plants then
    -- Bob 2.1 names the research bob-chemical-plant; the recipe is still
    -- chemical-plant. Only retire gates whose reward Angel actually replaces.
    local destination = data.raw.technology["angels-basic-chemistry-2"]
    local function grants_plant(technology, exclusive)
      local found = false
      for _, effect in ipairs(technology and technology.effects or {}) do
        if effect.type == "unlock-recipe" and effect.recipe == "chemical-plant" then found = true
        elseif exclusive then return false end
      end
      return found
    end
    if destination and not destination.hidden and destination.enabled ~= false and grants_plant(destination) then
      for _, name in ipairs({"bob-chemical-plant", "chemical-plant"}) do
        if grants_plant(data.raw.technology[name], true) then OV.global_replace_technology(name, destination.name) end
      end
    end
  end

  OV.converter_fluid("bob-dinitrogen-tetroxide", "angels-gas-dinitrogen-tetroxide")
  OV.converter_fluid("bob-hydrazine", "angels-gas-hydrazine")
  local generator = data.raw.generator["bob-hydrazine-generator"]
  local box = generator and generator.fluid_box
  if box and box.filter == "bob-hydrazine" and data.raw.fluid["angels-gas-hydrazine"] then
    generator.fluid_box = table.deepcopy(box)
    generator.fluid_box.filter = "angels-gas-hydrazine"
  end
  OV.global_replace_technology("bob-hydrazine", "angels-nitrogen-processing-3")

  OV.disable_recipe({
    "bob-dinitrogen-tetroxide",
    "bob-hydrazine",
    "bob-hydrogen-peroxide",
    "bob-enriched-fuel-from-hydrazine",
  })
  angelsmods.functions.hide("bob-hydrogen-peroxide")

  -----------------------------------------------------------------------------
  -- HARDMODE -----------------------------------------------------------------
  -----------------------------------------------------------------------------
  if hard_mode then
    OV.hide_recipe("bob-carbon-dioxide-oil-processing")
    --disable all the recipes
    --NaClO3+H2O-->NaClO4+H2
    --OV.remove_unlock("lithium-processing", "sodium-perchlorate")
    --NaCl+H2O-->NaClO3+H2O
    --OV.remove_unlock("lithium-processing", "sodium-chlorate")
    OV.disable_recipe({ "bob-sodium-chlorate", "bob-sodium-perchlorate" })
    --make pre-reqs match new unlock point
    OV.add_prereq("bob-lithium-processing", "angels-chlorine-processing-4")
    OV.set_science_pack("bob-lithium-processing", "chemical-science-pack", 1)

    OV.converter_fluid("bob-carbon-dioxide", "angels-gas-carbon-dioxide")

    OV.global_replace_item("bob-sodium-carbonate", "angels-solid-sodium-carbonate")
    angelsmods.functions.hide("bob-sodium-carbonate")

    OV.global_replace_item("bob-sodium-perchlorate", "angels-solid-sodium-perchlorate")
    angelsmods.functions.hide("bob-sodium-perchlorate")

    OV.global_replace_item("bob-sodium-chlorate", "angels-solid-sodium-chlorate")
    angelsmods.functions.hide("bob-sodium-chlorate")

    OV.converter_fluid("bob-nitric-oxide", "angels-gas-nitrogen-monoxide")

    -- The current bob-nitrogen-dioxide conversion belongs to the Plates
    -- override. A legacy provider may additionally expose the older ID.
    if data.raw.fluid["bob-nitric-dioxide"] then
      OV.converter_fluid("bob-nitric-dioxide", "angels-gas-nitrogen-dioxide")
    end

    OV.disable_recipe({
      "bob-nitric-oxide",
      "bob-carbon-dioxide",
    })
  end

  -----------------------------------------------------------------------------
  -- RTG ----------------------------------------------------------------------
  -----------------------------------------------------------------------------
  if mods["bobplates"] and settings.startup["bobmods-revamp-rtg"].value then
    if not hard_mode then
      OV.global_replace_item("bob-sodium-carbonate", "angels-solid-sodium-carbonate")
      angelsmods.functions.hide("bob-sodium-carbonate")
    else
      OV.disable_recipe({
        "bob-ammoniated-brine",
        "bob-sodium-bicarbonate",
        "bob-sodium-carbonate", -- angels has own process of creating "angels-solid-sodium-carbonate" from saline water
      })
      angelsmods.functions.hide("bob-ammoniated-brine")
      angelsmods.functions.hide("bob-sodium-bicarbonate")
      OV.disable_recipe({ "bob-ammonium-chloride-reprocessing" })
      angelsmods.functions.hide("bob-ammonium-chloride")
    end
  end
end
