-- Lighted poles: every "lighted-<pole>" gets a hidden lamp "lighted-<pole>-lamp" at its position.
-- The pole is registered with register_on_object_destroyed, so its lamp goes away however the pole is
-- removed (mined, killed, upgraded, destroyed by a script without an event).
-- storage.lamps: registration number of a pole -> its lamp.

local PREFIX, SUFFIX = "lighted-", "-lamp"

-- Prototype lookups; prototypes do not change while the game runs, so a local cache is safe.
local lamp_of = {} -- pole name -> lamp name or false
local function lamp_name(pole_name)
  local name = lamp_of[pole_name]
  if name == nil then
    name = false
    if pole_name:sub(1, #PREFIX) == PREFIX and prototypes.entity[pole_name .. SUFFIX] then
      name = pole_name .. SUFFIX
    end
    lamp_of[pole_name] = name
  end
  return name
end

local is_lamp -- lamp name -> true
local function lamp_names()
  if not is_lamp then
    is_lamp = {}
    for name in pairs(prototypes.get_entity_filtered({{filter = "type", type = "electric-pole"}})) do
      local lamp = lamp_name(name)
      if lamp then is_lamp[lamp] = true end
    end
  end
  return is_lamp
end

local function remove_lamp(registration)
  local lamp = storage.lamps[registration]
  if lamp then
    storage.lamps[registration] = nil
    if lamp.valid then lamp.destroy() end
  end
end

local function place_lamp(pole)
  local name = lamp_name(pole.name)
  if not name then return end
  local registration = script.register_on_object_destroyed(pole)
  local previous = storage.lamps[registration]
  local surface, position, force = pole.surface, pole.position, pole.force
  if previous and previous.valid and previous.name == name and previous.surface == surface and previous.force == force then
    local at = previous.position
    if (at.x == position.x and at.y == position.y) or previous.teleport(position) then
      return registration, previous
    end
  end

  -- A failed replacement must not orphan the previous lamp or lose its cleanup registration.
  local lamp = surface.create_entity({name = name, position = position, force = force})
  if not lamp then return registration, previous end
  lamp.destructible = false
  lamp.minable_flag = false
  storage.lamps[registration] = lamp
  if previous and previous.valid then previous.destroy() end
  return registration, lamp
end

local function on_built(event)
  local entity = event.entity or event.destination
  if entity and entity.valid then place_lamp(entity) end
end

local function on_cloned(event)
  local entity = event.destination
  if not (entity and entity.valid) then return end
  if lamp_names()[entity.name] then
    entity.destroy() -- the cloned pole gets its own lamp
  else
    place_lamp(entity)
  end
end

local function on_destroyed(event)
  remove_lamp(event.registration_number)
end

-- Dollies can send both the standard teleport event and its own notification.
local function on_moved(event)
  local pole = event.moved_entity or event.entity
  if pole and pole.valid then place_lamp(pole) end
end

-- Reconcile registrations rather than destroying and recreating an entire power grid's lamps.
local function rebuild()
  lamp_of, is_lamp = {}, nil
  storage.lamps = storage.lamps or {}
  local lamps, poles = {}, {}
  for lamp in pairs(lamp_names()) do
    lamps[#lamps + 1] = lamp
    poles[#poles + 1] = lamp:sub(1, -#SUFFIX - 1)
  end
  local active, kept = {}, {}
  if lamps[1] then
    for _, surface in pairs(game.surfaces) do
      for _, pole in pairs(surface.find_entities_filtered({name = poles})) do
        local registration, lamp = place_lamp(pole)
        if lamp and lamp.valid then
          active[registration] = lamp
          kept[lamp.unit_number] = true
        end
      end
    end
    for _, surface in pairs(game.surfaces) do
      for _, lamp in pairs(surface.find_entities_filtered({name = lamps})) do
        if not kept[lamp.unit_number] then lamp.destroy() end
      end
    end
  end
  for registration, lamp in pairs(storage.lamps) do
    if not active[registration] and lamp.valid and not kept[lamp.unit_number] then lamp.destroy() end
  end
  storage.lamps = active
end

-- Lighted pole recipes unlocked by technologies that a force has already researched.
local function enable_researched_recipes()
  -- Prototype effects are shared; research and recipe availability belong to each force.
  local unlocks = {}
  for _, force in pairs(game.forces) do
    for name, technology in pairs(force.technologies) do
      local names = unlocks[name]
      if names ~= false and technology.researched then
        if names == nil then
          for _, effect in pairs(technology.prototype.effects) do
            if effect.type == "unlock-recipe" and effect.recipe:sub(1, #PREFIX) == PREFIX then
              names = names or {}
              names[#names + 1] = effect.recipe
            end
          end
          unlocks[name] = names or false
        end
        if names then
          for _, recipe_name in ipairs(names) do
            local recipe = force.recipes[recipe_name]
            if recipe then recipe.enabled = true end
          end
        end
      end
    end
  end
end

local function register_dollies()
  if remote.interfaces["PickerDollies"] and remote.interfaces["PickerDollies"]["dolly_moved_entity_id"] then
    script.on_event(remote.call("PickerDollies", "dolly_moved_entity_id"), on_moved)
  end
end

local pole_filter = {{filter = "type", type = "electric-pole"}}
for _, id in pairs({
  defines.events.on_built_entity,
  defines.events.on_robot_built_entity,
  defines.events.script_raised_built,
  defines.events.script_raised_revive,
}) do
  script.on_event(id, on_built, pole_filter)
end
script.on_event(defines.events.on_entity_cloned, on_cloned,
  {{filter = "type", type = "electric-pole"}, {filter = "type", type = "lamp"}})
script.on_event(defines.events.on_object_destroyed, on_destroyed)
script.on_event(defines.events.script_raised_teleported, on_moved, pole_filter)

script.on_init(function()
  storage.lamps = {}
  rebuild()
  register_dollies()
end)

script.on_load(register_dollies)

script.on_configuration_changed(function(event)
  rebuild()
  -- Only backfill when installed into a save. On later changes the engine reapplies
  -- research effects; overriding them here also undoes scenario-specific restrictions.
  local change = event.mod_changes[script.mod_name]
  if change and not change.old_version then enable_researched_recipes() end
end)
