-- Pressure wave. A sector's rectangle is only a broad phase: the angular and
-- radial intervals below give every point of the annulus exactly one owner.
local cache = require("entity-cache")
local hurt = cache.hurt
local TAU = 2 * math.pi
local MAX_VISITS = 4000

local reduced_types = {
  ["straight-rail"] = true, ["curved-rail-a"] = true, ["curved-rail-b"] = true, ["half-diagonal-rail"] = true,
  ["legacy-straight-rail"] = true, ["legacy-curved-rail"] = true,
  ["elevated-straight-rail"] = true, ["elevated-curved-rail-a"] = true, ["elevated-curved-rail-b"] = true,
  ["elevated-half-diagonal-rail"] = true, ["rail-ramp"] = true, ["rail-support"] = true,
  ["transport-belt"] = true, ["land-mine"] = true
}

local function flags(radius)
  local s = settings.global
  local trees = s["retain-death-statistics-for-trees"].value or (radius < 2000 and s["retain-death-statistics-for-trees-small"].value)
  local other = s["retain-death-statistics"].value or (radius < 2000 and s["retain-death-statistics-small"].value)
  return trees, other
end

local function fire_damage_entity(surface, entity, force, cause)
  if not (entity.valid and entity.surface == surface and entity.destructible and entity.health) then return end
  local kind = entity.type
  if kind == "unit" or kind == "car" or kind == "spider-vehicle" then
    surface.create_entity{name="fire-sticker", position=entity.position, target=entity}
    hurt(entity, 20, force, "fire", cause)
    if entity.valid and entity.surface == surface then hurt(entity, 40, force, "physical", cause) end
    if entity.valid and entity.surface == surface and kind == "car" and entity.prototype.get_max_health(entity.quality) >= 1000 then
      hurt(entity, 80, force, "fire", cause)
    end
  elseif kind ~= "tree" and kind ~= "spider-leg" then
    hurt(entity, 100, force, "fire", cause)
  end
end

local function damage_entity(surface, d2, pos, wave, entity, corpseMap, trees, other)
  local kind = entity.type
  if kind == "spider-leg" or not entity.destructible or not entity.health then return end
  local damage = math.min(wave.pow / d2 * wave.damage_init + wave.blast_min_damage, cache.max_damage)
  if kind == "tree" then
    if wave.fire then surface.create_entity{name="fire-flame-on-tree", target=entity, position=pos} end
    local raw = math.random(math.floor(damage/8), math.floor(damage)) / 2
    local after = cache.after_resistance(entity, "explosion", raw)
    if after <= 0 then return end
    if entity.health <= after then
      if trees then hurt(entity, raw, wave.force, "explosion", wave.cause) else entity.destroy() end
      if not entity.valid then surface.create_entity{name="tree-01-stump", position=pos} end
    else
      entity.health = entity.health - after
      local stage, last = entity.tree_stage_index, entity.tree_stage_index_max
      if stage < last then
        local loss = 1 - entity.health / entity.prototype.get_max_health(entity.quality)
        entity.tree_stage_index = math.min(last, stage + math.ceil(math.max(0, loss) * (last - stage)))
      end
    end
    return
  end
  if reduced_types[kind] then damage = damage / 10
  elseif (kind == "car" or kind == "spider-vehicle") and cache.is_flying(entity) then damage = damage / 2 end
  local raw = math.random(math.floor(damage / 2), math.floor(damage * 2))
  local after = cache.after_resistance(entity, "explosion", raw)
  if not entity.grid and entity.health > after then
    if after > 0 then entity.health = entity.health - after end
  elseif not entity.grid and corpseMap[entity.name] and not other then
    local corpse = corpseMap[entity.name]
    if entity.destroy{raise_destroy=true} then surface.create_entity{name=corpse, position=pos} end
  elseif raw > 0 then
    hurt(entity, raw, wave.force, "explosion", wave.cause)
  end
  if wave.fire then fire_damage_entity(surface, entity, wave.force, wave.cause) end
end

local function sectors(wave)
  if not wave.doItts or wave.r <= 500 then return 8 end
  if wave.r <= 1000 then return 24 end
  if wave.r <= 2000 then return 48 end
  if wave.r <= 4000 then return 96 end
  return 192
end

local function sector(dx, dy, n)
  local angle = math.atan2(dy, dx)
  if angle < 0 then angle = angle + TAU end
  return math.min(n, 1 + math.floor(angle * n / TAU))
end

-- All sector counts are multiples of four, so extrema along either axis
-- are at sector ends. Pad the query for fixed-point rounding at axes.
local function bounds(center, inner, outer, i, n)
  local a, b = TAU * (i - 1) / n, TAU * i / n
  local ax, ay, bx, by = math.cos(a), math.sin(a), math.cos(b), math.sin(b)
  return {
    {center.x + math.min(inner*ax, outer*ax, inner*bx, outer*bx) - 0.5,
     center.y + math.min(inner*ay, outer*ay, inner*by, outer*by) - 0.5},
    {center.x + math.max(inner*ax, outer*ax, inner*bx, outer*bx) + 0.5,
     center.y + math.max(inner*ay, outer*ay, inner*by, outer*by) + 0.5}
  }
end

