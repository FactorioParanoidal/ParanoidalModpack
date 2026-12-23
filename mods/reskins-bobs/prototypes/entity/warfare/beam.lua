-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Bob's Mods
-- See LICENSE in the project directory for license information.

if not (reskins.bobs and reskins.bobs.triggers.warfare.entities and mods.boblibrary) then return end

local beams = require("__boblibrary__/laser-beams")
local root = "__reskins-bobs__/graphics/entity/warfare/beam/"
local colours = {
  glass = "#4F4F4F", ruby = "#800223", emerald = "#0D802A", sapphire = "#023B80",
  topaz = "#80590D", amethyst = "#1E0D80", diamond = "#F9F9F9",
}
local function apply(name, lens)
  local beam = data.raw.beam and data.raw.beam[name]
  if not (beam and colours[lens]) then return end
  -- A skin changes the art, never the damage, sound or lens assignment.
  beam.graphics_set = beams.graphics({
    color = root .. lens .. "/" .. lens .. "-", light = root .. "base/",
    glow = util.color(colours[lens]), flags = beam_non_light_flags,
  })
end
beams.each(false, apply)
beams.each(true, apply)
