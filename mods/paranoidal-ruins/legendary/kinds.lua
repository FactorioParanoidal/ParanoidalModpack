-- Registry of legendary ruin kinds. Order = order in the journal and the README.
local NAMES = {
  -- trials: beaten by skill with early gear; rewards help from the start
  "labyrinth", "minesweeper", "pyramid", "searchlight", "dune", "gates", "crypt", "mirrors", "frozen",
  "bazaar", "forge",
  -- citadels: need green-science weapons; rewards for the green-science era
  "colosseum", "hive", "director", "reactor", "oilfield", "quarantine", "hammer", "mothership",
  "observatory", "yggdrasil", "cemetery",
  -- Shift Recorder 25:00. Append rather than renumber the original collection.
  "orrery", "loom", "fold", "abyss", "flock",
  "stormwire", "breath", "terminus", "sunwell", "titan",
}

local list, by_name = {}, {}
for _, name in ipairs(NAMES) do
  local kind = require("legendary.kinds." .. name)
  assert(kind.name == name, "имя типа legendary не совпадает: " .. name)
  assert(kind.size % 32 == 0, "размер типа legendary должен быть кратен 32: " .. name)
  list[#list + 1] = kind
  by_name[name] = kind
end

-- A queued or built world site never changes its rules on load. The separate
-- hall can have different mechanisms, with the same collection and relic IDs.
local halls = {
  frozen = require("legendary.halls.echo"),
  oilfield = require("legendary.halls.oilfield"),
  director = require("legendary.halls.director"),
}
for name, hall in pairs(halls) do
  local kind = by_name[name]
  hall.name, hall.tier, hall.size, hall.relic = kind.name, kind.tier, kind.size, kind.relic
  hall.requires_enemy_bases, hall.fauna_free_guardian = kind.requires_enemy_bases, kind.fauna_free_guardian
end

local function for_site(site)
  return (site.parent or site.portal) and halls[site.kind] or by_name[site.kind]
end

return { list = list, by_name = by_name, for_site = for_site }
