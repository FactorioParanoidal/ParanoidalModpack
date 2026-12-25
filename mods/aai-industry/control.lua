-- Only the initial science drop is a one-tick task. Research is force-local:
-- creating another team must not restore studies cleared by a scenario.
local starting = {"burner-mechanics", "basic-logistics"}
local early = {"burner-mechanics", "basic-logistics", "radar", "electricity", "basic-fluid-handling",
  "steam-power", "electric-lab", "electric-mining-drill"}

local function active(technology)
  return technology and technology.prototype.enabled and not technology.prototype.hidden
end

local function start_force(force)
  if not settings.global["start-with-basic-logistics"].value then return end
  local technologies = force.technologies
  for _, name in ipairs(starting) do
    local tech = technologies[name]
    if active(tech) and tech.enabled and not tech.researched then tech.researched = true end
  end
end

local function update_force(force)
  -- Old AAI saves may have these disabled. Never resurrect a hidden gate
  -- retired by Bob, or a feature removed by the final prototype pass.
  local technologies = force.technologies
  for _, name in ipairs(early) do
    local tech = technologies[name]
    if active(tech) and not tech.enabled then tech.enabled = true end
  end
  local fuel = technologies["fuel-processing"]
  if fuel then
    local enable = settings.startup["aai-fuel-processor"].value and active(fuel)
    if fuel.enabled ~= enable then fuel.enabled = enable end
  end
  start_force(force)
end

-- Freeplay reserves ship supplies from the first player's inventory before
-- creating new stacks. Add to its existing plan rather than issuing a copy.
local function extend_freeplay(kind, additions)
  local api = remote.interfaces.freeplay
  local get, set = "get_" .. kind .. "_items", "set_" .. kind .. "_items"
  if not (api and api[get] and api[set]) then return end
  local items = remote.call("freeplay", get)
  if type(items) ~= "table" then return end
  local changed = false
  for name, count in pairs(additions) do
    if prototypes.item[name] and (items[name] == nil or type(items[name]) == "number") then
      items[name], changed = (items[name] or 0) + count, true
    end
  end
  if changed then remote.call("freeplay", set, items) end
end

local function add_science(ship, count)
  if count <= 0 then return end
  local science = "automation-science-pack"
  local prototype = prototypes.item[science]
  local chest = defines.inventory.chest
  local inventory = ship.get_inventory(chest)
  if not (inventory and prototype) then return end
  local missing = count - inventory.get_insertable_count(science)
  if missing > 0 then
    local size = math.min(65535, #inventory + math.ceil(missing / prototype.stack_size))
    if size > #inventory then
      ship.set_inventory_size_override(chest, size)
      inventory = ship.get_inventory(chest)
    end
  end
  local inserted = inventory and inventory.insert{name = science, count = count} or 0
  if inserted < count then
    ship.surface.spill_item_stack{
      position = ship.position,
      stack = {name = science, count = count - inserted},
      allow_belts = false, use_start_position_on_failure = true, drop_full_stack = true,
    }
  end
end

local function first_tick(event)
  if event.tick < 1 then return end
  storage.aai_start_done = true
  script.on_event(defines.events.on_tick, nil)
  if event.tick ~= 1 then return end
  local surface = game.surfaces.nauvis
  if not (surface and prototypes.entity["crash-site-spaceship"]) then return end
  local ship = surface.find_entities_filtered{name = "crash-site-spaceship", limit = 1}[1]
  if not ship then return end
  add_science(ship, settings.global["quick-start-science"].value)
  for _, tree in pairs(surface.find_entities_filtered{area = ship.bounding_box, type = "tree"}) do
    if tree.valid then tree.destroy() end
  end
end

local function register_start()
  -- on_load may only read the saved decision, never the game or its tick.
  if not storage.aai_start_done then script.on_event(defines.events.on_tick, first_tick) end
end

script.on_init(function()
  storage.aai_start_done = game.tick >= 1
  if not storage.aai_start_done then
    extend_freeplay("ship", {["burner-assembling-machine"] = 1, ["burner-mining-drill"] = 3})
    extend_freeplay("debris", {["transport-belt"] = 84, motor = 24})
    register_start()
  end
  for _, force in pairs(game.forces) do start_force(force) end
end)
script.on_load(register_start)
script.on_configuration_changed(function()
  for _, force in pairs(game.forces) do update_force(force) end
end)
script.on_event(defines.events.on_force_created, function(event) start_force(event.force) end)
script.on_event(defines.events.on_player_created, function(event)
  local player = game.get_player(event.player_index)
  if player and player.color.a == 0.5 then
    player.color = {r = math.random(), g = math.random(), b = math.random(), a = 0.6}
  end
end)
