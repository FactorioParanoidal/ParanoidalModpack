local bio = require("prototypes.buildings.bio-machines")
local fish = bio.socket("angels-bio-refugium-fish", 5, 84.5, 105)
local puffer = bio.socket("angels-bio-refugium-puffer", 4, -60.125, 55.875)
local biter = bio.socket("angels-bio-refugium-biter", 4, -3.5, -49)
local sounds = "__angelsbioprocessinggraphics__/sound/"
local batch = {}

local function graphics(species, width, height, columns, speed, offset)
  local stem = "bio-refugium/bio-refugium-" .. species
  local idle = bio.sheet(stem .. "-off", width, height, 1, nil, offset)
  if species == "fish" then
    idle = {layers = {bio.sheet(stem .. "-shadow", width, height, 1), idle}}
  elseif species == "puffer" then
    idle.animation_speed = 0.5
  end
  local work = bio.sheet(stem, width, height, columns, speed, offset)
  -- The pack converts the original leaves later, after IC has copied the machines.
  -- Biter is a separate standalone final-fixes profile, not an early split.
  if species ~= "biter" and not mods["zzzparanoidal"] then
    work = require("__angelsrefininggraphics__/machine-sheets").refugium_animation(work)
  end
  return {animation = idle, working_visualisations = {{animation = work}}}
end

bio.assembler(batch, {
  name = "angels-bio-refugium-fish", icon = "bio-refugium-fish", subgroup = "alien-a", order = "a",
  group = "angels-bio-refugium", size = 7, extension = 1, speed = 0.75, energy = "150kW", pollution = -35,
  socket = fish, graphics = graphics("fish", 288, 288, 7, 49 / 90), match_activity = false,
  sound = {filename = sounds .. "aquarium.ogg", volume = 0.8},
  ports = {bio.port("input", 1000, 1, 3), bio.port("input", 1000, -1, 3), bio.port("output", 100, 0, -3)},
})
bio.assembler(batch, {
  name = "angels-bio-refugium-puffer", icon = "bio-refugium-puffer", subgroup = "alien-a", order = "d",
  mask = angelsmods.functions.set_building_collision_mask("asm", {"elevated_rail"}),
  group = "angels-bio-refugium", size = 5, extension = 1, speed = 0.75, energy = "150kW", pollution = -30,
  socket = puffer, graphics = graphics("puffer", 224, 256, 6, 36 / 60, -0.5), match_activity = false,
  sound = {{filename = sounds .. "fart_1.ogg", volume = 1}, {filename = sounds .. "fart_2.ogg", volume = 1}},
  ports = {
    bio.port("input", 1000, 0, 2), bio.port("input", 1000, 2, 2), bio.port("input", 1000, -2, 2),
    bio.port("output", 100, 1, -2), bio.port("output", 100, -1, -2),
  },
})
bio.assembler(batch, {
  name = "angels-bio-refugium-biter", icon = "alien-farm", subgroup = "alien-a", order = "e",
  mask = angelsmods.functions.set_building_collision_mask("asm", {"elevated_rail"}),
  group = "angels-bio-refugium", size = 7, speed = 2, energy = "150kW", pollution = -25,
  socket = biter, graphics = graphics("biter", 288, 288, 4, 0.5 * 0.75 / 2), match_activity = false,
  ports = {bio.port("input", 1000, 0, -3), bio.port("input", 1000, 0, 3)},
})

data:extend(batch)
for i = 1, #batch, 2 do angelsmods.functions.allow_bio_productivity(batch[i].name) end
