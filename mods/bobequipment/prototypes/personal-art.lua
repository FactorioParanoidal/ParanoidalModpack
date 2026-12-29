-- Only paths are shared. Each item, equipment and technology owns its
-- sprite, icon layers and placement data.
local icons = "__bobequipment__/graphics/icons/"
local technology = icons .. "technology/"
local equipment = "__bobequipment__/graphics/equipment/"
local art = {}
function art.shield(tier) return equipment .. "energy-shield-mk" .. tier .. "-equipment.png" end
function art.shield_tech(tier) return technology .. "energy-shield-mk" .. tier .. "-equipment.png" end
local function battery(tier)
  return tier == 1 and "battery-equipment.png" or "battery-mk" .. tier .. "-equipment.png"
end
function art.battery(tier) return equipment .. battery(tier) end
function art.battery_icon(tier) return technology .. battery(tier) end
function art.reactor(tier) return icons .. "fission-reactor-equipment-" .. tier .. ".png" end
function art.reactor_tech(tier) return technology .. "fission-reactor-equipment-" .. tier .. ".png" end
function art.solar(tier) return icons .. "solar-panel-equipment-" .. tier .. ".png" end
function art.laser(tier)
  if tier == 2 then return "__base__/graphics/equipment/personal-laser-defense-equipment.png" end
  return technology .. "personal-laser-defense-equipment-" .. tier .. ".png"
end
return art
