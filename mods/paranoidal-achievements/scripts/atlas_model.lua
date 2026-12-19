-- Read-only projections. Native/client earned flags are deliberately not inferred.
local naming = require("prototypes.naming")
local sandbox = require("scripts.sandbox")
local M = {}
M.themes = {"factory", "quality", "energy", "logistics", "world", "stories", "after-rocket"}
M.curated = {"robinson", "handcraft", "jack-of-all-trades", "chemist", "restorer", "not-discard", "order-accepted",
  "don-quixote", "dead-calm", "hurricane", "district-control", "push-pull", "overload", "tardis", "factory-in-factory",
  "no-emissions", "factory-24-7", "quiet-sky", "plane-crash", "jumper", "prospector", "survey-confirmed",
  "archaeologist", "archaeologist-all", "first-winter", "all-seasons", "bounty-hunter", "short-circuit", "guard-breaker",
  "mo-cycle", "memory-restored", "rpg-level", "specialist", "marathon", "pilot", "evolution", "immortal",
  "spaceport", "rocket-conveyor", "houston", "liftoff", "orbital-tank", "space-miner", "porthole"}
local curated = {}
for _, id in ipairs(M.curated) do curated[id] = true end
local entries, by_id, owned_names = {}, {}, {}
for _, entry in ipairs(require("prototypes.scripted")) do
  entries[#entries + 1] = entry;by_id[entry.id] = entry
  for tier = 1, #naming.amounts(entry) do owned_names[naming.name(entry, tier)] = true end
end
for _, id in ipairs(M.curated) do assert(by_id[id], "Unknown Atlas card: " .. id) end
local themes = {resources = "factory", quality = "quality", energy = "energy", logistics = "logistics",
  combat = "world", nature = "world", challenges = "world", space = "after-rocket", character = "stories"}
local function theme(entry)
  if entry.id == "prospector" or entry.id == "survey-confirmed" or entry.id == "robinson" then return "world" end
  return themes[entry.theme] or "stories"
end
local counters = {handcraft = {"player", "crafted"}, ["handcraft-variety"] = {"player", "crafted_kind_count"},
  workshop = {"force", "repaired"}, ["electric-kills"] = {"force", "electric_kills"}, launches = {"force", "launches"},
  deaths = {"player", "tracked_deaths"}, walk = {"player", "walked"}, paint = {"force", "paints"}}
local PERSONAL = {wreck=true, handcraft=true, ["handcraft-variety"]=true, ["factory-floor"]=true, teleport=true,
  deaths=true, ["deja-vu"]=true, ["own-goal"]=true, ["car-death"]=true, walk=true, fly=true, speed=true,
  ["rpg-level"]=true, ["rpg-attribute"]=true, rename=true, ["belt-reverse"]=true, ["night-build"]=true, unstuck=true, immortal=true}
local WORLD = {evolution=true, season=true, nights=true, ["robot-crash"]=true, chunks=true, years=true}
local function scope_of(entry)
  if entry.tracker == "legendary" then return entry.params.scope == "player" and "player" or "force" end
  return PERSONAL[entry.tracker] and "player" or WORLD[entry.tracker] and "world" or "force"
end
local function done(unlocked, player, force, name, scope)
  if not unlocked then return false end
  if scope == "world" then return unlocked.world and unlocked.world[name] == true end
  local own, index
  if scope == "player" then own, index = unlocked.players, player.index
  else own, index = unlocked.forces, force.index end
  return own and own[index] and own[index][name] == true
end
local function display_force(player)
  local storage_force, force = get_display_storage_force(player.force)
  return force or player.force, storage_force
end
-- Prototypes are immutable between configuration changes. Do not rebuild the tier and
-- product catalogues for every search character, player or automatic refresh.
local card_index, record_index, native_index
local chronicles = {}
local function card_definitions()
  if card_index then return card_index end
  card_index = {}
  for _, entry in ipairs(entries) do
    local amounts, names, available = naming.amounts(entry), {}, 0
    local first
    for tier = 1, #amounts do
      local name = naming.name(entry, tier)
      names[tier] = name
      if prototypes.achievement[name] then
        available = available + 1
        first = first or name
      end
    end
    local prototype = first and prototypes.achievement[first]
    card_index[#card_index + 1] = {entry=entry, amounts=amounts, names=names, available=available,
      scope=scope_of(entry), theme=theme(entry), sprite=first and "achievement/" .. first,
      title=curated[entry.id] and {"mxlr-name." .. entry.id} or prototype and prototype.localised_name or entry.id,
      description=prototype and prototype.localised_description or {"atlas.unavailable"}}
  end
  return card_index
end

function M.cards(player, archive)
  local force = display_force(player)
  local state = storage.mxlr
  local unlocked = state and state.unlocked
  local setting = settings.global["mxlr-scripted-achievements"]
  local paused = setting and setting.value == false
  local rows = {}
  for _, def in ipairs(card_definitions()) do
    local entry = def.entry
    if archive or curated[entry.id] then
      local amounts, completed, available, scope = def.amounts, 0, def.available, def.scope
      local next_target
      for tier, name in ipairs(def.names) do
        if done(unlocked, player, force, name, scope) then completed = completed + 1
        elseif next_target == nil then next_target = amounts[tier] end
      end
      local secret = entry.id == "memory-restored" and completed == 0
      local value
      local spec = counters[entry.tracker]
      if state and spec then
        local data
        if spec[1] == "player" then data = state.players[player.index] else data = state.forces[force.index] end
        local field = entry.tracker == "workshop" and entry.params and entry.params.normalized and "normalized_repairs" or spec[2]
        value = data and data[field]
      end
      if entry.tracker == "owner-facts" then
        local data = state and state.forces[force.index]
        if data and data.owner_facts and data.owner_facts[entry.params.source] then value = 1 end
      end
      local title = secret and {"atlas.hidden-title"} or def.title
      local status = completed == #amounts and "complete" or available < #amounts and "unavailable"
        or (value ~= nil or completed > 0) and "progress" or "unknown"
      if available == #amounts and completed < #amounts and entry.tracker == "immortal" then
        local history = state and state.players[player.index]
        if history and (history.deaths or 0) > 0 then status = "failed"
        elseif history and history.deaths_known == true then status = "eligible" end
      end
      if completed < #amounts and status ~= "failed" and state and state.broken and state.broken[entry.tracker] then status = "stopped" end
      if available == #amounts and completed < #amounts and status ~= "failed" and status ~= "stopped"
        and paused then status = "paused" end
      rows[#rows + 1] = {id = entry.id, secret=secret, translation_id = secret and "story/hidden" or "card/" .. entry.id,
        title = title, theme = def.theme, scope = scope, status = status, completed = completed, stages = #amounts,
        value = not secret and value or nil, target = next_target or amounts[#amounts],
        description = secret and {"atlas.hidden-description"} or def.description,
        sprite = not secret and def.sprite}
    end
  end
  return rows
end
local function product_name(value) return value and value.name end
local function build_native_index()
  local records, native = {}, {}
  for name, prototype in pairs(prototypes.achievement) do
    local kind = prototype.type
    if kind == "produce-achievement" or kind == "produce-per-hour-achievement" then
      local item, fluid = product_name(prototype.item_product), product_name(prototype.fluid_product)
      local family, product = item and "item" or "fluid", item or fluid
      if product then
        local key = family .. "/" .. product
        local own = records[key]
        if not own then
          own = {id=key, translation_id=key, family=family, name=product, native_stages=0,
            title=prototypes[family][product].localised_name, sprite=key}
          records[key] = own
        end
        own.native_stages = own.native_stages + 1
      end
    elseif not owned_names[name] then
      native[#native + 1] = {id=name, translation_id="native/" .. name, title=prototype.localised_name,
        description=prototype.localised_description, status="native", theme="stories", sprite="achievement/" .. name}
    end
  end
  record_index, native_index = {}, native
  for _, record in pairs(records) do record_index[#record_index + 1] = record end
  local function by_name(a, b) return a.id < b.id end
  table.sort(record_index, by_name)
  table.sort(native_index, by_name)
end
function M.records()
  if not record_index then build_native_index() end
  return record_index
end
function M.native_archive()
  if not native_index then build_native_index() end
  return native_index
end
function M.chronicle(player)
  local force, own = display_force(player)
  if not own then return {} end
  local list = own.complete_milestones
  local cached = chronicles[force.index]
  if cached and cached.list == list and #cached.rows == #list then
    local current = true
    for i, record in ipairs(list) do
      local old = cached.order[i]
      if old.id ~= tostring(record.id or record.name) or old.tick ~= record.completion_tick
        or old.lower_bound_tick ~= record.lower_bound_tick then current = false; break end
    end
    if current then return cached.rows end
  end
  local rows, order = {}, {}
  for i, milestone in ipairs(list) do
    local family = milestone.type == "technology" and "technology" or milestone.type == "kill" and "entity"
      or milestone.type:find("fluid", 1, true) and "fluid" or "item"
    local prototype = prototypes[family][milestone.name]
    rows[#rows + 1] = {id = tostring(milestone.id or milestone.name), translation_id = family .. "/" .. milestone.name,
      title = prototype and prototype.localised_name or milestone.name, quantity = milestone.quantity,
      kind=milestone.type, quality=milestone.quality, name=milestone.name,
      tick = milestone.completion_tick, lower_bound_tick = milestone.lower_bound_tick,
      sprite = prototype and family .. "/" .. milestone.name}
    order[i] = rows[#rows]
  end
  table.sort(rows, function(a, b)
    if a.tick ~= b.tick then return (a.tick or -1) > (b.tick or -1) end
    return a.id < b.id
  end)
  chronicles[force.index] = {list=list, order=order, rows=rows}
  return rows
end

function M.reset_catalogue()
  card_index, record_index, native_index, chronicles = nil, nil, nil, {}
  storage.atlas.record_values, storage.atlas.record_requests = nil, {}
end

function M.forces_merged(event)
  local cache = storage.atlas and storage.atlas.record_values
  local source, destination = event.source_index, event.destination.index
  if cache then cache[source], cache[destination] = nil, nil end
  chronicles[source], chronicles[destination] = nil, nil
end
-- Records remain consumers of the existing Milestones cycle: never a second statistics reader.
local function record_requests()
  local atlas = storage.atlas
  if not atlas then return end
  if atlas.record_requests then return atlas.record_requests end
  local requests = {}
  -- Older saves already contain the drawn page. Read its exact rows, not a pending search or a new page.
  for index, state in pairs(atlas.players) do
    local player = game.get_player(index)
    local frame = player and player.gui.screen.pd_atlas
    if frame and state.view == 3 and frame.body and frame.scope then
      local force, scope = display_force(player), frame.scope.caption
      if type(scope) == "table" and scope[1] == "atlas.scope" and scope[2] == force.name then
        local rows, complete = {}, true
        for i = 1, #frame.body.children do
          local card = frame.body["row" .. i]
          if not card then break end -- the empty-page label is not a request
          local id = card.content and card.content.title and card.content.title.tooltip
          local family, name
          if type(id) == "string" then family, name = id:match("^([^/]+)/(.+)$") end
          if family ~= "item" and family ~= "fluid" then complete = false;break end
          rows[#rows + 1] = {family = family, name = name}
        end
        if complete then requests[index] = {force = force.name, force_index = force.index, rows = rows} end
      end
    end
  end
  atlas.record_requests = requests
  return requests
end
function M.request_records(player, rows)
  local requests = record_requests()
  if #rows == 0 then requests[player.index] = nil; return end
  local force, current = display_force(player), requests[player.index]
  if current and current.force_index == force.index and current.force == force.name and #current.rows == #rows then
    local same = true
    for i, row in ipairs(rows) do
      local old = current.rows[i]
      if old.family ~= row.family or old.name ~= row.name then same = false; break end
    end
    if same then return end
  end
  local names = {}
  for i, row in ipairs(rows) do names[i] = {family = row.family, name = row.name} end
  requests[player.index] = {force = force.name, force_index = force.index, rows = names}
end
function M.clear_request(player_index)
  local requests = storage.atlas and storage.atlas.record_requests
  if requests then requests[player_index] = nil end
end
function M.record_value(player, row)
  local force = display_force(player)
  local cache = storage.atlas and storage.atlas.record_values
  local values = cache and cache[force.index]
  return values and values[row.id]
end
add_statistics_consumer{
  needs = function(force_name)
    local force = game.forces[force_name]
    if not (force and force.valid) or sandbox.is_force_name(force_name) then return end
    local needed
    for index, request in pairs(record_requests() or {}) do
      local player = request.force == force_name and request.force_index == force.index and game.get_player(index)
      if player and player.valid and player.connected and player.gui.screen.pd_atlas and display_force(player) == force then
        needed = needed or {item_in = {}, item_out = {}, fluid_in = {}, fluid_out = {}}
        for _, row in ipairs(request.rows) do
          needed[row.family .. "_in"][row.name] = true;needed[row.family .. "_out"][row.name] = true
        end
      end
    end
    if needed then return needed, {force = force.index, item = needed.item_in, fluid = needed.fluid_in} end
  end,
  receive = function(force_name, totals, snapshot)
    local force = game.forces[force_name]
    -- A cycle started by an old version has no Atlas snapshot; do not infer one from the combined reads.
    if not (snapshot and force and force.valid and force.index == snapshot.force) then return end
    local atlas = storage.atlas
    atlas.record_values = atlas.record_values or {}
    local own = atlas.record_values[force.index] or {};atlas.record_values[force.index] = own
    for _, family in ipairs({"item", "fluid"}) do
      local produced, consumed = totals[family .. "_in"], totals[family .. "_out"]
      if produced and consumed then
        for name in pairs(snapshot[family]) do
          -- Completed sparse dictionary reads mean zero, but only for names actually requested.
          own[family .. "/" .. name] = {produced = produced[name] or 0, consumed = consumed[name] or 0, tick = game.tick}
        end
      end
    end
  end,
}
return M
