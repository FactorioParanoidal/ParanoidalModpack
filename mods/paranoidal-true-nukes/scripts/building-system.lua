local warheads = require("__paranoidal-true-nukes__.prototypes.nukes.data-nukes-building-warheads")
local tests = require("nuclear-test-system")
local achievements = require("achievement-system")
local M = {}

local by_detonation = {}
for _, w in pairs(warheads) do by_detonation["detonation" .. w.name .. w.label] = w end

function M.track(building)
  if not (building and building.valid) then return end
  if building.name ~= "nuclear-test-site" and building.name ~= "fusion-test-site" then return end
  local list = storage.nukeBuildings
  for _, other in ipairs(list) do if other == building then return end end
  list[#list + 1] = building
end

-- A test has one output slot and one detonation item. Only a successful launch
-- consumes that item or advances research. A missing projectile leaves it intact.
local function launch(building, inventory)
  local stack = inventory[1]
  if not (stack and stack.valid_for_read) then return end
  local item = stack.name
  local w = by_detonation[item]
  if not (w and prototypes.item[w.warhead]) then return end
  local name = "warhead-util-projectile" .. w.name
  if not prototypes.entity[name] then return end
  local force = building.force
  local projectile = building.surface.create_entity{
    name=name, position={building.position.x-1, building.position.y}, target=building,
    speed=100, max_range=1, force=force, source=building, quality=stack.quality
  }
  if not projectile then return end
  stack.clear()
  local lab = achievements.in_lab(building.surface, building.position)
  achievements.building_detonated(building, w, lab)
  -- A scripted research completion can synchronously remove the site.
  if force.valid then tests.testDetonation(force, item, lab) end
end

local function request_chunks(building, name)
  local r = 100
  if name:find("-atomic-2-stage-100kt", 1, true) then
    r = settings.global["optimise-100kt"].value and 200 or 1500
  elseif name:find("-atomic-15kt", 1, true) or name:find("-atomic-2-stage-15kt", 1, true) then
    r = 1000
  elseif name:find("-atomic-1kt", 1, true) then
    r = 800
  elseif name:find("-atomic-500t", 1, true) then
    r = 400
  end
  building.surface.request_to_generate_chunks(building.position, math.ceil(r/32))
  return r
end

function M.checkBuildings()
  local list = storage.nukeBuildings
  if #list == 0 then return end
  -- Parallel dense array preserves legacy LuaEntity entries and does not leave
  -- stale unit numbers when a site disappears between ticks.
  local warming = storage.tnWarmups or {}
  storage.tnWarmups = warming
  while #warming < #list do warming[#warming+1] = false end
  for i = #list, 1, -1 do
    local building = list[i]
    if not building.valid then
      table.remove(list, i)
      table.remove(warming, i)
    else
      local inventory = building.get_output_inventory()
      if inventory and not inventory.is_empty() then
        warming[i] = false
        launch(building, inventory)
      elseif building.crafting_progress > 0 then
        local recipe = building.get_recipe()
        local previous, pos = warming[i], building.position
        if not recipe then
          warming[i] = false
        elseif not previous or previous.recipe ~= recipe.name or previous.surface ~= building.surface_index
            or previous.x ~= pos.x or previous.y ~= pos.y or not previous.radius
            or (previous.radius == 200 and not settings.global["optimise-100kt"].value) then
          -- A smaller request never cancels a larger one already made here.
          local radius = request_chunks(building, recipe.name)
          warming[i] = {recipe=recipe.name, surface=building.surface_index, x=pos.x, y=pos.y, radius=radius}
        end
      else
        warming[i] = false
      end
    end
  end
end

return M
