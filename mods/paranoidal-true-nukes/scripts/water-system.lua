-- These allow lookups to find tiles of interest in an area.
local waterAndCraterTypes = {"nuclear-deep", "nuclear-crater", "nuclear-shallow", "nuclear-crater-shallow-fill", "nuclear-deep-shallow-fill", "nuclear-deep-fill", "deepwater", "water", "water-shallow", "water-mud"}

local waterTypes = {"water-shallow", "water-mud", "nuclear-crater-shallow-fill", "water", "nuclear-deep-shallow-fill", "nuclear-deep-fill", "deepwater"}


local craterTypes0 = {"nuclear-deep", "nuclear-crater", "nuclear-shallow", "nuclear-crater-shallow-fill", "nuclear-deep-shallow-fill", "nuclear-deep-fill"}
local craterTypes1 = {"nuclear-deep", "nuclear-crater", "nuclear-deep-shallow-fill"}
local craterTypes2 = {"nuclear-deep"}


-- These allow water to be emptied, by getting the depth of the ground beneath the water.
local waterDepths = {}
waterDepths["nuclear-shallow"] = -1
waterDepths["water-shallow"] = -1
waterDepths["water-mud"] = -1
waterDepths["nuclear-crater"] = -2
waterDepths["nuclear-crater-shallow-fill"] = -2
waterDepths["water"] = -2
waterDepths["nuclear-deep"] = -3
waterDepths["nuclear-deep-shallow-fill"] = -3
waterDepths["nuclear-deep-fill"] = -3
waterDepths["deepwater"] = -3
waterDepths["nuclear-high"] = 1
--everything else is treated as 0


-- these are the heights of water given a tile, as far as nearby tiles are concerned
local waterInCraterGoingOutDepths = {}
waterInCraterGoingOutDepths["nuclear-shallow"] = -10
waterInCraterGoingOutDepths["water-shallow"] = 0
waterInCraterGoingOutDepths["water-mud"] = 0
waterInCraterGoingOutDepths["nuclear-crater"] = -10
waterInCraterGoingOutDepths["nuclear-crater-shallow-fill"] = -1
waterInCraterGoingOutDepths["water"] = 0
waterInCraterGoingOutDepths["nuclear-deep"] = -10
waterInCraterGoingOutDepths["nuclear-deep-shallow-fill"] = -2
waterInCraterGoingOutDepths["nuclear-deep-fill"] = -1
waterInCraterGoingOutDepths["deepwater"] = 0

-- these are the waters for different heights, so that we can find the water height in any given area
local waterInCraterGoingOutDepth0Only = {"deepwater", "water", "water-shallow", "water-mud"}
local waterInCraterGoingOutDepth1Only = {"nuclear-crater-shallow-fill", "nuclear-deep-fill"}
local waterInCraterGoingOutDepth2Only = {"nuclear-deep-shallow-fill"}

-- these are the height of water given a tile, for whether that tile will be filled with water
local waterInCraterGoingInDepths = {}
waterInCraterGoingInDepths["nuclear-shallow"] = -1
waterInCraterGoingInDepths["water-shallow"] = 0
waterInCraterGoingInDepths["water-mud"] = 0
waterInCraterGoingInDepths["nuclear-crater"] = -2
waterInCraterGoingInDepths["nuclear-crater-shallow-fill"] = -1
waterInCraterGoingInDepths["water"] = 0
waterInCraterGoingInDepths["nuclear-deep"] = -3
waterInCraterGoingInDepths["nuclear-deep-shallow-fill"] = -2
waterInCraterGoingInDepths["nuclear-deep-fill"] = -1
waterInCraterGoingInDepths["deepwater"] = 0

-- these allow empty crater to be created from a height
local depthsForCrater = {}
depthsForCrater[-3] = "nuclear-deep"
depthsForCrater[-2] = "nuclear-crater"
depthsForCrater[-1] = "nuclear-shallow"
depthsForCrater[0] = "nuclear-ground"
depthsForCrater[1] = "nuclear-high"

