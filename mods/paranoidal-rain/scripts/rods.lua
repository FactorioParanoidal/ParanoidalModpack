-- Lightning attractors (rods) of other mods: the connection point, no rods of our own yet.
-- A mod registers its entity at the data stage in mod-data "paranoidal-rain-attractors" (see README.md):
--   data.raw["mod-data"]["paranoidal-rain-attractors"].data.attractors["my-rod"] = {
--     range = 12,         -- tiles: strikes whose point is this close go to the rod
--     priority = 1000,    -- the best rod wins: priority - 2 per tile of distance
--     mode = "absorb",    -- "attract": takes the hit, gets self_damage, a short discharge goes on from it;
--                         -- "absorb": the strike is put out completely (no damage, no discharge, no fire)
--     self_damage = 0,    -- share of max health the rod loses per strike
--     energy_share = 0,   -- share of the strike energy (STRIKE_ENERGY) put into the rod's electric buffer
--   }
-- Planned tiers of the build: 1 attract + self_damage, 2 absorb, 3 absorb + energy_share, 4 larger range and share.
-- data-final-fixes.lua checks and normalizes the entries into mod-data "paranoidal-rain".attractors.
-- Runtime: the surface's spatial index owns the live positions, including unannounced moves and clones.
local R = require("scripts.registry")

local M = {}
R.rods = M

M.STRIKE_ENERGY = 1000000000 -- J; Space Age "lightning" prototype: energy = "1000MJ"

local specs, names, radius
local function load_specs()
  if specs then return end
  local proto = prototypes.mod_data["paranoidal-rain"]
  specs = proto and proto.data.attractors or {}
  names, radius = {}, 0
  for name, spec in pairs(specs) do
    if prototypes.entity[name] then
      names[#names + 1] = name
      radius = math.max(radius, spec.range)
    end
  end
  table.sort(names)
end

function M.find(surface, position)
  load_specs()
  if radius == 0 then return nil end
  local rods = surface.find_entities_filtered { position = position, radius = radius, name = names }
  local best, best_score
  for _, rod in ipairs(rods) do
    local spec, p = specs[rod.name], rod.position
    local dx, dy = p.x - position.x, p.y - position.y
    local d2 = dx * dx + dy * dy
    if d2 <= spec.range * spec.range then
      local score = spec.priority - 2 * math.sqrt(d2)
      if not best or score > best_score or (score == best_score and
          (rod.unit_number or math.huge) < (best.unit_number or math.huge)) then
        best, best_score = rod, score
      end
    end
  end
  return best, best and specs[best.name]
end

-- Effects on the rod itself; returns the energy put into it.
function M.hit(rod, spec)
  local energy = 0
  if spec.energy_share > 0 then
    local buffer = rod.electric_buffer_size
    if buffer and buffer > 0 then
      local before = rod.energy
      rod.energy = math.min(buffer, before + M.STRIKE_ENERGY * spec.energy_share)
      energy = rod.energy - before
    end
  end
  if spec.mode == "attract" and spec.self_damage > 0 and rod.valid and rod.health then
    rod.damage(rod.max_health * spec.self_damage, "neutral", "electric")
  end
  return energy
end

return M
