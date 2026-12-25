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
    if(not game.surfaces[surface]) then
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
          local tileChanges = {}
          local ghostChanges = {}

          local targetTiles
          local chunkH = foundChunkH

          if(chunkH >= 0 and storage.cratersFastData[surface].synch==1) then
            targetTiles = game.surfaces[surface].find_tiles_filtered{area={{x*8, y*8}, {x*8+8, y*8+8}}, name=craterTypes0}
          elseif(chunkH >= -1 and (storage.cratersFastData[surface].synch == 3 or storage.cratersFastData[surface].synch == 1)) then
            targetTiles = game.surfaces[surface].find_tiles_filtered{area={{x*8, y*8}, {x*8+8, y*8+8}}, name=craterTypes1}
          else
            targetTiles = game.surfaces[surface].find_tiles_filtered{area={{x*8, y*8}, {x*8+8, y*8+8}}, name=craterTypes2}
          end
          if(#targetTiles>0) then
            local relevantTiles = game.surfaces[surface].find_tiles_filtered{area={{x*8-1, y*8-1}, {x*8+9, y*8+9}}, name=waterTypes}

            local tileH = {}
            local existsChunks = {};
            if(existsChunks[math.floor(x/4)] == nil) then
              existsChunks[math.floor(x/4)] = {}
            end
            existsChunks[math.floor(x/4)][math.floor(y/4)] = game.surfaces[surface].is_chunk_generated({math.floor(x/4), math.floor(y/4)});
            existsChunks[math.floor(x/4)][math.floor((y+1)/4)] = game.surfaces[surface].is_chunk_generated({math.floor(x/4), math.floor((y+1)/4)});
            existsChunks[math.floor(x/4)][math.floor((y-1)/4)] = game.surfaces[surface].is_chunk_generated({math.floor(x/4), math.floor((y-1)/4)});

            if(existsChunks[math.floor((x-1)/4)] == nil) then
              existsChunks[math.floor((x-1)/4)] = {}
            end
            existsChunks[math.floor((x-1)/4)][math.floor(y/4)] = game.surfaces[surface].is_chunk_generated({math.floor((x-1)/4), math.floor(y/4)});

            if(existsChunks[math.floor((x+1)/4)] == nil) then
              existsChunks[math.floor((x+1)/4)] = {}
            end
            existsChunks[math.floor((x+1)/4)][math.floor(y/4)] = game.surfaces[surface].is_chunk_generated({math.floor((x+1)/4), math.floor(y/4)});



            for _,t in pairs(relevantTiles) do
              if(tileH[t.position.x] == nil) then
                tileH[t.position.x] = {}
              end
              if(existsChunks[math.floor(t.position.x/32)][math.floor(t.position.y/32)]) then
                tileH[t.position.x][t.position.y] = waterInCraterGoingOutDepths[t.name];
              end
            end
            local hasHeightDiff = false;
            for _,t in pairs(targetTiles) do
              local heightDiff = 0;
              local currentH = waterInCraterGoingInDepths[t.name];
              chunkH = math.max(chunkH, currentH)
              local h1
              local h2
              if(tileH[t.position.x] ~=nil) then
                h1 = tileH[t.position.x][t.position.y+1];
                h2 = tileH[t.position.x][t.position.y-1];
              end

              local h3
              if(tileH[t.position.x+1] ~=nil) then
                h3 = tileH[t.position.x+1][t.position.y];
              end
              local h4
              if(tileH[t.position.x-1] ~=nil) then
                h4 = tileH[t.position.x-1][t.position.y];
              end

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
                if(currentH == waterDepths[t.name]) then
                  for _,f in pairs(game.surfaces[surface].find_entities_filtered{area={{t.position.x, t.position.y}, {t.position.x+1, t.position.y+1}}, type="fire"}) do
                    f.destroy();
                  end
                end
                chunkH = math.max(chunkH, currentH+1)
                table.insert(tileChanges, {name=depthsForCraterWater[waterDepths[t.name]][currentH+1], position = t.position})
                for _,tileGhost in pairs(game.surfaces[surface].find_entities_filtered{position = {t.position.x+0.5, t.position.y+0.5}, name = "tile-ghost"}) do
                  table.insert(ghostChanges, {ghost_name = tileGhost.ghost_name, force = tileGhost.force, pos = {t.position.x+0.5, t.position.y+0.5}})
                end
                local nx = t.position.x == x*8 and x-1 or t.position.x == x*8+7 and x+1
                if nx then
                  local column = chunks[nx] or new_columns[nx]
                  if not column then
                    column = {}
                    new_columns[nx] = column
                    storage.cratersFastData[surface].xCount = storage.cratersFastData[surface].xCount + 1
                  end
                  raise_water(column, y, currentH+1)
                end
                local ny = t.position.y == y*8 and y-1 or t.position.y == y*8+7 and y+1
                if ny then
                  raise_water(xchunks[ny] and xchunks or new_rows, ny, currentH+1)
                end
              end
            end
            game.surfaces[surface].set_tiles(tileChanges)
            for _,ghost in pairs(ghostChanges) do
              game.surfaces[surface].create_entity{name="tile-ghost",position=ghost.pos,inner_name=ghost.ghost_name,force=ghost.force}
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
local function slowFill(event)
  local slow = slow_queue()
  for index,chunk in pairs(slow) do
    chunk.t = chunk.t+1;
    if(chunk.t>30) then
      local target = nil
      if not game.surfaces[chunk.surface] then
        slow[index] = nil
      elseif (not (game.surfaces[chunk.surface].count_tiles_filtered{area={{chunk.x*32, chunk.y*32}, {chunk.x*32+32, chunk.y*32+32}}, name = craterTypes2, limit = 1} == 0)) then
        local prob = 128;
        if(not (game.surfaces[chunk.surface].count_tiles_filtered{area={{chunk.x*32, chunk.y*32}, {chunk.x*32+32, chunk.y*32+32}}, name = waterInCraterGoingOutDepth0Only, limit = 1} == 0)) then
          prob = prob/8
        elseif(not (game.surfaces[chunk.surface].count_tiles_filtered{area={{chunk.x*32, chunk.y*32}, {chunk.x*32+32, chunk.y*32+32}}, name = waterInCraterGoingOutDepth1Only, limit = 1} == 0)) then
          prob = prob/4
        elseif(not (game.surfaces[chunk.surface].count_tiles_filtered{area={{chunk.x*32, chunk.y*32}, {chunk.x*32+32, chunk.y*32+32}}, name = waterInCraterGoingOutDepth2Only, limit = 1} == 0)) then
          prob = prob/2
        end
        prob = prob - math.floor((chunk.t-30)/3)
        if(math.random(1, math.max(prob,2)) == 1) then
          local targets = game.surfaces[chunk.surface].find_tiles_filtered{area={{chunk.x*32, chunk.y*32}, {chunk.x*32+32, chunk.y*32+32}}, name = craterTypes2}
          target = targets[math.random(1, #targets)]
        end
      elseif (not (game.surfaces[chunk.surface].count_tiles_filtered{area={{chunk.x*32, chunk.y*32}, {chunk.x*32+32, chunk.y*32+32}}, name = craterTypes1, limit = 1} == 0)) then
        local prob = 512;
        if(not (game.surfaces[chunk.surface].count_tiles_filtered{area={{chunk.x*32, chunk.y*32}, {chunk.x*32+32, chunk.y*32+32}}, name = waterInCraterGoingOutDepth0Only, limit = 1} == 0)) then
          prob = prob/32
        elseif(not (game.surfaces[chunk.surface].count_tiles_filtered{area={{chunk.x*32, chunk.y*32}, {chunk.x*32+32, chunk.y*32+32}}, name = waterInCraterGoingOutDepth1Only, limit = 1} == 0)) then
          prob = prob/16
        elseif(not (game.surfaces[chunk.surface].count_tiles_filtered{area={{chunk.x*32, chunk.y*32}, {chunk.x*32+32, chunk.y*32+32}}, name = waterInCraterGoingOutDepth2Only, limit = 1} == 0)) then
          prob = prob/2
        end
        prob = prob - math.floor((chunk.t-30)/3)
        if(math.random(1, math.max(prob,2)) == 1) then
          local targets = game.surfaces[chunk.surface].find_tiles_filtered{area={{chunk.x*32, chunk.y*32}, {chunk.x*32+32, chunk.y*32+32}}, name = craterTypes1}
          target = targets[math.random(1, #targets)]
        end
      elseif (not (game.surfaces[chunk.surface].count_tiles_filtered{area={{chunk.x*32, chunk.y*32}, {chunk.x*32+32, chunk.y*32+32}}, name = craterTypes0, limit = 1} == 0)) then
        local prob = 2048;
        if(not (game.surfaces[chunk.surface].count_tiles_filtered{area={{chunk.x*32, chunk.y*32}, {chunk.x*32+32, chunk.y*32+32}}, name = waterInCraterGoingOutDepth0Only, limit = 1} == 0)) then
          prob = prob/32
        elseif(not (game.surfaces[chunk.surface].count_tiles_filtered{area={{chunk.x*32, chunk.y*32}, {chunk.x*32+32, chunk.y*32+32}}, name = waterInCraterGoingOutDepth1Only, limit = 1} == 0)) then
          prob = prob/4
        elseif(not (game.surfaces[chunk.surface].count_tiles_filtered{area={{chunk.x*32, chunk.y*32}, {chunk.x*32+32, chunk.y*32+32}}, name = waterInCraterGoingOutDepth2Only, limit = 1} == 0)) then
          prob = prob/2
        end
        prob = prob - math.floor((chunk.t-30)/3)
        if math.random(1, math.max(prob,2)) == 1 then
          local targets = game.surfaces[chunk.surface].find_tiles_filtered{area={{chunk.x*32, chunk.y*32}, {chunk.x*32+32, chunk.y*32+32}}, name = craterTypes0}
          target = targets[math.random(1, #targets)]
        end
      else
        slow[index] = nil
      end
      if not (target==nil) then
        local h = waterInCraterGoingInDepths[target.name]+1
        local pos = target.position;

        -- ensure we preserve ghosts, e.g. landfill
        local tileGhosts = {}
        for _,t in pairs(game.surfaces[chunk.surface].find_entities_filtered{position = {pos.x+0.5, pos.y+0.5}, name = "tile-ghost"}) do
          table.insert(tileGhosts, {ghost_name = t.ghost_name, force = t.force})
        end
        game.surfaces[chunk.surface].set_tiles({{name = depthsForCraterWater[waterDepths[target.name]][h], position = pos}});
        for _,t in pairs(tileGhosts) do
          game.surfaces[chunk.surface].create_entity{name="tile-ghost",position={pos.x+0.5, pos.y+0.5},inner_name=t.ghost_name,force=t.force}
        end

        if(storage.cratersFast[chunk.surface]==nil)then
          storage.cratersFast[chunk.surface] = {}
          storage.cratersFastData[chunk.surface] = {synch = 0, xCount = 0, xCountSoFar = 0, xDone = {}}
        end
        local xChunkPos = math.floor(pos.x/8)
        if(storage.cratersFast[chunk.surface][xChunkPos]==nil)then
          storage.cratersFast[chunk.surface][xChunkPos] = {}
          storage.cratersFastData[chunk.surface].xCount = storage.cratersFastData[chunk.surface].xCount + 1
        end
        if(storage.cratersFast[chunk.surface][xChunkPos][math.floor((pos.y)/8)] == nil) then
          storage.cratersFast[chunk.surface][xChunkPos][math.floor((pos.y)/8)] = h
        else
          storage.cratersFast[chunk.surface][xChunkPos][math.floor((pos.y)/8)] = math.max(storage.cratersFast[chunk.surface][xChunkPos][math.floor((pos.y)/8)], h)
        end
      end
    end
  end
end

local function check_fill(surface_index, chunkPosAndArea, x, y)
  if (not (game.surfaces[surface_index].count_tiles_filtered{
    area={{x=chunkPosAndArea.area.left_top.x+1, y=chunkPosAndArea.area.left_top.y+1},{x=chunkPosAndArea.area.right_bottom.x-1, y=chunkPosAndArea.area.right_bottom.y-1}}, name = craterTypes0, limit = 1
  } == 0)) then
    queue_slow(surface_index, chunkPosAndArea.x, chunkPosAndArea.y)
    for xChunkPos = 0,3 do -- the four 8-tile blocks of the chunk (0,4 reached into the next chunk)
      for yChunkPos = 0,3 do
        if (not (game.surfaces[surface_index].count_tiles_filtered{area={{x+xChunkPos*8, y+yChunkPos*8}, {x+xChunkPos*8+8, y+yChunkPos*8+8}}, name = waterTypes, limit = 1} == 0)) and
          (not (game.surfaces[surface_index].count_tiles_filtered{area={{x+xChunkPos*8, y+yChunkPos*8}, {x+xChunkPos*8+8, y+yChunkPos*8+8}}, name = craterTypes0, limit = 1} == 0)) then
          local height = -2;
          if (not (game.surfaces[surface_index].count_tiles_filtered{area={{x+xChunkPos*8, y+yChunkPos*8}, {x+xChunkPos*8+8, y+yChunkPos*8+8}}, name = waterInCraterGoingOutDepth0Only, limit = 1} == 0)) then
            height = 0;
          end
          -- have both water and crater
          if(storage.cratersFast[surface_index]==nil)then
            storage.cratersFast[surface_index] = {}
            storage.cratersFastData[surface_index] = {synch = 0, xCount = 0, xCountSoFar = 0, xDone = {}}
          end
          if(storage.cratersFast[surface_index][chunkPosAndArea.x*4+xChunkPos]==nil)then
            storage.cratersFast[surface_index][chunkPosAndArea.x*4+xChunkPos] = {}
            storage.cratersFastData[surface_index].xCount = storage.cratersFastData[surface_index].xCount + 1
          end
          storage.cratersFast[surface_index][chunkPosAndArea.x*4+xChunkPos][chunkPosAndArea.y*4+yChunkPos] = height
        end
      end
    end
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
  check_fill = check_fill,
  retire_surface = retire_surface,
  retire_chunks = retire_chunks
}
