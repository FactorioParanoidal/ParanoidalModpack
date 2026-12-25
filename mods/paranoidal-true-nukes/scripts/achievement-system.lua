-- storage.allowAchievements: nil (never set) or true = allowed, false after cheat mode was seen.
-- True Nukes wrote it at file load (a storage write outside events); it is read as "not false" now.
local function allowed()
  return storage.allowAchievements ~= false
end

local BPSB = "blueprint-sandboxes"
local function sandbox_check(method, ...)
  local api = script.active_mods[BPSB] and remote.interfaces[BPSB]
  return api and api[method] and remote.call(BPSB, method, ...) == true or false
end

local function in_lab(surface, position)
  return sandbox_check("is_lab_surface", surface.index, position)
end

local function checkAllowAchievements()
  if allowed() then
    for _, player in pairs(game.players) do
      -- An actual cheat, including one already active on entry, still locks the save.
      if player.cheat_mode and not sandbox_check("has_temporary_cheat_mode", player.index) then
        storage.allowAchievements = false
        game.print("Включён режим читов: достижения True Nukes для этого сохранения отключены.")
        return
      end
    end
  end
end
script.on_event(defines.events.on_console_command, checkAllowAchievements)


local function buildingDamaged(e)
  checkAllowAchievements();
  if e.force and e.force.valid and allowed() and e.entity.valid and not in_lab(e.entity.surface, e.entity.position) then
    for _,player in pairs(e.force.players) do
      player.unlock_achievement("shoot-fusion")
    end
  end
end

script.on_event(defines.events.on_entity_damaged, buildingDamaged, {{filter="name",name="fusion-test-site"}, {filter="damage-type", mode = "and", type = "physical"}})

local function stopped_gigaton(entity)
  if not (entity.valid and entity.crafting_progress > 0) then return false end
  local recipe = entity.get_recipe()
  return recipe and recipe.name == "detonation-atomic-2-stage-1Gt-1"
end

local function buildingDied(e)
  checkAllowAchievements();
  if e.cause and e.cause.valid and e.cause.type == "character" and e.cause.player and
    allowed() and stopped_gigaton(e.entity) and not in_lab(e.entity.surface, e.entity.position) then
    e.cause.player.unlock_achievement("stop-1Gt")
  end
end

script.on_event(defines.events.on_entity_died, buildingDied, {{filter="name",name="fusion-test-site"}})

-- Read the countdown before the engine collects the machine's contents,
-- but only credit a completed removal. A failed attempt can leave it running.
local mining_tick, mining = nil, {}
local function beforeMining(e)
  checkAllowAchievements()
  if mining_tick ~= e.tick then mining_tick, mining = e.tick, {} end
  if not e.entity.valid then return end
  mining[e.entity.unit_number] = allowed() and stopped_gigaton(e.entity)
    and not in_lab(e.entity.surface, e.entity.position) and e.player_index or nil
end

local function buildingMined(e)
  if e.tick ~= mining_tick or not e.entity.valid then return end
  local id = e.entity.unit_number
  if mining[id] ~= e.player_index then return end
  mining[id] = nil
  local player = game.get_player(e.player_index)
  if player and allowed() then player.unlock_achievement("stop-1Gt") end
end

local site_filter = {{filter="name",name="fusion-test-site"}}
script.on_event(defines.events.on_pre_player_mined_item, beforeMining, site_filter)
script.on_event(defines.events.on_player_mined_entity, buildingMined, site_filter)

local function building_detonated(building, warhead, lab)
  checkAllowAchievements()
  if building.force and allowed() and not lab then
    local name = warhead.name
    local achievements = {}
    if(name == "-atomic-15kt") then
      table.insert(achievements, "test-15kt")
      -- Paranoidal 9.0.0: 150 hours of play instead of 15 (the build's pace)
      if(game.tick<=60*60*60*150) then
        table.insert(achievements, "15kt-15hrs")
      end
    elseif (name == "-atomic-20t")then
      table.insert(achievements, "test-20t")
    elseif (name == "-atomic-2-stage-1Gt")then
      table.insert(achievements, "detonate-1Gt")
    end
    for _, achievement in pairs(achievements) do
      for _,player in pairs(building.force.players) do
        player.unlock_achievement(achievement)
      end
    end
  end
end

local function nukedEverything(force, surface, position)
  checkAllowAchievements()
  if allowed() and not in_lab(surface, position) then
    for _,p in pairs(force.players) do
      p.unlock_achievement("destroy-everything")
    end
  end
end


local function checkInvForNukes(event)
  checkAllowAchievements()
  if not allowed() then return end
  local player = game.players[event.player_index]
  local inventory = player.get_main_inventory()
  if not inventory or in_lab(player.physical_surface, player.physical_position) then return end
  for _, stack in pairs(inventory.get_contents()) do
    local name = stack.name
    if name:match("^TN%-warhead") or name:find("%-atomic%-") then
      player.unlock_achievement("lose-nuke")
      return
    end
  end
end
script.on_event(defines.events.on_pre_player_died, checkInvForNukes)



return {
  in_lab = in_lab,
  building_detonated = building_detonated,
  checkAllowAchievements = checkAllowAchievements,
  nukedEverything = nukedEverything
}