-- These allow water to fill craters intelligently
local depthsForCraterWater = {}
depthsForCraterWater[-3] = {}
depthsForCraterWater[-3][-3] = "nuclear-deep"
depthsForCraterWater[-3][-2] = "nuclear-deep-shallow-fill"
depthsForCraterWater[-3][-1] = "nuclear-deep-fill"
depthsForCraterWater[-3][0] = "deepwater"
depthsForCraterWater[-2] = {}
depthsForCraterWater[-2][-2] = "nuclear-crater"
depthsForCraterWater[-2][-1] = "nuclear-crater-shallow-fill"
depthsForCraterWater[-2][0] = "water"
depthsForCraterWater[-1] = {}
depthsForCraterWater[-1][-1] = "nuclear-shallow"
depthsForCraterWater[-1][0] = "water-mud"


-- One slow clock per 32-tile chunk. The queue is its own index, so removal
-- cannot leave a stale key that would block work on regenerated terrain.
local function slow_key(surface, x, y)
  return string.format("%d:%d:%d", surface, x, y)
end

local function slow_queue()
  local queue = storage.cratersSlow
  if not queue then
    queue = {}
    storage.cratersSlow = queue
  elseif type(next(queue)) == "number" then
    -- Older saves and setGlobal snapshots have only numeric keys, possibly sparse.
    -- Convert on first use even without a configuration change. Keep the oldest age.
    local merged = {}
    for _, chunk in pairs(queue) do
      local key = slow_key(chunk.surface, chunk.x, chunk.y)
      local previous = merged[key]
      if not previous or chunk.t > previous.t then merged[key] = chunk end
    end
    storage.cratersSlow = merged
    return merged
  end
  return queue
end

local function queue_slow(surface, x, y)
  local queue = slow_queue()
  local key = slow_key(surface, x, y)
  if not queue[key] then queue[key] = {t = 0, x = x, y = y, surface = surface} end
end

local function retire_surface(surface_index)
  if storage.cratersFast then storage.cratersFast[surface_index] = nil end
  if storage.cratersFastData then storage.cratersFastData[surface_index] = nil end
  for id, chunk in pairs(storage.cratersSlow or {}) do
    if chunk.surface == surface_index then storage.cratersSlow[id] = nil end
  end
end

-- Slow entries use native chunks; fast columns and rows use 8-tile cells.
-- Drop both clocks before a regenerated chunk receives fresh crater work.
local function retire_chunks(surface_index, positions)
  local fast = storage.cratersFast and storage.cratersFast[surface_index]
  local slow = slow_queue()
  if not fast and not next(slow) then return end
  for _, p in ipairs(positions) do
    slow[slow_key(surface_index, p.x, p.y)] = nil
    if fast then
      local data = storage.cratersFastData[surface_index]
      for x = p.x*4, p.x*4+3 do
        local column = fast[x]
        if column then
          for y = p.y*4, p.y*4+3 do column[y] = nil end
          if not next(column) then
            fast[x] = nil
            data.xCount = data.xCount - 1
            if data.xDone[x] then
              data.xDone[x] = nil
              data.xCountSoFar = math.max(0, data.xCountSoFar - 1)
            end
          end
        end
      end
    end
  end
  if fast and not next(fast) then
    storage.cratersFast[surface_index], storage.cratersFastData[surface_index] = nil, nil
  end
end

-- A flood can reach a new column or row. Never insert a new key into the
-- table being traversed by pairs. Existing neighbours still see rising water.
local function raise_water(column, y, height)
  local previous = column[y]
  if not previous or previous < height then column[y] = height end
end

