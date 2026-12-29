-- The same ammunition families are registered in weapon order, then
-- revisited in alien pack order. HE and AP have different names per weapon.
local families = {
  blue = {bullet = "ap", shell = "ap", rocket = "piercing", shells_gate = "bob-titanium-processing"},
  orange = {bullet = "electric", shell = "electric", rocket = "electric"},
  purple = {bullet = "acid", shell = "acid", rocket = "acid", rocket_gate = "bob-nitrogen-processing"},
  yellow = {bullet = "he", shell = "explosive", rocket = "explosive", shells_gate = "explosives",
    artillery = "bob-explosive-artillery-shells"},
  green = {bullet = "poison", shell = "poison", rocket = "poison", artillery = "bob-poison-artillery-shells"},
  red = {bullet = "flame", shell = "flame", rocket = "flame", shells_gate = "flammables",
    artillery = "bob-fire-artillery-shells"},
  plasma = {bullet = "plasma", shell = "plasma", rocket = "plasma"},
}
for color, row in pairs(families) do
  row.color = color
  row[1] = "bob-" .. row.bullet .. "-bullets"
  row[2] = "bob-shotgun-" .. row.shell .. "-shells"
  row[3] = "bob-" .. row.rocket .. "-rocket"
end
families.basic = {"bob-bullets", "bob-shotgun-shells", "bob-rocket"}
return families
