local water = require("water-system")
local util = require("crater-util")

local  circularNoise = util.circularNoise
local  tileNoise = util.tileNoise
local  tileNoiseLimited = util.tileNoiseLimited

-- Noise reads these maps without mutating them. Only normal craters have a
-- fallback tile; catch-up must leave an unmapped tile alone.
local waterMapping, externalNoise = {}, {default = "nuclear-ground"}
for tile, depth in pairs(water.waterDepths) do
  waterMapping[tile] = water.depthsForCrater[depth]
  externalNoise[tile] = waterMapping[tile]
end

-- The crater of a normal detonation in steps over ticks (Paranoidal 9.0.0; True Nukes computed and set every
-- tile of the fireball in the detonation tick, 126 thousand tiles for 15 kt):
--   plan(...)            noise tables and the noise ring around the crater (first tiles to set)
--   rows(plan, y0, y1)   the tiles of the rows y0 <= y < y1 inside the fireball, same rules as before
--   ground_noise(plan)   the water noise ring around the fireball
--   finalize(...)        removable high ground and crater water registration, after all tiles are set
-- The steps keep True Nukes' order of set_tiles calls, so the result is the same crater.
local function plan(position, surface_index, crater_internal_r, crater_external_r, fireball_r)
  local surface = game.surfaces[surface_index]
  local tileTable = {}
  local noiseTables = {}
  if (crater_internal_r<5) then
    noiseTables[1] = {}
    --no extra noise needed
  elseif (crater_internal_r<10) then
    noiseTables[1] = {}
    noiseTables[2] = {}
    circularNoise(noiseTables[2], position, crater_internal_r, 1/2, 3)
    circularNoise(noiseTables[1], position, crater_external_r, 1/2, 3)
  elseif (crater_internal_r<20) then
    noiseTables[1] = {}
    noiseTables[2] = {}
    noiseTables[3] = {}
    noiseTables[4] = {}
    circularNoise(noiseTables[4], position, crater_internal_r/2, 1/2, 3)
    circularNoise(noiseTables[3], position, crater_internal_r, 1/2, 3)
    circularNoise(noiseTables[2], position, crater_internal_r, 1, 3)
    circularNoise(noiseTables[1], position, crater_external_r, 1/2, 3)
  else
    local noiseLevel = 1/2;
    if(crater_internal_r>50)then
      noiseLevel = 1;
    end
    noiseTables[1] = {}
    noiseTables[2] = {}
    noiseTables[3] = {}
    noiseTables[4] = {}
    noiseTables[5] = {}
    noiseTables[6] = {}
    noiseTables[7] = {}
    circularNoise(noiseTables[7], position, crater_internal_r/3, noiseLevel, 3)
    circularNoise(noiseTables[6], position, crater_internal_r*2/3, noiseLevel, 3)
    circularNoise(noiseTables[5], position, crater_internal_r, noiseLevel, 3)
    circularNoise(noiseTables[4], position, crater_internal_r, noiseLevel*2, 3)
    circularNoise(noiseTables[3], position, crater_external_r*1/3+crater_internal_r*2/3, noiseLevel, 3)
    circularNoise(noiseTables[2], position, crater_external_r*2/3+crater_internal_r*1/3, noiseLevel, 3)
    circularNoise(noiseTables[1], position, crater_external_r-1, noiseLevel, 3)
  end
  -- do the noise around the craters
  if (crater_external_r>8) then
    tileNoise(surface, tileTable, position, crater_external_r, 1, externalNoise, 3)
  end
  return {position = position, surface_index = surface_index, crater_internal_r = crater_internal_r,
    crater_external_r = crater_external_r, fireball_r = fireball_r, noiseTables = noiseTables, first = tileTable}
end

local function hit(layer, x, y)
  local column = layer[x]
  return column and column[y] ~= nil
end

