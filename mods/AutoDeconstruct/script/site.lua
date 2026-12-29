-- Shared boundaries for drill and auxiliary orders. The initiating force is
-- never inferred from a chest, belt, beacon or inserter found during cleanup.
local util = require("util")
local pipeutil = require("script.pipeutil")
local belts = require("script.beltutil").belt_type_check
local site = {}
local blacklist = prototypes.mod_data["autodeconstruct-blacklist"].data.surfaces
local outputs = {"mining-drill", "inserter", "assembling-machine", "furnace", "loader", "loader-1x1"}
local containers = {container=true, ["logistic-container"]=true, ["linked-container"]=true}
local loaders = {loader=true, ["loader-1x1"]=true}
site.containers = containers

function site.allowed(surface)
  local name = surface.name
  for _, pattern in pairs(blacklist) do if name:match(pattern) then return false end end
  return true
end

function site.owned(entity, job)
  return not job.cancelled and entity and entity.valid and job.force and job.force.valid and job.surface and job.surface.valid
    and entity.force == job.force and entity.surface == job.surface
end

-- Jobs and destruction notifications use the same physical identity checks.
function site.snapshot(drill)
  return {drill=drill, unit=drill.unit_number, force=drill.force, surface=drill.surface,
    position=drill.position, direction=drill.direction}
end

function site.valid_drill(job)
  local drill = job.drill
  if not site.owned(drill, job) or drill.type ~= "mining-drill" then return false end
  local p = drill.position
  return p.x == job.position.x and p.y == job.position.y and drill.direction == job.direction
end

-- A mined source can leave a valid follow-up order. A surviving source
-- must still own its mark at the original position and orientation.
function site.accepted(job)
  if job.cancelled or not (job.force and job.force.valid and job.surface and job.surface.valid) then return false end
  local drill = job.drill or job.source
  if not drill or not drill.valid then return true end
  if not site.owned(drill, job) or not drill.to_be_deconstructed() then return false end
  local position = job.source_position or job.position
  if not position then return true end
  local p = drill.position
  return p.x == position.x and p.y == position.y and drill.direction == (job.source_direction or job.direction)
end

function site.removable(entity, job)
  return site.owned(entity, job) and entity.minable and not storage.blacklist[entity.name]
    and entity.prototype.selectable_in_game and not entity.has_flag("not-deconstructable")
    and not entity.to_be_deconstructed()
end

local function kind(entity)
  local t = entity.type
  return t == "entity-ghost" and entity.ghost_type or t
end

local function area_around(entity)
  local box, radius = entity.bounding_box, storage.target_radius * 0.5
  return {{box.left_top.x-radius, box.left_top.y-radius}, {box.right_bottom.x+radius, box.right_bottom.y+radius}}
end

-- Prefer a real engine target. When no target has been acquired yet, inspect
-- all occupants: the first result might be an item on the ground or a ghost.
local function drop_target(source, expected)
  local t = kind(source)
  if loaders[t] then
    if source.loader_type ~= "input" then return end
    local chest = source.loader_container
    if chest and chest.valid then return chest end
    local proto = source.type == "entity-ghost" and source.ghost_prototype or source.prototype
    local pos = util.moveposition(source.position, source.direction, 0.5 * math.floor(proto.radius * 4))
    for _, candidate in pairs(source.surface.find_entities_filtered{position=pos, type=expected and expected.type}) do
      if candidate == expected or (not expected and containers[kind(candidate)]) then return candidate end
    end
    return
  end
  local direct = source.drop_target
  if direct and direct.valid then return direct end
  if t == "assembling-machine" or t == "furnace" then
    local proto = source.type == "entity-ghost" and source.ghost_prototype or source.prototype
    if not proto.vector_to_place_result then return end
  end
  local target
  for _, candidate in pairs(source.surface.find_entities_filtered{position=source.drop_position, type=expected and expected.type}) do
    if expected then
      if candidate == expected then return expected end
    elseif candidate ~= source then
      local candidate_type = candidate.type
      if containers[candidate_type] or belts[candidate_type] then
        if target then return end -- an ambiguous overlap must not select somebody else's output
        target = candidate
      end
    end
  end
  return target
