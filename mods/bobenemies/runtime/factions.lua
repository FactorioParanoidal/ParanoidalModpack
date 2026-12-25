local territories = require("runtime.territories")
local quality = require("runtime.quality")
local M = {tiers = {"small", "medium", "big", "huge", "giant", "titan", "behemoth", "leviathan"}}
local supers = settings.startup["bobmods-enemies-superspawner"].value
local function valid_entity(name, kind)
  local prototype = prototypes.entity[name]
  return prototype and prototype.type == kind
end
local function spawners(name)
  local middle = name == "basic" and "" or name .. "-"
  return {
    "bob-0-" .. middle .. "biter-spawner", "bob-0-" .. middle .. "spitter-spawner",
    "bob-" .. middle .. "biter-spawner", "bob-" .. middle .. "spitter-spawner", "bob-" .. middle .. "super-spawner",
  }
end
local function complete(name)
  if type(name) ~= "string" or name == "" or name == "basic" then return false end
  for i, id in ipairs(spawners(name)) do
    if (i < 5 or supers) and not valid_entity(id, "unit-spawner") then return false end
  end
  for _, tier in ipairs(M.tiers) do
    if not valid_entity("bob-" .. tier .. "-" .. name .. "-worm-turret", "turret") then return false end
  end
  return true
