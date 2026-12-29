local shared = require("nane.shared")

local look = settings.startup[shared.settings.look].value
local Art = require("yard-art")
local gui = shared.mod .. "/graphics/gui/"
local entity = shared.mod .. "/graphics/entity/nan-e/"

local list = {}
-- Her portrait in the window, a face per emotion (both looks).
for _, emotion in pairs(shared.emotions) do
  list[#list + 1] =
  {
    type = "sprite",
    name = shared.sprite.portrait .. emotion,
    filename = Art.terminal and Art.display .. "portrait-" .. emotion .. ".png" or gui .. "portrait-" .. look .. "-" .. emotion .. ".png",
    size = 256,
    scale = 0.5,
    flags = {"gui-icon"},
    priority = "medium"
  }
end

-- Only the glass is overdrawn. This union crop is common to all expressions;
-- the counter-rotated display has one anchor in all 128 frames.
if Art.terminal then
  for _, emotion in pairs(shared.emotions) do
    list[#list + 1] =
    {
      type = "sprite",
      name = shared.sprite.face .. emotion,
      filename = Art.display .. "face-" .. emotion .. ".png",
      width = 40,
      height = 28,
      scale = 0.5,
      shift = {0, -38/64},
      flags = {"no-crop"}
    }
  end
end

-- The umbrella she holds over herself in the rain (paranoidal-rain).
list[#list + 1] =
{
  type = "sprite",
  name = shared.sprite.umbrella,
  filename = Art.terminal and Art.icon("umbrella") or entity .. "umbrella.png",
  size = 64,
  scale = 0.5
}

data:extend(list)
