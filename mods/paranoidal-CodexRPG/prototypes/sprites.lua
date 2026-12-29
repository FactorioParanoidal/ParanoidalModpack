local skills = require("scripts.skills")
local ICONPATH = "__paranoidal-CodexRPG__/graphics/"

for _, skill in ipairs(skills) do
  data:extend({{
    type = "sprite",
    name = skill.name .. "_sprite",
    filename = ICONPATH .. skill.name .. "_icon.png",
    width = 128,
    height = 128,
    scale = 0.5,
  }})
end
data:extend({
  {
    type = "sprite",
    name = "info11",
    filename = "__paranoidal-CodexRPG__/graphics/LV_Info_icon1.png",
    width = 110,
    height = 110,
    scale = 0.5,
    
  },
})

data:extend({
    {
    type = "sprite",
    name = "charxpmod_space_suit",
    layers = {
      {
        filename = ICONPATH .. "rpg_portrait_bg.png",
        width = 110,
        height = 110,
      },
      {
        filename = ICONPATH .. "rpg_portrait.png",
        width = 110,
        height = 110,
      },
      {
        filename = ICONPATH .. "rpg_portrait_mask.png",
        apply_runtime_tint = true,
        width = 110,
        height = 110,
      },
    }
  },
})
