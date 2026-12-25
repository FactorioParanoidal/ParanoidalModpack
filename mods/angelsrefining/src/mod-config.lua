local sea_pump = require("src.sea-pump")

return function(configuration_data)
  local mod_changes = configuration_data.mod_changes["angelspump"]
  if mod_changes and mod_changes.new_version ~= mod_changes.old_version then
    if mod_changes.new_version then
      log(string.format("Updating angelspump from version %q to version %q",
        mod_changes.old_version or "nil", mod_changes.new_version))
    else
      log(string.format("Removed legacy angelspump version %q", mod_changes.old_version))
    end

    --------------------------------------------------
    -- Sea pump script-----                         --
    --------------------------------------------------
    if not storage.SP_data then
      log("Updating sea pump from version 0 to latest version.")
      sea_pump:on_init()
    end

    if storage.SP_data.version == 1 then
      log("Updating sea pump from version 1 to version 2.")
      storage.SP_data["entity_modules_data_tag"] = "sea-pump-modules_request" -- the tag name where the data is stored in the entity
      storage.SP_data.version = 2
    end
  end

  local factorissimo = script.active_mods["Paranoidal-factorissimo-4"]
  for _, force in pairs(game.forces) do
    force.reset_technologies()
    force.reset_recipes()
    for tech_name, tech in pairs(force.technologies) do
      if tech.researched then
        for tech_name, effect in pairs(tech.prototype.effects) do
          if effect.type == "unlock-recipe" then
            force.recipes[effect.recipe].enabled = true
          end
        end
      end
      -- reset_technologies preserves the force flag; Factorissimo owns these two flags.
      local owned_by_factorissimo = factorissimo and (tech_name == "factory-recursion-t1" or tech_name == "factory-recursion-t2")
      if not owned_by_factorissimo and prototypes.technology[tech_name].enabled then
        tech.enabled = true
      end
    end
  end
end
