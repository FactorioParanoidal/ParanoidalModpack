-- Paved floors: every tile that can be mined back up (data-final-fixes.lua puts the others on shared.unpaved).
local shared = require("mo.shared")
local state = require("mo.script.state")

local paving = {}

local paved_tiles
paving.is_paved = function(tile_name)
  if not paved_tiles then
    paved_tiles = {}
    for name, tile in pairs(prototypes.tile) do
      paved_tiles[name] = not tile.collision_mask.layers[shared.unpaved]
    end
  end
  return paved_tiles[tile_name]
end

-- A construction robot can lay hundreds of tiles during one cleaning cycle.
-- Never walk the station list in a tile event. Remember at most 32 recent cells
-- per inhabited surface. A missed hint is fine: the ordinary spiral still runs.
local history, extent = 32, 6
function paving.built(event)
  local index = event.surface_index
  local s = state.s
  if not (s.dock_index and s.dock_index[index] and paving.is_paved(event.tile.name)) then return end
  local tiles = event.tiles
  local samples = math.min(8, #tiles)
  for i = 0, samples-1 do
    local change = tiles[1 + math.floor(i*(#tiles-1) / math.max(1,samples-1))]
    if not paving.is_paved(change.old_tile.name) then
      local pos = change.position
      local x = math.floor(pos.x/extent)*extent
      local y = math.floor(pos.y/extent)*extent
      s.paved = s.paved or {}
      local stream = s.paved[index]
      if not stream then stream = {last=0}; s.paved[index] = stream end
      local tail = stream[stream.last % history]
      if not tail or x~=tail.x or y~=tail.y or event.tick~=tail.tick then
        stream.last = stream.last+1
        stream[stream.last % history] = {x=x, y=y, tick=event.tick}
      end
    end
  end
end

function paving.pending(data, tick, radius)
  local logs = state.s.paved
  local log = logs and logs[data.surface_index]
  if not log or data.seen_floor == log.last then return end
  local first = math.max(log.last-history, data.seen_floor or 0) + 1
  local port = data.port
  for n = first, math.min(first+3,log.last) do
    data.seen_floor = n
    local c = log[n % history]
    if tick-c.tick <= 1800 and (c.x+3-port.x)^2 + (c.y+3-port.y)^2 <= (radius+6)^2 then
      -- One tile of overlap to include work reachable from the new floor.
      return c.x-1, c.y-1, extent+2
    end
  end
end

return paving
