-- Data stage only. Each tier adds its own part to the bill of all earlier
-- components. The same part gates research; energy comes from the live fuel.
return {
  {name = name_fuel1, technology = name_tech_bet, part = "advanced-circuit",
    source = "coal", value = "4MJ", stack = 50},
  {name = name_fuel2, technology = name_tech_fuel2, part = "processing-unit", time = 30,
    source = "solid-fuel", value = "12MJ", stack = 50, acceleration = 1.2, speed = 1.05},
  {name = name_fuel3, technology = name_tech_fuel3, part = "low-density-structure", time = 45,
    source = "rocket-fuel", value = "100MJ", stack = 10, acceleration = 1.8, speed = 1.15},
  {name = name_fuel4, technology = name_tech_fuel4, part = "efficiency-module-3", time = 60, production = true,
    source = "nuclear-fuel", value = "1.21GJ", stack = 1, acceleration = 2.5, speed = 1.15},
}