local function rows(p, y0, y1)
  local surface = game.surfaces[p.surface_index]
  local position, crater_internal_r, crater_external_r, fireball_r = p.position, p.crater_internal_r, p.crater_external_r, p.fireball_r
  local noiseTables = p.noiseTables
  local tileTable = {}
  local reach = fireball_r + 0.5
  local reachSq = reach*reach
  local innerSq, outerSq = crater_internal_r*crater_internal_r, crater_external_r*crater_external_r
  local halfSq, thirdSq, twoThirdsSq = innerSq/4, innerSq/9, innerSq*4/9
  local rim1 = crater_external_r/3 + crater_internal_r*2/3
  local rim2 = crater_external_r*2/3 + crater_internal_r/3
  local rim1Sq, rim2Sq = rim1*rim1, rim2*rim2
  for _,v in pairs(surface.find_tiles_filtered{area={{position.x-reach-1, y0}, {position.x+reach+1, y1}}}) do
    local pos = v.position
    local x, y = pos.x, pos.y
    -- The fireball checks the tile centre; the crater checks its corner.
    local cx, cy = x+0.5-position.x, y+0.5-position.y
    if cx*cx+cy*cy <= reachSq then
      local name = v.name
      if name ~= "out-of-map" then
        local dx, dy = x-position.x, y-position.y
        local distSq = dx*dx + dy*dy
        if distSq > outerSq and not hit(noiseTables[1], x, y) then
          local tile = waterMapping[name]
          if tile then tileTable[#tileTable+1] = {name=tile, position=pos} end
        else
          local height = water.waterDepths[name] or 0
          if crater_internal_r < 10 then
            if distSq <= innerSq then
              height = math.min(height, -1)
            elseif crater_internal_r >= 5 and not hit(noiseTables[2], x, y) then
              height = height + 1
            end
          elseif crater_internal_r < 20 then
            if distSq <= halfSq then
              height = math.min(height, -2)
            elseif distSq <= innerSq then
              height = math.min(height, hit(noiseTables[4], x, y) and -2 or -1)
            elseif hit(noiseTables[3], x, y) then
              height = math.min(height, -1)
            elseif not hit(noiseTables[2], x, y) then
              height = height + 1
            end
          elseif distSq <= thirdSq then
            height = math.min(height, -3)
          elseif distSq <= twoThirdsSq then
            height = math.min(height, hit(noiseTables[7], x, y) and -3 or -2)
          elseif distSq <= innerSq then
            height = math.min(height, hit(noiseTables[6], x, y) and -2 or -1)
          elseif distSq <= rim1Sq then
            if hit(noiseTables[5], x, y) then
              height = math.min(height, -1)
            elseif not hit(noiseTables[4], x, y) then
              height = height + 1
            end
          elseif distSq <= rim2Sq then
            height = height + (hit(noiseTables[3], x, y) and 1 or 2)
          else
            height = height + (hit(noiseTables[2], x, y) and 2 or 1)
          end
          local tile = height > 1 and "nuclear-high" or water.depthsForCrater[height]
          tileTable[#tileTable+1] = {name=tile, position=pos}
        end
      end
    end
  end
  return tileTable
end

local function ground_noise(p)
  local surface = game.surfaces[p.surface_index]
  local position, fireball_r = p.position, p.fireball_r
  local tileTable = {}
  if (fireball_r>8) then
    local groundNoise = {}
    circularNoise(groundNoise, position, fireball_r, 1, 3)
    for x,xtiles in pairs(groundNoise) do
      for y,_ in pairs(xtiles) do
        local tile = waterMapping[surface.get_tile(x, y).name]
        if tile then tileTable[#tileTable+1] = {name=tile, position={x=x, y=y}} end
      end
    end
  end

  return tileTable
end

local function retired_at(retired, x, y)
  local column = retired and retired[math.floor(x/32)]
  return column and column[math.floor(y/32)]
end

-- A normal job can span a chunk deletion. Filter only those exceptional
-- jobs and keep the original order, including repeated writes to one tile.
local function apply_tiles(surface, tiles, retired)
  if retired then
    local kept = 0
    for i, tile in ipairs(tiles) do
      local p = tile.position
      if not retired_at(retired, p.x or p[1], p.y or p[2]) then
        kept = kept + 1
        if kept ~= i then tiles[kept] = tile end
      end
    end
    for i = #tiles, kept + 1, -1 do tiles[i] = nil end
  end
  if tiles[1] then surface.set_tiles(tiles) end
end

local function finalize(position, surface_index, fireball_r, retired)
  local surface = game.surfaces[surface_index]
  -- Make the high ground removable.
  for _,v in pairs(surface.find_tiles_filtered{position=position, radius=fireball_r+0.5, name="nuclear-high"}) do
    local pos = v.position
    if not retired_at(retired, pos.x, pos.y) then surface.set_hidden_tile(pos, "nuclear-ground") end
  end

  -- setup craters to fill with water
  for xChunkPos = math.floor((position.x-fireball_r*1.1)/8-1),math.floor((position.x+fireball_r*1.1)/8+1) do
    for yChunkPos = math.floor((position.y-fireball_r*1.1)/8-1),math.floor((position.y+fireball_r*1.1)/8+1) do
      if not retired_at(retired, xChunkPos*8, yChunkPos*8) then
        water.seed_fast(surface_index, surface, xChunkPos, yChunkPos)
      end
    end
  end
  -- Slow filling uses full chunks, independently of the 8-tile fast cells.
  for xChunkPos = math.floor((position.x-fireball_r*1.1)/32-1),math.floor((position.x+fireball_r*1.1)/32+1) do
    for yChunkPos = math.floor((position.y-fireball_r*1.1)/32-1),math.floor((position.y+fireball_r*1.1)/32+1) do
      if not retired_at(retired, xChunkPos*32, yChunkPos*32) and
        surface.count_tiles_filtered{area={{xChunkPos*32, yChunkPos*32}, {xChunkPos*32+32, yChunkPos*32+32}}, name=water.craterTypes0, limit=1} ~= 0 then
        water.queue_slow(surface_index, xChunkPos, yChunkPos)
      end
    end
  end
end


-- Huge and catch-up craters use strict rings, not the normal noisy profile.
-- Preserve the original multiplication order at the ring boundaries.
local function ring_profile(inner, outer)
  local innerSq, outerSq = inner*inner, outer*outer
  local thirdSq, twoThirdsSq = innerSq/9, innerSq*4/9
  local depths = water.depthsForCrater
  return function(distSq)
    if distSq < thirdSq then return depths[-3] end
    if distSq < twoThirdsSq then return depths[-2] end
    if distSq < innerSq then return depths[-1] end
    if distSq < outerSq then return depths[1] end
  end
end

-- Legacy positional argument; the caller checks actually-generate-crater.
local function nukeTileChangesHeightAwareHuge(position, _check_craters, surface_index, crater_internal_r, crater_external_r, fireball_r, retired)
  local surface = game.surfaces[surface_index]
  local tileTable = {}
  local function flush()
    apply_tiles(surface, tileTable, retired)
    tileTable = {}
  end

  --fireball boils water...
  for _,v in pairs(surface.find_tiles_filtered{position=position, radius=fireball_r+0.5, name=water.waterTypes}) do
    local tile = waterMapping[v.name]
    if tile then tileTable[#tileTable+1] = {name=tile, position=v.position} end
    if #tileTable >= 1000 then flush() end
  end
  local groundNoise = {}
  circularNoise(groundNoise, position, fireball_r, 1, 3)
  for x,xtiles in pairs(groundNoise) do
    for y,_ in pairs(xtiles) do
      local tile = waterMapping[surface.get_tile(x, y).name]
      if tile then tileTable[#tileTable+1] = {name=tile, position={x=x, y=y}} end
    end
    if #tileTable >= 1000 then flush() end
  end
  -- make the crater
  local tile_at = ring_profile(crater_internal_r, crater_external_r)
  local first, last = math.floor(-crater_external_r+0.5), math.floor(crater_external_r+0.5)
  for x = first, last do
    local xsq = x*x
    for y = first, last do
      local tile = tile_at(xsq + y*y)
      if tile then tileTable[#tileTable+1] = {name=tile, position={position.x+x, position.y+y}} end
      if #tileTable >= 1000 then flush() end
    end
  end
  -- add noise
  tileNoise(game.surfaces[surface_index], tileTable, position, crater_internal_r/3, 1, {default = water.depthsForCrater[-3]}, 3);
  if #tileTable >= 1000 then flush() end
  tileNoise(surface, tileTable, position, crater_internal_r*2/3, 1, {default = water.depthsForCrater[-2]}, 3);
  if #tileTable >= 1000 then flush() end
  tileNoise(surface, tileTable, position, crater_internal_r, 2, {default = water.depthsForCrater[0]}, 3);
  if #tileTable >= 1000 then flush() end
  tileNoise(surface, tileTable, position, crater_internal_r, 1, {default = water.depthsForCrater[-1]}, 3);
  apply_tiles(surface, tileTable, retired)
  -- ensure noise for crater goes on top of lakes
  local tileTable2 = {}
  --noise around the crater
  tileNoise(surface, tileTable2, position, crater_external_r, 1, {default="nuclear-ground"}, 3)

  --high noise around crater
  tileNoise(surface, tileTable2, position, crater_external_r-2, 1, {default="nuclear-high"}, 3)
  apply_tiles(surface, tileTable2, retired)

  finalize(position, surface_index, fireball_r, retired)
end


local function chunk_loaded(surface_index, chunkPosAndArea, chunkLoaderStruct, originPos, x, y, ang1, ang2, ang3, ang4, minR, maxR)
  if(settings.global["destroy-resources-in-crater"].value) then
    -- destroy resources in crater (a bit more to account for the noise on crater edge)
    local craterEdgeSq = (chunkLoaderStruct.crater_external_r*1.1+4)*(chunkLoaderStruct.crater_external_r*1.1+4)
    for _,v in pairs(game.surfaces[surface_index].find_entities_filtered{area = chunkPosAndArea.area, type="resource"}) do
      if(v.valid and (v.position.x-originPos.x)*(v.position.x-originPos.x) + (v.position.y-originPos.y)*(v.position.y-originPos.y)<=craterEdgeSq) then
        v.destroy()
      end
    end
  end
  local startAngle = math.min(ang1, ang2, ang3, ang4)
  local endAngle = math.max(ang1, ang2, ang3, ang4)
  local crater_internal_r = chunkLoaderStruct.crater_internal_r
  local crater_external_r = chunkLoaderStruct.crater_external_r
  local tileTable = {};
  -- The neighbouring chunk owns the next row/column and may not exist yet.
  local tile_at = ring_profile(crater_internal_r, crater_external_r)
  for xoffset = 0, 31 do
    local tx = x + xoffset
    local xdiff = tx - originPos.x
    local xsq = xdiff*xdiff
    for yoffset = 0, 31 do
      local ty = y + yoffset
      local ydiff = ty - originPos.y
      local tile = tile_at(xsq + ydiff*ydiff)
      if tile then tileTable[#tileTable+1] = {name=tile, position={tx, ty}} end
    end
  end
  game.surfaces[surface_index].set_tiles(tileTable)
  tileTable = {};
  -- add noise
  if(minR<crater_internal_r*1.1/3+10 and maxR> crater_internal_r/3-10) then
    tileNoiseLimited(game.surfaces[surface_index], tileTable, originPos, crater_internal_r/3, 1, {default = water.depthsForCrater[-3]}, 3, startAngle, endAngle, minR, maxR, chunkPosAndArea.area);
  end
  if(minR<crater_internal_r*1.1*2/3+10 and maxR> crater_internal_r*2/3-10) then
    tileNoiseLimited(game.surfaces[surface_index], tileTable, originPos, crater_internal_r*2/3, 1, {default = water.depthsForCrater[-2]}, 3, startAngle, endAngle, minR, maxR, chunkPosAndArea.area);
  end
  if(minR<crater_internal_r*1.15+10 and maxR> crater_internal_r-10) then
    tileNoiseLimited(game.surfaces[surface_index], tileTable, originPos, crater_internal_r, 2, {default = water.depthsForCrater[0]}, 3, startAngle, endAngle, minR, maxR, chunkPosAndArea.area);
    tileNoiseLimited(game.surfaces[surface_index], tileTable, originPos, crater_internal_r, 1, {default = water.depthsForCrater[-1]}, 3, startAngle, endAngle, minR, maxR, chunkPosAndArea.area);
  end
  game.surfaces[surface_index].set_tiles(tileTable)
  tileTable={};
  -- ensure noise for crater goes on top of lakes

  --noise around the crater
  if(minR<crater_external_r*1.1+10 and maxR> crater_external_r-10) then
    tileNoiseLimited(game.surfaces[surface_index], tileTable, originPos, crater_external_r, 1, {default = "nuclear-ground"}, 3, startAngle, endAngle, minR, maxR, chunkPosAndArea.area);
  end
  --high noise around crater
  if(minR<crater_external_r*1.1+6 and maxR> crater_external_r-14) then
    tileNoiseLimited(game.surfaces[surface_index], tileTable, originPos, crater_external_r-4, 1, {default = "nuclear-high"}, 3, startAngle, endAngle, minR, maxR, chunkPosAndArea.area);
  end

  game.surfaces[surface_index].set_tiles(tileTable)
  for _,v in pairs(game.surfaces[surface_index].find_tiles_filtered{area=chunkPosAndArea.area, name="nuclear-high"}) do
    game.surfaces[surface_index].set_hidden_tile(v.position, "nuclear-ground")
  end
end

local function chunk_loaded_outer(surface_index, chunkPosAndArea, chunkLoaderStruct, originPos, x, y, ang1, ang2, ang3, ang4, minR, maxR)
  local tiles = game.surfaces[surface_index].find_tiles_filtered{area=chunkPosAndArea.area, name=water.waterTypes};
  if(#tiles ~=0) then
    local startAngle = math.min(ang1, ang2, ang3, ang4)
    local endAngle = math.max(ang1, ang2, ang3, ang4)
    local tileTable = {};

    local fireballSq = chunkLoaderStruct.fireball_r*chunkLoaderStruct.fireball_r;
    for _,v in pairs(tiles) do
      local pos = v.position
      local dx, dy = pos.x-originPos.x, pos.y-originPos.y
      if dx*dx + dy*dy <= fireballSq then
        local tile = waterMapping[v.name]
        if tile then tileTable[#tileTable+1] = {name=tile, position=pos} end
      end
    end
    game.surfaces[surface_index].set_tiles(tileTable)
    if(maxR>chunkLoaderStruct.fireball_r-4) then
      tileTable = {};
      tileNoiseLimited(game.surfaces[surface_index], tileTable, originPos, chunkLoaderStruct.fireball_r, 1, waterMapping, 3, startAngle, endAngle, minR, maxR, chunkPosAndArea.area);
      game.surfaces[surface_index].set_tiles(tileTable)
    end
    return true
  end
  return false
end
return {
  plan = plan,
  rows = rows,
  ground_noise = ground_noise,
  apply_tiles = apply_tiles,
  retired_at = retired_at,
  finalize = finalize,
  nukeTileChangesHeightAwareHuge = nukeTileChangesHeightAwareHuge,
  chunk_loaded = chunk_loaded,
  chunk_loaded_outer = chunk_loaded_outer,
  use_fires = true
}
