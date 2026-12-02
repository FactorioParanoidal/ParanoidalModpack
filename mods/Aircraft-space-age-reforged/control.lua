local aircraft = require("shared.aircraft")

script.on_configuration_changed(function()
  -- Prototype defaults do not replace the enabled flag stored on existing forces.
  for _, force in pairs(game.forces) do
    for _, spec in ipairs(aircraft.aircraft) do
      if spec.name ~= "cargo-plane" then
        for _, suffix in ipairs({"", "-carbon-fiber"}) do
          local technology = force.technologies[spec.technology .. suffix]
          if technology then
            technology.enabled = technology.prototype.enabled and not technology.prototype.hidden
          end
        end
      end
    end
  end
end)