-- A fast cell spans 8 tiles. Only the centre chunk and its four axial
-- neighbours can feed it. Keep negative coordinates floored, skip aliases
-- even when a chunk is absent, and never cache across cells or ticks.
local function water_heights(surface, x, y, tiles)
  local cx, cy = math.floor(x / 4), math.floor(y / 4)
  local generated = {}
  local function probe(a, b)
    local column = generated[a]
    if not column then column = {}; generated[a] = column end
    if column[b] == nil then column[b] = surface.is_chunk_generated({a, b}) end
  end
  probe(cx, cy)
  probe(cx, math.floor((y + 1) / 4))
  probe(cx, math.floor((y - 1) / 4))
  probe(math.floor((x - 1) / 4), cy)
  probe(math.floor((x + 1) / 4), cy)

  local heights = {}
  for _, tile in pairs(tiles) do
    local p = tile.position
    if generated[math.floor(p.x / 32)][math.floor(p.y / 32)] then
      local column = heights[p.x]
      if not column then column = {}; heights[p.x] = column end
      column[p.y] = waterInCraterGoingOutDepths[tile.name]
    end
  end
  return heights
end

local function fastFill(event)
  -- fast crater filling
  if(storage.cratersFast==nil) then
    storage.cratersFast = {}
  end
  if(storage.cratersFastItterationCount == nil) then
    storage.cratersFastItterationCount = 0
  end
  if(storage.cratersFastData == nil) then
    storage.cratersFastData = {}
  end
  storage.cratersFastItterationCount = storage.cratersFastItterationCount + 1
  if(storage.cratersFastItterationCount > 53) then
    storage.cratersFastItterationCount = 1
  end
  for surface,chunks in pairs(storage.cratersFast) do
    local world = game.surfaces[surface]
    if not world then
      storage.cratersFast[surface] = nil
      storage.cratersFastData[surface] = nil
    else
      storage.cratersFastData[surface].synch = storage.cratersFastData[surface].synch+1
      if(storage.cratersFastData[surface].synch == 5) then
        storage.cratersFastData[surface].synch = 1
      end
      if(storage.cratersFastItterationCount == 1) then
        storage.cratersFastData[surface].xCountSoFar = 0
        storage.cratersFastData[surface].xDone = {}
        storage.cratersFastData[surface].xCount = table_size(chunks)
      end
      local new_columns = {}
      for x,xchunks in pairs(chunks) do
        if(storage.cratersFastData[surface].xDone[x]==nil) then  --ignore all the ones we have already done
          if(storage.cratersFastData[surface].xCountSoFar > storage.cratersFastData[surface].xCount*storage.cratersFastItterationCount/53) then
            break;
        end
        storage.cratersFastData[surface].xDone[x] = 1
        storage.cratersFastData[surface].xCountSoFar = storage.cratersFastData[surface].xCountSoFar + 1
        local new_rows = {}
        for y,foundChunkH in pairs(xchunks) do
          local chunkH = foundChunkH
          local synch = storage.cratersFastData[surface].synch
          local types = craterTypes2
          if chunkH >= 0 and synch == 1 then
            types = craterTypes0
          elseif chunkH >= -1 and (synch == 3 or synch == 1) then
            types = craterTypes1
          end
          local left, top = x * 8, y * 8
          local targetTiles = world.find_tiles_filtered{area={{left, top}, {left+8, top+8}}, name=types}
          if #targetTiles > 0 then
            local tileChanges, ghostChanges = {}, {}
            local relevantTiles = world.find_tiles_filtered{area={{left-1, top-1}, {left+9, top+9}}, name=waterTypes}
            local tileH = water_heights(world, x, y, relevantTiles)
            local hasHeightDiff = false
            for _,t in pairs(targetTiles) do
              local p, name = t.position, t.name
              local heightDiff = 0
              local currentH = waterInCraterGoingInDepths[name]
              chunkH = math.max(chunkH, currentH)
              local column, east, west = tileH[p.x], tileH[p.x+1], tileH[p.x-1]
              local h1 = column and column[p.y+1]
              local h2 = column and column[p.y-1]
              local h3 = east and east[p.y]
              local h4 = west and west[p.y]

              if((not (h1 == nil)) and h1>currentH)then
                heightDiff = heightDiff+h1-currentH;
                chunkH = math.max(chunkH, h1)
              end
              if((not (h2 == nil)) and h2>currentH)then
                heightDiff = heightDiff+h2-currentH;
                chunkH = math.max(chunkH, h2)
              end
              if((not (h3 == nil)) and h3>currentH)then
                heightDiff = heightDiff+h3-currentH;
                chunkH = math.max(chunkH, h3)
              end
              if((not (h4 == nil)) and h4>currentH)then
                heightDiff = heightDiff+h4-currentH;
                chunkH = math.max(chunkH, h4)
              end
              if(heightDiff>0) then
                hasHeightDiff = true;
              end
              if(heightDiff>0 and (heightDiff>=3 or math.random()*3<heightDiff))then
                if currentH == waterDepths[name] then
                  for _,f in pairs(world.find_entities_filtered{area={{p.x, p.y}, {p.x+1, p.y+1}}, type="fire"}) do
                    f.destroy()
                  end
                end
                chunkH = math.max(chunkH, currentH+1)
                table.insert(tileChanges, {name=depthsForCraterWater[waterDepths[name]][currentH+1], position=p})
                for _,tileGhost in pairs(world.find_entities_filtered{position={p.x+0.5, p.y+0.5}, name="tile-ghost"}) do
                  table.insert(ghostChanges, {ghost_name=tileGhost.ghost_name, force=tileGhost.force, pos={p.x+0.5, p.y+0.5}})
                end
                local nx = p.x == left and x-1 or p.x == left+7 and x+1
                if nx then
                  local column = chunks[nx] or new_columns[nx]
                  if not column then
                    column = {}
                    new_columns[nx] = column
                    storage.cratersFastData[surface].xCount = storage.cratersFastData[surface].xCount + 1
                  end
                  raise_water(column, y, currentH+1)
                end
                local ny = p.y == top and y-1 or p.y == top+7 and y+1
                if ny then
                  raise_water(xchunks[ny] and xchunks or new_rows, ny, currentH+1)
                end
              end
            end
            world.set_tiles(tileChanges)
            for _,ghost in pairs(ghostChanges) do
              world.create_entity{name="tile-ghost",position=ghost.pos,inner_name=ghost.ghost_name,force=ghost.force}
            end
            xchunks[y] = chunkH; -- just to set the height back to being correct, in case it has changed (e.g. a new, higher water level has been found)
            if storage.cratersFastData[surface].synch == 1 and not hasHeightDiff then
              xchunks[y] = nil
            end
          elseif storage.cratersFastData[surface].synch == 1 then
            xchunks[y] = nil
          end
        end
        for ny, height in pairs(new_rows) do xchunks[ny] = height end
        if next(xchunks) == nil then
          chunks[x] = nil
          storage.cratersFastData[surface].xCount = storage.cratersFastData[surface].xCount - 1
        end
        end
      end
      for nx, column in pairs(new_columns) do chunks[nx] = column end
      if next(chunks) == nil then
        storage.cratersFast[surface] = nil
        storage.cratersFastData[surface] = nil
      end
    end
  end
