require("remote")

-- Alien packs can be supplied without Bob's Enemies and removed independently of the lab.
local function setup()
  local disco = remote.interfaces.DiscoScience
  if not disco then return end

  if disco.setIngredientColor then
    local function color(name, r, g, b)
      if prototypes.item[name] then
        remote.call("DiscoScience", "setIngredientColor", name, { r = r, g = g, b = b })
      end
    end
    color("bob-advanced-logistic-science-pack", 1.0, 0.2, 0.6)
    color("bob-science-pack-gold", 1.0, 0.3, 0.1)
    color("bob-alien-science-pack", 1.0, 0.4, 1.0)
    color("bob-alien-science-pack-blue", 0.4, 0.6, 1.0)
    color("bob-alien-science-pack-orange", 1.0, 0.6, 0.4)
    color("bob-alien-science-pack-purple", 0.6, 0.4, 1.0)
    color("bob-alien-science-pack-yellow", 1.0, 1.0, 0.4)
    color("bob-alien-science-pack-green", 0.4, 1.0, 0.5)
    color("bob-alien-science-pack-red", 1.0, 0.5, 0.4)
  end

  if disco.setLabScale then
    for _, name in ipairs({ "bob-lab-2", "bob-burner-lab", "bob-lab-alien" }) do
      local lab = prototypes.entity[name]
      if lab and lab.type == "lab" then remote.call("DiscoScience", "setLabScale", name, 1) end
    end
  end
end

script.on_init(setup)
script.on_configuration_changed(setup)
