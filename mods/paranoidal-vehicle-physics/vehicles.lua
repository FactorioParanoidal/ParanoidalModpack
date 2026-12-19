-- The runtime and prototype stages must agree about who owns the stop effect.
local excluded = {
  ["raven2-1"] = true, ["raven2-2"] = true, ["raven2-shadow"] = true,
  ["hcraft-entity"] = true, ["ecraft-entity"] = true, ["mcraft-entity"] = true,
  ["lcraft-entity"] = true, ["hovercraft"] = true, ["electric-hovercraft"] = true,
  ["missile-hovercraft"] = true, ["laser-hovercraft"] = true,
}
local M = {}
function M.tank(name) return name:find("tank", 1, true) ~= nil end
function M.tracked(name) return not excluded[name] end
return M