end

-- New craters seed a cell from terrain. Slow fill only raises an existing
-- level. Both need the same column accounting for the fast sweep.
local function fast_column(surface, x)
  local columns = storage.cratersFast[surface]
  if not columns then
    columns = {}
    storage.cratersFast[surface] = columns
    storage.cratersFastData[surface] = {synch=0, xCount=0, xCountSoFar=0, xDone={}}
  end
  if not columns[x] then
    columns[x] = {}
    local data = storage.cratersFastData[surface]
    data.xCount = data.xCount + 1
  end
  return columns[x]
end

local function contains(surface, area, names)
  return surface.count_tiles_filtered{area=area, name=names, limit=1} ~= 0
end

local function seed_fast(surface_index, surface, x, y)
  local area = {{x*8, y*8}, {x*8+8, y*8+8}}
  if not contains(surface, area, waterTypes) or not contains(surface, area, craterTypes0) then return end
  local height = contains(surface, area, waterInCraterGoingOutDepth0Only) and 0 or -2
  fast_column(surface_index, x)[y] = height
end

-- First matching depth wins. The two water bonuses differ by depth;
-- the third always halves the random upper bound.
local slow_profiles = {
  {tiles=craterTypes2, base=128,  at_zero=8,  at_one=4},
  {tiles=craterTypes1, base=512,  at_zero=32, at_one=16},
  {tiles=craterTypes0, base=2048, at_zero=32, at_one=4},
}

