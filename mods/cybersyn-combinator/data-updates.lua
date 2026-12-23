local name = require("scripts.constants").ENTITY_NAME

-- A machine family can share a paste list with a furnace or a silo. Do not
-- grant those other entities support by editing their shared array in place.
local function allow_paste(machine)
  local current = machine.additional_pastable_entities or {}
  for _, id in ipairs(current) do if id == name then return end end
  local list = {}
  for i, id in ipairs(current) do list[i] = id end
  list[#list + 1] = name
  machine.additional_pastable_entities = list
end
for _, machine in pairs(data.raw["assembling-machine"]) do allow_paste(machine) end