local function ignite_center(surface, center, radius, x, y)
  for _, tile in pairs(surface.find_tiles_filtered{position=center, radius=radius}) do
    local p = tile.position
    if not x or (p.x >= x and p.x < x+32 and p.y >= y and p.y < y+32) then
      surface.create_entity{name="fire-flame", position=p}
    end
  end
end

local function ignite_tile(surface, p, d2, radius, fire_rad, outer)
  if math.random() >= 0.25 then return end
  if radius <= fire_rad then
    local roll = math.random(0, math.floor(fire_rad))
    surface.create_entity{name=roll*roll > d2 and "fire-flame" or "thermobaric-wave-fire", position=p}
  else
    local roll = math.random(math.floor(fire_rad), math.floor(outer))
    if roll*roll > d2 then surface.create_entity{name="thermobaric-wave-fire", position=p} end
  end
end

local function fire_tiles(surface, area, wave, n, lo, hi)
  local center = wave.pos
  for _, tile in pairs(surface.find_tiles_filtered{area=area}) do
    local p = tile.position
    local dx, dy = p.x - center.x, p.y - center.y
    local d2 = dx*dx + dy*dy
    if d2 > lo and d2 <= hi and sector(dx, dy, n) == wave.itt then
      ignite_tile(surface, p, d2, wave.r, wave.fire_rad, wave.max)
    end
  end
end

local function move_blast(id, wave, visits, corpseMap)
  local surface = game.surfaces[wave.s]
  if not surface or wave.r > wave.max then storage.blastWaves[id] = nil; return true end
  local n = sectors(wave)
  local inner = wave.inner or math.max(0, wave.r - wave.speed)
  local lo, hi = inner * inner, wave.r * wave.r
  local center = wave.pos
  local trees, other = flags(wave.max)
  while wave.itt <= n do
    local area = bounds(center, inner, wave.r, wave.itt, n)
    local entities = cache.find_with_health(surface, area)
    visits = visits + #entities
    for _, entity in pairs(entities) do
      if entity.valid and entity.surface == surface then
        local p = entity.position
        local dx, dy = p.x - center.x, p.y - center.y
        local d2 = dx*dx + dy*dy
        if d2 > lo and d2 <= hi and sector(dx, dy, n) == wave.itt and cache.has_health(entity) then
          damage_entity(surface, d2, p, wave, entity, corpseMap, trees, other)
        end
      end
    end
    if wave.fire then fire_tiles(surface, area, wave, n, lo, hi) end
    wave.itt = wave.itt + 1
    if wave.doItts and visits >= MAX_VISITS and wave.itt <= n then return false end
  end
  -- Exactly one ring per tick at most. Keep the final partial ring, including
  -- a fractional outer radius supplied by quality or the range settings.
  if wave.r >= wave.max then storage.blastWaves[id] = nil; return true end
  wave.inner, wave.r, wave.itt = wave.r, math.min(wave.r + wave.speed, wave.max), 1
  return false
end

-- A freshly generated chunk catches up only to the already swept part of the
-- wave. Unvisited sectors belong to move_blast, even across save/load.
local function chunk_loaded(data, surface_index, center, chunk, x, y, killPlanes, blastSq, force, cause, corpseMap, live)
  local surface = game.surfaces[surface_index]
  local entities = cache.find_with_health(surface, chunk.area)
  local wave = {pow=data.fireball_r^2, damage_init=data.init_blast, blast_min_damage=data.blast_min_damage or 0,
    force=force, cause=cause, fire=data.thermobaric}
  local trees, other = flags(data.blast_max_r)
  local inner = live and (live.inner or math.max(0, live.r - live.speed)) or 0
  local n = live and sectors(live)
  -- The first pressure ring starts one step inside the initial radius.
  -- Thermobaric rounds have no lethal atomic core inside that ring.
  local lo = wave.fire and math.max(0, data.fireball_r - 1)^2 or 0
  local function swept(dx, dy, d2)
    return d2 > lo and d2 <= blastSq and (not live or d2 <= inner*inner or sector(dx, dy, n) < live.itt)
  end
  if wave.fire then ignite_center(surface, center, data.fireball_r, x, y) end
  for _, entity in pairs(entities) do
    if entity.valid and entity.surface == surface and (killPlanes or entity.type ~= "car") then
      local p = entity.position
      local dx, dy = p.x - center.x, p.y - center.y
      local d2 = dx*dx + dy*dy
      if p.x >= x and p.x < x+32 and p.y >= y and p.y < y+32 and swept(dx, dy, d2) and cache.has_health(entity) then
        damage_entity(surface, d2, p, wave, entity, corpseMap, trees, other)
      end
    end
  end
  if wave.fire then
    for _, tile in pairs(surface.find_tiles_filtered{area=chunk.area}) do
      local p = tile.position
      local dx, dy = p.x-center.x, p.y-center.y
      local d2 = dx*dx + dy*dy
      if swept(dx, dy, d2) then
        local ring = data.fireball_r + math.max(0, math.ceil(math.sqrt(d2) - data.fireball_r))
        ignite_tile(surface, p, d2, math.min(ring, data.blast_max_r), data.fire_rad, data.blast_max_r)
      end
    end
  end
  return #entities
end

return {move_blast=move_blast, chunk_loaded=chunk_loaded, ignite_center=ignite_center}
