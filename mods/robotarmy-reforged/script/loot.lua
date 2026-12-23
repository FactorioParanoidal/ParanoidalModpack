-- Optional (startup setting "robotarmy-loot-chest"): squads collect alien artifacts lying around
-- them and teleport them into the force's loot chest.
local config = require("script.config")
local state = require("script.state")

local loot = {}

local FULL_MESSAGE_COOLDOWN = 3600

function loot.collect(squad, fd)
  local chest = fd.loot_chest
  if not (chest and chest.valid) or squad.size <= 0 or not squad.surface.valid then return end
  if chest.force ~= fd.force then
    state.bind_structure(chest)
    return
  end
  local inventory = chest.get_inventory(defines.inventory.chest)
  if not (inventory and inventory.valid) then return end
  local p = squad.pos
  local r = config.ARTIFACT_GRAB_RADIUS
  local items = squad.surface.find_entities_filtered({
    area = {{p.x - r, p.y - r}, {p.x + r, p.y + r}},
    type = "item-entity",
  })
  local full = false
  for _, item in pairs(items) do
    if not chest.valid or chest.force ~= fd.force then break end
    local stack = item.valid and item.stack
    if stack and stack.valid_for_read and stack.name:find("artifact", 1, true) then
      local count = stack.count
      local inserted = inventory.transfer_from_stack(stack)
      if inserted < count then full = true end
      if item.valid and not item.stack.valid_for_read then item.destroy() end
      if full and inventory.is_full() then break end
    end
  end
  if full then
    local now = game.tick
    if not fd.loot_full_tick or now >= fd.loot_full_tick + FULL_MESSAGE_COOLDOWN then
      fd.loot_full_tick = now
      fd.force.print({"robotarmy-message.loot-full"})
    end
  end
end

return loot
