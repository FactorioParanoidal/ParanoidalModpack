-- Only stable IDs and tier differences cross stages. Parts, recipes and
-- technologies may be supplied or removed independently before updates.
local robots = {
  {name = "bob-defender-robot", tech = "defender", capsule_size = 1,
    circuit = "electronic-circuit", ammo = "piercing-rounds-magazine"},
  {name = "bob-distractor-robot", tech = "distractor", capsule_size = 3,
    circuit = "advanced-circuit", ammo = "bob-laser-rifle-battery", ammo_tech = "bob-laser-rifle"},
  {name = "bob-destroyer-robot", tech = "destroyer", capsule_size = 5,
    circuit = "processing-unit", ammo = "bob-laser-rifle-battery-emerald", ammo_tech = "bob-laser-rifle-ammo-3"},
  {name = "bob-laser-robot", tech = "bob-laser-robot",
    circuit = "processing-unit", ammo = "bob-laser-rifle-battery-diamond", ammo_tech = "bob-laser-rifle-ammo-6"},
}
for tier, robot in ipairs(robots) do
  local suffix = tier == 1 and "" or "-" .. tier
  robot.brain_sprite = "robot-brain-combat" .. suffix
  robot.brain = "bob-" .. robot.brain_sprite
  robot.tool = "bob-robot-tool-combat" .. suffix
end
return robots