end
local function append(order, seen, value)
  if not seen[value] then order[#order + 1], seen[value] = value, true end
end
local function ordinary(state)
  local configured, present = {}, {}
  for field in settings.startup["bobmods-enemies-factionlist"].value:gmatch("[^,]+") do
    local name = field:match("^%s*(.-)%s*$")
    if complete(name) then append(configured, present, name)
    else log("Enemy faction " .. name .. " completeness check failed") end
  end
  local order, seen = {}, {}
  local saved = state.nauvis_post_randomized_order or {}
  for _, name in ipairs(saved) do if present[name] then append(order, seen, name) end end
  for _, name in ipairs(configured) do append(order, seen, name) end
  if settings.startup["bobmods-enemies-randomizeenemies"].value and #order > 1 and not state.is_randomized then
    for i = #order, 2, -1 do
      local j = math.random(i)
      order[i], order[j] = order[j], order[i]
    end
    state.is_randomized = true
    saved = {table.unpack(order)}
  end
  if state.is_randomized then
    local remembered = {}
    for _, name in ipairs(saved) do remembered[name] = true end
    for _, name in ipairs(order) do append(saved, remembered, name) end
  end
  state.nauvis_post_randomized_order = saved
  return order, seen
end
local function remote_groups(groups, order, seen)
  for owner, interface in pairs(remote.interfaces) do
    if interface.bob_special_factions then
      local additions = remote.call(owner, "bob_special_factions")
      if type(additions) == "table" then
        for _, spec in pairs(additions) do
          -- A remote group is all-or-nothing. Its threshold may precede the
          -- ordinary one; when groups overlap the earliest enabled one wins.
          if type(spec) == "table" and type(spec.unlock_evo) == "number" and type(spec.factions) == "table" then
            local group, added = {}, {}
            for _, name in pairs(spec.factions) do
              if not complete(name) then
                log("Invalid special faction from " .. owner .. ": " .. tostring(name))
                group = nil
                break
              end
              append(group, added, name)
            end
            if group and group[1] then
              groups[#groups + 1] = {unlock_evo = spec.unlock_evo, factions = group}
              for _, name in ipairs(group) do append(order, seen, name) end
            end
          end
        end
      end
    end
  end
end
function M.configure(state)
  -- Changing the startup value does not move this map's original threshold.
  local start = state.factions_appear or settings.startup["bobmods-enemies-factionsappear"].value
  state.factions_appear = start
  local order, seen = ordinary(state)
  local groups = {
    {unlock_evo = start, factions = {}},
    {unlock_evo = math.max(0.25, start + 0.1), factions = {}},
    {unlock_evo = math.min(0.75, math.max(0.35, start + 0.2)), factions = {}},
  }
  local first = math.floor(#order / 3)
  local second = first * 2 + (#order % 3 == 2 and 1 or 0)
  for i, name in ipairs(order) do
    local list = groups[i <= first and 1 or i <= second and 2 or 3].factions
    list[#list + 1] = name
  end
  remote_groups(groups, order, seen)
  state.nauvis_raw_order, state.factions_counted = order, #order + 1
  state.nauvis_faction_unlock_order, state.nauvis_faction_unlock_table = groups, {"basic"}
  local counts, by_name = {basic = 0}, {}
  for _, name in ipairs(order) do counts[name] = 0 end
  for name in pairs(counts) do
    for _, id in ipairs(spawners(name)) do by_name[id] = name end
  end
  by_name["biter-spawner"], by_name["spitter-spawner"] = "basic", "basic"
  state.nauvis_faction_table, state.spawner_faction = counts, by_name
  -- A flag may have inherited another flag's list in a legacy save. Filter
  -- into private arrays, retaining basic and the order of the surviving flags.
  local kept = {}
  for _, flag in ipairs(state.faction_flags or {}) do
    local names, used = {}, {}
    for _, name in ipairs(flag.factions or {}) do
      if counts[name] and #names < 3 then append(names, used, name) end
    end
    if names[1] then flag.factions = names; kept[#kept + 1] = flag end
  end
  state.faction_flags = kept
end
function M.unlock(state, evo)
  local unlocked, seen = {"basic"}, {basic = true}
  for _, group in ipairs(state.nauvis_faction_unlock_order) do
    if evo >= group.unlock_evo then
      for _, name in ipairs(group.factions) do append(unlocked, seen, name) end
    end
  end
  state.nauvis_faction_unlock_table = unlocked
end
local function pick(state)
  local counts, unlocked = state.nauvis_faction_table, state.nauvis_faction_unlock_table
  local total, range = 0, 0
  for _, name in ipairs(unlocked) do total = total + counts[name] end
  for _, name in ipairs(unlocked) do
    local n = counts[name]
    if n > 0 then range = range + math.max(0, total - 4 * n) end
  end
  local roll = math.random(math.max(1, range))
  for _, name in ipairs(unlocked) do
    local n = counts[name]
    if n > 0 then
      roll = roll - math.max(0, total - 4 * n)
      if roll <= 0 then return name end
    end
  end
  return "basic"
end
local function plant(state, p, tick, evo, source)
  local list = {table.unpack(source)}
  if evo >= 0.9 then
    if not list[2] and math.random(17) < 7 or list[2] and math.random(20) == 20 then
      local second = pick(state)
      if second ~= list[1] and second ~= list[3] then list[2] = second end
    end
  end
  if evo >= 0.95 and list[2] then
    if not list[3] and math.random(17) < 5 or list[3] and math.random(20) == 20 then
      local third = pick(state)
      if third ~= list[1] and third ~= list[2] then list[3] = third end
    end
  end
  local cap, weights = quality.for_flag(evo)
  return territories.add(state.faction_flags, {
    factions = list, quality_limit = cap, quality_values = weights, x = p.x, y = p.y, tick = tick,
  })
end
function M.determine(state, p, tick, evo)
  if #state.nauvis_faction_unlock_table < state.factions_counted then M.unlock(state, evo) end
  if #state.nauvis_faction_unlock_table == 1 then
    -- An early basic flag must not box in factions that will appear later.
    return {factions = {"basic"}, quality_limit = 1, quality_values = {1, 0, 0, 0, 0, 1}, x = p.x, y = p.y, tick = tick}
  end
  for _, name in ipairs(state.nauvis_faction_unlock_table) do
    if state.nauvis_faction_table[name] == 0 then return plant(state, p, tick, evo, {name}) end
  end
  local range = (game.map_settings.enemy_expansion.max_expansion_distance + 3) * 32
  local nearest = territories.near(state.faction_flags, p, range, 128)
  local inherit = math.random(20) < 20 and nearest
  return plant(state, p, tick, evo, inherit and nearest.factions or {pick(state)})
end
return M