local function slow_target(surface, chunk)
  local x, y = chunk.x*32, chunk.y*32
  local area = {{x, y}, {x+32, y+32}}
  for _, profile in ipairs(slow_profiles) do
    if contains(surface, area, profile.tiles) then
      local prob = profile.base
      if contains(surface, area, waterInCraterGoingOutDepth0Only) then
        prob = prob / profile.at_zero
      elseif contains(surface, area, waterInCraterGoingOutDepth1Only) then
        prob = prob / profile.at_one
      elseif contains(surface, area, waterInCraterGoingOutDepth2Only) then
        prob = prob / 2
      end
      prob = prob - math.floor((chunk.t-30)/3)
      if math.random(1, math.max(prob, 2)) ~= 1 then return nil, true end
      local targets = surface.find_tiles_filtered{area=area, name=profile.tiles}
      return targets[math.random(1, #targets)], true
    end
  end
  return nil, false
end

local function slowFill(event)
  local slow = slow_queue()
  for index,chunk in pairs(slow) do
    chunk.t = chunk.t+1
    if chunk.t > 30 then
      local surface = game.surfaces[chunk.surface]
      local target, keep
      if surface then target, keep = slow_target(surface, chunk) end
      if not keep then slow[index] = nil end
      if target then
        local h = waterInCraterGoingInDepths[target.name]+1
        local pos = target.position;

        -- ensure we preserve ghosts, e.g. landfill
        local tileGhosts = {}
        for _,t in pairs(surface.find_entities_filtered{position = {pos.x+0.5, pos.y+0.5}, name = "tile-ghost"}) do
          table.insert(tileGhosts, {ghost_name = t.ghost_name, force = t.force})
        end
        surface.set_tiles({{name = depthsForCraterWater[waterDepths[target.name]][h], position = pos}})
        for _,t in pairs(tileGhosts) do
          surface.create_entity{name="tile-ghost",position={pos.x+0.5, pos.y+0.5},inner_name=t.ghost_name,force=t.force}
        end
        raise_water(fast_column(chunk.surface, math.floor(pos.x/8)), math.floor(pos.y/8), h)
      end
    end
  end
end

local function check_fill(surface_index, chunkPosAndArea)
  local surface = game.surfaces[surface_index]
  local area = chunkPosAndArea.area
  local interior = {{x=area.left_top.x+1, y=area.left_top.y+1}, {x=area.right_bottom.x-1, y=area.right_bottom.y-1}}
  if not contains(surface, interior, craterTypes0) then return end
  queue_slow(surface_index, chunkPosAndArea.x, chunkPosAndArea.y)
  -- Four 8-tile cells per axis; the next chunk may not be generated yet.
  local x0, y0 = chunkPosAndArea.x*4, chunkPosAndArea.y*4
  for x = x0, x0+3 do
    for y = y0, y0+3 do seed_fast(surface_index, surface, x, y) end
  end
end
return {
  waterAndCraterTypes = waterAndCraterTypes,
  waterTypes = waterTypes,
  craterTypes0 = craterTypes0,
  craterTypes1 = craterTypes1,
  craterTypes2 = craterTypes2,
  waterDepths = waterDepths,
  waterInCraterGoingOutDepths = waterInCraterGoingOutDepths,
  waterInCraterGoingOutDepth0Only = waterInCraterGoingOutDepth0Only,
  waterInCraterGoingOutDepth1Only = waterInCraterGoingOutDepth1Only,
  waterInCraterGoingOutDepth2Only = waterInCraterGoingOutDepth2Only,
  waterInCraterGoingInDepths = waterInCraterGoingInDepths,
  depthsForCrater = depthsForCrater,
  depthsForCraterWater = depthsForCraterWater,
  fastFill = fastFill,
  slowFill = slowFill,
  queue_slow = queue_slow,
  slow_queue = slow_queue,
  seed_fast = seed_fast,
  check_fill = check_fill,
  retire_surface = retire_surface,
  retire_chunks = retire_chunks
}
