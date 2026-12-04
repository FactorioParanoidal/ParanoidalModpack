-- Blueprint Sandboxes has both lab surfaces and temporary forces. The camera is not the engineer.
local M = {}
local active = script.active_mods["blueprint-sandboxes"] ~= nil
local force_prefix, surface_prefix = "bpsb-sb-", "bpsb-lab-"

function M.force_name(name)
  return active and name and name:sub(1, #force_prefix) == force_prefix
end

function M.force(force)
  return active and force and force.valid and M.force_name(force.name)
end

function M.surface(surface)
  return active and surface and surface.valid and surface.name:sub(1, #surface_prefix) == surface_prefix
end

function M.entity(entity)
  return active and entity and entity.valid and (M.surface(entity.surface) or M.force(entity.force))
end

function M.player(player)
  return active and (M.force(player.force) or M.surface(player.physical_surface))
end

local function lab_body(entity)
  return entity and entity.valid and M.surface(entity.surface)
end

function M.lab_body(data)
  return data and (data.lab_body or lab_body(data.unit) or lab_body(data.husk))
end

function M.allowed(player, data)
  return not (M.player(player) or M.lab_body(data)
    or data and (M.entity(data.unit) or M.entity(data.husk)))
end

function M.character(player)
  local char = player.character
  if char and char.valid and not M.player(player) and not M.entity(char) then return char end
end

return M
