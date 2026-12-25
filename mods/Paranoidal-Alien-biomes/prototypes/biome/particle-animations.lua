-- The seven sheet builders consumed by this fork are supplied by Base 2.1.
-- Keep this module private: data-stage globals are shared between mods.
local base = require("__base__/prototypes/particle-animations")
return {
  dust = base.get_general_dust_particle,
  tiny = base.get_stone_particle_tiny_pictures,
  small = base.get_stone_particle_small_pictures,
  medium = base.get_stone_particle_medium_pictures,
  vegetation = base.get_vegetation_particle_small_medium_pictures,
  leaves = base.get_vegetation_particle_character_pictures,
  splinter = base.get_wooden_splinter_particle_small_pictures,
}