end
site.drop_target = drop_target

local function incoming(entity, sources)
  for _, source in pairs(sources) do
    if source.valid and source ~= entity and drop_target(source, entity) == entity then return true end
  end
  return false
end

function site.has_source(entity)
  -- An output loader can feed from a chest, a train or a future ghost.
  if loaders[entity.type] and entity.loader_type == "output" then return true end
  local surface, area = entity.surface, area_around(entity)
  return incoming(entity, surface.find_entities_filtered{area=area, type=outputs, to_be_deconstructed=false})
    or incoming(entity, surface.find_entities_filtered{area=area, ghost_type=outputs, to_be_deconstructed=false})
end

function site.has_extractor(entity)
  for _, arm in pairs(entity.surface.find_entities_filtered{area=area_around(entity), type="inserter", to_be_deconstructed=false}) do
    if arm.valid and arm.pickup_target == entity then return true end
  end
  return false
end

local function unshared(surface, entity, x, y)
  local occupants = surface.find_entities_filtered{area={{x+0.001,y+0.001},{x+0.999,y+0.999}}}
  for _, other in pairs(occupants) do
    if other ~= entity and other.valid and other.type ~= "resource" and other.type ~= "item-entity"
        and other.type ~= "corpse" then return false end
  end
  return true
end

function site.tiles(entity, job, plan)
  if not settings.global["autodeconstruct-remove-tiles"].value or not site.owned(entity, job) then return end
  local box, surface = entity.bounding_box, job.surface
  if plan and pipeutil.plan_uses_area(plan, box) then return end
  -- A forced area deconstruction is not a tile-only operation. Mark individual
  -- paved cells, never neighbouring buildings, resource tiles or planned work.
  for y = math.ceil(box.left_top.y - 0.5), math.floor(box.right_bottom.y - 0.5) do
    for x = math.ceil(box.left_top.x - 0.5), math.floor(box.right_bottom.x - 0.5) do
      if not site.accepted(job) or not site.owned(entity, job) or not entity.to_be_deconstructed() then return end
      local tile = surface.get_tile(x, y)
      if tile.valid and tile.prototype.items_to_place_this and tile.prototype.mineable_properties.minable
          and not tile.to_be_deconstructed() and not tile.has_tile_ghost() and unshared(surface, entity, x, y) then
        tile.order_deconstruction(job.force)
      end
    end
  end
end

function site.mark(entity, job, plan)
  if not site.removable(entity, job) or not entity.order_deconstruction(job.force) then return false end
  if not site.accepted(job) then return false end
  if not entity.valid then return true end
  if not site.owned(entity, job) or not entity.to_be_deconstructed() then return false end
  site.tiles(entity, job, plan)
  return not entity.valid or (site.owned(entity, job) and entity.to_be_deconstructed())
end

function site.remove_feeders(drill, job, plan)
  for _, arm in pairs(job.surface.find_entities_filtered{area=area_around(drill), type="inserter", force=job.force}) do
    if not drill.valid or not site.accepted(job) then return end
    if site.removable(arm, job) and drop_target(arm, drill) == drill then site.mark(arm, job, plan) end
  end
end

function site.remove_beacons(beacons, job, plan)
  for _, beacon in pairs(beacons or {}) do
    if not site.accepted(job) then return end
    if site.removable(beacon, job) then
      local busy = false
      for _, receiver in pairs(beacon.get_beacon_effect_receivers()) do
        if receiver.valid and receiver ~= job.drill and not receiver.to_be_deconstructed() then busy = true; break end
      end
      if not busy then site.mark(beacon, job, plan) end
    end
  end
end

return site
