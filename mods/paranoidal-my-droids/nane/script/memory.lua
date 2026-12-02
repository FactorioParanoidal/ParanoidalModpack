-- Her memory and case №A113-6, per team (force): memory cards, their decoding, the case board and what she remembers
-- on the map as rewards; where the cards come from (the Axiom-6, ruins, wrecks, her searches); the colony's last camp.
local shared = require("nane.shared")
local state = require("nane.script.state")
local story = require("nane.script.story")
local speech = require("nane.script.speech")

local memory = {}
local memory_stage_event = script.generate_event_name()
function memory.get_memory_stage_event() return memory_stage_event end

local minute = 3600
local wrong_lock = 5 * minute
local search_gap = 15 * minute       -- a team finds at most one card by her searches per this
local search_chance = 0.35
local mined_chance = 0.04            -- a wreck mined by hand
local mined_gap = 10 * minute
local ruin_chance = 0.3
local ruin_cards_max = 40
local axiom6_radius = 72

-- Called when the case or memory of a force changes (the window refreshes); set by script/gui.lua.
memory.on_changed = nil

local changed = function(force)
  if memory.on_changed then
    memory.on_changed(force)
  end
end

memory.force_data = function(force)
  local f = state.s.forces[force.index]
  if not f then
    f = {fragments = {}, count = 0, solved = {}, locked = {}, tales = 0, last_search_card = -search_gap,
         last_mined_card = -mined_gap}
    state.s.forces[force.index] = f
  end
  return f
end

-- Every nanny of the force (for lines meant for the whole team).
local nannies_of = function(force)
  local list = {}
  for player_index, data in pairs(state.s.players) do
    local player = game.get_player(player_index)
    if player and player.force == force and data.status == "active" then
      list[#list + 1] = data
    end
  end
  return list
end

-- A line from the player's own nanny, or from any of the team's when he has none up.
local tell = function(player, message, opts)
  local data = state.s.players[player.index]
  if data and data.status == "active" then
    speech.say(data, message, opts)
    return
  end
  local others = nannies_of(player.force)
  if others[1] then
    speech.say(others[1], message, opts)
  else
    player.print({"", "[item=" .. shared.item .. "] ", {"nan-e.name"}, ": ", message}, {color = {1, 0.82, 0.9}})
  end
end
memory.tell = tell

-- The first fragment comes with her: "Where are my children?"
memory.unlock_first = function(force)
  local f = memory.force_data(force)
  local fragments = story.chapters[1].fragments
  local first = fragments[1]
  if not f.fragments[first] then
    f.fragments[first] = game.tick
    f.count = f.count + 1
    -- Meeting her is free; don't consume a card already paid for by the team.
    local job = f.decrypting
    if job and job.fragment == first then
      for _, id in ipairs(fragments) do
        if not f.fragments[id] then job.fragment = id; break end
      end
    end
    changed(force)
  end
end

local chapter_open = function(force, chapter)
  if not chapter.tech then return true end
  local tech = force.technologies[chapter.tech]
  return tech and tech.researched or false
end

-- What the next card holds: a fragment id (and its chapter), or blocked by a technology, or a tale.
memory.next = function(force)
  local f = memory.force_data(force)
  for index, chapter in ipairs(story.chapters) do
    for _, id in ipairs(chapter.fragments) do
      if not f.fragments[id] then
        if not chapter_open(force, chapter) then
          return nil, index, chapter.tech
        end
        return id, index
      end
    end
  end
  return nil, nil
end

memory.chapter_done = function(force, index)
  local f = memory.force_data(force)
  for _, id in ipairs(story.chapters[index].fragments) do
    if not f.fragments[id] then return false end
  end
  return true
end

-- The price of decoding the next card: item name, count (the tales cost what the last chapter did).
memory.price = function(force)
  local _, index = memory.next(force)
  return story.cost(story.chapters[index or #story.chapters])
end

-- Items of any quality (defects included) in the engineer's main inventory: the price takes whatever he carries.
local count_any = function(player, name)
  local inventory = player.get_inventory(defines.inventory.character_main)
  if not inventory then return 0 end
  local total = 0
  for _, entry in pairs(inventory.get_contents()) do
    if entry.name == name then total = total + entry.count end
  end
  return total
end
memory.count_any = count_any

local remove_any = function(player, name, count)
  local inventory = player.get_inventory(defines.inventory.character_main)
  if not inventory then return end
  for _, entry in pairs(inventory.get_contents()) do
    if count <= 0 then return end
    if entry.name == name then
      count = count - inventory.remove{name = name, count = math.min(count, entry.count), quality = entry.quality}
    end
  end
end

-- Decoding a card for the player. Returns true, or false with the reason already said.
memory.start_decrypt = function(player)
  local force = player.force
  local f = memory.force_data(force)
  if f.decrypting then
    tell(player, {"nan-e.decrypt-busy"}, {mood = "neutral"})
    return false
  end
  local id, index, blocked = memory.next(force)
  if blocked then
    tell(player, {"nan-e.decrypt-blocked", "[technology=" .. blocked .. "]"}, {mood = "worried"})
    return false
  end
  if count_any(player, shared.card) < 1 then
    tell(player, {"nan-e.decrypt-no-card"}, {mood = "worried"})
    return false
  end
  local item, count = story.cost(story.chapters[index or #story.chapters])
  if item and count_any(player, item) < count then
    tell(player, {"nan-e.decrypt-cost", "[item=" .. item .. "] × " .. count}, {mood = "worried"})
    return false
  end
  remove_any(player, shared.card, 1)
  if item then
    remove_any(player, item, count)
  end
  local ticks = settings.global[shared.settings.decode].value * 60
  f.decrypting = {done = game.tick + ticks, total = ticks, reader = player, fragment = id}
  local data = state.s.players[player.index]
  if data and data.status == "active" then
    speech.sound(data, shared.sounds.lullaby)
  end
  tell(player, {"nan-e.decrypt-start"}, {mood = "glitch", silent = true})
  changed(force)
  return true
end

-- Preserve a paid read when two teams merge after reserving the same fragment.
local function unread_fragment(f, id)
  if not id or not f.fragments[id] then return id end
  for _, other in ipairs(story.chapters[story.fragment[id].chapter].fragments) do
    if not f.fragments[other] then return other end
  end
  -- That chapter is already complete. Read a tale rather than skipping ahead to an unpaid chapter.
end

-- Every 60 ticks: decoding finished.
memory.poll = function(event)
  for force_index, f in pairs(state.s.forces) do
    local job = f.decrypting
    if job and event.tick >= job.done then
      local queue = f.decrypt_queue
      f.decrypting = queue and table.remove(queue, 1) or nil
      if queue and #queue == 0 then f.decrypt_queue = nil end
      local force = game.forces[force_index]
      local player = job.reader -- old index-only requests still credit the force, never a guessed reader
      if force and force.valid then
        local id = unread_fragment(f, job.fragment)
        if id then
          f.fragments[id] = event.tick
          f.count = f.count + 1
          f.last_fragment = id
        elseif not id then
          f.tales = f.tales + 1
        end
        if player and player.valid and player.force == force then
          local data = state.s.players[player.index]
          if data and data.status == "active" then
            speech.sound(data, shared.sounds.decrypted)
          end
          if not id then
            tell(player, {"", {"nan-e.decrypt-tale"}, " ", {"nan-e-tale." .. ((f.tales - 1) % story.tales + 1)}}, {mood = "happy", ticks = 720})
          elseif story.fragment[id].bnl then
            tell(player, {"nan-e.decrypt-fake"}, {mood = "glitch"})
          else
            tell(player, {"nan-e.decrypt-done"}, {mood = "happy"})
          end
          local index = id and story.fragment[id].chapter
          if index and memory.chapter_done(force, index) then
            tell(player, {"nan-e.decrypt-chapter", {"nan-e-memory." .. story.chapters[index].title}}, {mood = "surprised", ticks = 600})
          end
        end
        changed(force)
      end
    end
  end
end

-- ---------------------------------------------------------------- the case board

memory.question_open = function(force, q)
  return memory.chapter_done(force, story.questions[q].chapter)
end

local function live_world(record)
  local world = record and record.world
  if world and world.valid then return world end
end

local tag = function(force, surface, position, icon, notice)
  force.chart(surface, {{position.x - 16, position.y - 16}, {position.x + 16, position.y + 16}})
  -- The chunk is charted on the next ticks: the tag is added then (memory.poll_tags).
  local f = memory.force_data(force)
  f.pending_tags = f.pending_tags or {}
  f.pending_tags[#f.pending_tags + 1] = {surface = surface.index, world = surface, position = position, icon = icon,
    tries = 0, notice = notice}
end

-- An old index alone cannot distinguish the original world from its successor.
-- Keep such entries intact, outside the retry loop, pending verifiable provenance.
local function keep_legacy_tag(f, entry)
  f.legacy_pending_tags = f.legacy_pending_tags or {}
  f.legacy_pending_tags[#f.legacy_pending_tags + 1] = entry
end

-- Every 60 ticks: tags waiting for their chunk to be charted.
memory.poll_tags = function()
  for force_index, f in pairs(state.s.forces) do
    local pending = f.pending_tags
    if pending and #pending > 0 then
      local force = game.forces[force_index]
      for i = #pending, 1, -1 do
        local entry = pending[i]
        local surface = live_world(entry)
        if not entry.world then
          keep_legacy_tag(f, entry)
          table.remove(pending, i)
        elseif not (force and surface) or entry.tries >= 30 then
          table.remove(pending, i)
        else
          entry.tries = entry.tries + 1
          if force.is_chunk_charted(surface, {math.floor(entry.position.x / 32), math.floor(entry.position.y / 32)}) then
            local marker = force.add_chart_tag(surface, {position = entry.position, icon = entry.icon, text = "NAN-E"})
            if marker then
              table.remove(pending, i)
              if entry.notice then force.print({"", {"nan-e.name"}, ": ", {entry.notice}}) end
            end
          end
        end
      end
    end
  end
end

-- Q1: the richest uncharted resource chunk within 600 tiles.
local reward_ore = function(player)
  local char = player.character
  local surface = char and char.surface or player.surface
  local origin = char and char.position or player.position
  local force = player.force
  local best, best_count
  local radius = 600
  for chunk in surface.get_chunks() do
    local cx, cy = chunk.x * 32 + 16, chunk.y * 32 + 16
    if math.abs(cx - origin.x) < radius and math.abs(cy - origin.y) < radius and surface.is_chunk_generated(chunk)
      and not force.is_chunk_charted(surface, chunk) then
      local count = surface.count_entities_filtered{area = chunk.area, type = "resource"}
      if count > 0 and (not best_count or count > best_count) then
        best, best_count = chunk, count
      end
    end
  end
  if not best then return false end
  local resource = surface.find_entities_filtered{area = best.area, type = "resource", limit = 1}[1]
  local icon = {type = "virtual", name = "signal-dot"}
  if resource then
    local products = resource.prototype.mineable_properties.products
    local product = products and products[1]
    if product and product.type == "item" then
      icon = {type = "item", name = product.name}
    elseif product and product.type == "fluid" then
      icon = {type = "fluid", name = product.name}
    end
  end
  tag(force, surface, {x = best.x * 32 + 16, y = best.y * 32 + 16}, icon)
  return true
end

-- Q2: the nearest ruin of paranoidal-ruins. The solved question already limits it per force.
local reward_ruin = function(player)
  local list = state.s.ruins.list
  local char = player.character
  if not char or #list == 0 then return false end
  local best, best_d
  local unresolved = false
  for _, ruin in pairs(list) do
    if not ruin.world and ruin.surface == char.surface_index then unresolved = true end
    if live_world(ruin) == char.surface then
      local dx, dy = ruin.x - char.position.x, ruin.y - char.position.y
      local d = dx * dx + dy * dy
      if not best_d or d < best_d then
        best, best_d = ruin, d
      end
    end
  end
  if not best then return false, unresolved end
  tag(player.force, char.surface, {x = best.x, y = best.y}, {type = "item", name = shared.item})
  return true
end

-- Q3: Sprocket's toolbox.
local reward_toolbox = function(player)
  local gifts = {{"repair-pack", 25}, {"electronic-circuit", 20}, {"iron-gear-wheel", 40}}
  local char = player.character
  for _, gift in pairs(gifts) do
    if prototypes.item[gift[1]] then
      local inserted = player.insert{name = gift[1], count = gift[2]}
      if inserted < gift[2] and char then
        char.surface.spill_item_stack{position = char.position, stack = {name = gift[1], count = gift[2] - inserted}}
      end
    end
  end
  return true
end

-- Adopt a legacy location only from a surviving object, never from a reused index.
local function camp_world(camp, line)
  if not camp then return end
  if not camp.world then
    local anchor = camp.capsule and camp.capsule.valid and camp.capsule or line and line.valid and line
    if anchor and anchor.surface.index == camp.surface then camp.world = anchor.surface end
  end
  return live_world(camp)
end

-- The camp: 400-700 tiles from the Axiom-6 (or the team's spawn), in a direction of its own.
local camp_position = function(force, surface)
  local f = memory.force_data(force)
  if f.camp then
    camp_world(f.camp, f.direction) -- a surviving capsule or direction line is sufficient evidence
    return f.camp -- never replace an unresolved legacy location on sight
  end
  local a6 = state.s.axiom6
  local legacy_husk = not a6.world and a6.husk and a6.husk.valid and a6.husk.surface.index == a6.surface and a6.husk
  local world = live_world(a6) or (legacy_husk and legacy_husk.surface)
  local origin = (a6.position and world == surface) and a6.position or force.get_spawn_position(surface)
  local angle = math.random() * 2 * math.pi
  local d = math.random(400, 700)
  f.camp = {surface = surface.index, world = surface,
            x = math.floor(origin.x + math.cos(angle) * d), y = math.floor(origin.y + math.sin(angle) * d),
            origin = {x = origin.x, y = origin.y}}
  return f.camp
end

local function draw_direction(force, camp)
  local surface = live_world(camp)
  if not surface then return end
  local o = camp.origin
  local to = {x = o.x + (camp.x - o.x) * 0.66, y = o.y + (camp.y - o.y) * 0.66}
  return rendering.draw_line{color = {0.95, 0.5, 0.75}, width = 4, from = o, to = to, surface = surface,
    forces = {force}, render_mode = "chart", dash_length = 6, gap_length = 4}
end

-- Q4: the direction: a line two thirds of the way on the map.
local reward_direction = function(player)
  local char = player.character
  local camp = camp_position(player.force, char and char.surface or player.surface)
  local line = draw_direction(player.force, camp)
  if not line then return false, not camp.world end
  memory.force_data(player.force).direction = line
  return true
end

local spawn_capsule = function(force, surface, camp)
  if camp.capsule then return camp.capsule.valid end -- do not issue a second set of gifts
  if not prototypes.entity[shared.capsule] then return false end
  local spot = surface.find_non_colliding_position(shared.capsule, {camp.x, camp.y}, 32, 1)
  if not spot then return end
  local capsule = surface.create_entity{name = shared.capsule, position = spot, force = "neutral", create_build_effect_smoke = false}
  if not (capsule and capsule.valid) then return false end
  local inventory = capsule.get_inventory(defines.inventory.chest)
  if not inventory or inventory.insert{name = shared.drawing, count = 1} ~= 1 then
    capsule.destroy() -- New empty container: the reward has not been published.
    return false
  end
  capsule.destructible = false
  camp.capsule = capsule
  camp.x, camp.y = spot.x, spot.y
  local gifts = {{"modular-armor", 1}, {"exoskeleton-equipment", 1}, {"solar-panel-equipment", 4}, {"repair-pack", 50}}
  for _, gift in pairs(gifts) do
    if prototypes.item[gift[1]] then
      inventory.insert{name = gift[1], count = gift[2], quality = prototypes.quality.uncommon and "uncommon" or "normal"}
    end
  end
  tag(force, surface, spot, {type = "item", name = shared.drawing}, "nan-e-case.q5-reward")
  return true
end

local camp_retry_ticks, camp_retry_limit = 300, 12
local function finish_camp(force, camp, surface, delayed)
  if not spawn_capsule(force, surface, camp) then return false end
  local f = memory.force_data(force)
  f.solved.q5 = f.solved.q5 or game.tick
  if delayed then changed(force) end
  return true
end

-- Q5 may request generation, but the solved flag and success message wait for an actual reward.
local reward_camp = function(player)
  local char = player.character
  local camp = camp_position(player.force, char and char.surface or player.surface)
  local surface = live_world(camp)
  if not surface then return false end
  camp.revealed, camp.tries, camp.retry = true, 0, nil
  local chunk = {math.floor(camp.x / 32), math.floor(camp.y / 32)}
  if surface.is_chunk_generated(chunk) then
    if finish_camp(player.force, camp, surface, false) then return true end
    camp.tries, camp.retry = 1, game.tick + camp_retry_ticks
  else
    surface.request_to_generate_chunks({camp.x, camp.y}, 1)
  end
  player.force.chart(surface, {{camp.x - 48, camp.y - 48}, {camp.x + 48, camp.y + 48}})
  return false
end

local rewards = {ore = reward_ore, ruin = reward_ruin, toolbox = reward_toolbox, direction = reward_direction, camp = reward_camp}

-- The case board: a version presented. Returns "solved", "pending", "wrong", "locked" or "closed".
memory.answer = function(player, q, option)
  local question = story.questions[q]
  if not question then return "closed" end
  local force = player.force
  local f = memory.force_data(force)
  local legacy_unplaced = q == "q5" and f.camp and f.camp.revealed and not f.camp.capsule and not f.epilogue
  if f.solved[q] and not legacy_unplaced then return "solved" end
  if not memory.question_open(force, q) then return "closed" end
  if legacy_unplaced and option ~= question.answer then return "pending" end
  if f.locked[q] and game.tick < f.locked[q] then
    tell(player, {"nan-e.case-locked", math.ceil((f.locked[q] - game.tick) / 60)}, {mood = "stern"})
    return "locked"
  end
  local data = state.s.players[player.index]
  if option ~= question.answer then
    f.locked[q] = game.tick + wrong_lock
    if data and data.status == "active" then
      speech.sound(data, shared.sounds.wrong)
    end
    tell(player, {"nan-e.case-wrong-" .. math.random(3)}, {mood = "worried"})
    changed(force)
    return "wrong"
  end
  if q == "q5" then f.solved[q] = nil else f.solved[q] = game.tick end
  f.locked[q] = nil
  if data and data.status == "active" then
    speech.sound(data, shared.sounds.solved)
  end
  tell(player, {"nan-e-case." .. q .. "-truth"}, {mood = "surprised", ticks = 1200})
  local ok, unresolved = rewards[question.reward](player)
  if unresolved then f.solved[q] = nil end
  if q ~= "q5" or not ok then
    tell(player, ok and {"nan-e-case." .. q .. "-reward"} or {"nan-e-case.reward-none"}, {mood = "happy", ticks = 600, silent = true})
  end
  changed(force)
  return not unresolved and (q ~= "q5" or ok) and "solved" or "pending"
end

memory.solved_count = function(force)
  local n = 0
  for _ in pairs(memory.force_data(force).solved) do
    n = n + 1
  end
  return n
end

-- ---------------------------------------------------------------- where the cards come from

-- Her search found a card? Not more often than once per search_gap a team, and only while the story lasts... and
-- then for tales, rarely.
memory.search_card = function(force)
  local f = memory.force_data(force)
  if game.tick - f.last_search_card < search_gap then return false end
  local id = memory.next(force)
  local chance = (id or f.count < story.total) and search_chance or search_chance / 3
  if math.random() >= chance then return false end
  f.last_search_card = game.tick
  return true
end

-- A wreck mined by hand may hold a card.
memory.on_player_mined = function(event)
  local entity = event.entity
  if not (entity and entity.valid and string.find(entity.name, "wreck", 1, true)) then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  local f = memory.force_data(player.force)
  if game.tick - f.last_mined_card < mined_gap or math.random() >= mined_chance then return end
  f.last_mined_card = game.tick
  event.buffer.insert{name = shared.card, count = 1}
  local data = state.s.players[player.index]
  if data and data.status == "active" then
    speech.sound(data, shared.sounds.card)
    speech.say(data, {"nan-e.card-mined"}, {mood = "happy", silent = true})
  end
end

-- paranoidal-ruins spawned a ruin: remember it (rewards) and perhaps hide a card in one of its chests.
memory.on_ruin_spawned = function(event)
  local surface = event.surface
  if not (surface and surface.valid and event.center) then return end
  local ruins = state.s.ruins
  local list = ruins.list
  list[#list + 1] = {surface = surface.index, world = surface, x = event.center.x, y = event.center.y, name = event.ruin_name}
  if #list > 300 then
    table.remove(list, 1)
  end
  if ruins.seeded >= ruin_cards_max or math.random() >= ruin_chance then return end
  local h = (event.half_size or 8) + 1
  local c = event.center
  local chests = {}
  for _, chest in pairs(surface.find_entities_filtered{area = {{c.x - h, c.y - h}, {c.x + h, c.y + h}}, type = "container", limit = 20}) do
    if chest.force.name ~= "player" then
      chests[#chests + 1] = chest
    end
  end
  if #chests == 0 then return end
  local chest = chests[math.random(#chests)]
  local inventory = chest.get_inventory(defines.inventory.chest)
  if inventory and inventory.insert{name = shared.card, count = 1} > 0 then
    ruins.seeded = ruins.seeded + 1
  end
end

local function retire_axiom6(a6, surface_name)
  if (a6.cards_due or 0) > 0 then
    a6.retired_site = {surface_index = a6.surface, surface_name = surface_name or a6.surface_name, position = a6.position,
                       force_index = a6.origin_force_index}
  end
  a6.surface, a6.surface_name, a6.world, a6.position, a6.husk, a6.hold = nil, nil, nil, nil, nil, nil
  -- Keep any unpaid remainder in the record; another world's hull is not its owner.
  a6.state = (a6.cards_due or 0) > 0 and "retired" or "none"
end

-- The husk and her two cards are separate receipts. Never retry what the hold has already accepted.
local function settle_axiom6(a6)
  local ship = a6.hold
  local world = live_world(a6)
  if not world then
    -- A saved invalid reference still proves this delivery was tied to a lost
    -- site. A legacy record with no world at all does not prove that.
    if a6.world then retire_axiom6(a6) end
    return
  end
  if ship and ship.valid and ship.surface == world then
    local inventory = ship.get_inventory(defines.inventory.chest)
    if inventory then a6.cards_due = a6.cards_due - inventory.insert{name = shared.card, count = a6.cards_due} end
    if a6.cards_due == 0 then a6.state, a6.hold = "placed", nil end
  else
    -- If the hold is gone but the site survives, leave the unpaid remainder at that same site.
    local ground = world.spill_item_stack{position = a6.position, stack = {name = shared.card, count = a6.cards_due},
      allow_belts = false, drop_full_stack = true, use_start_position_on_failure = false}
    for _, entity in ipairs(ground) do
      local stack = entity.valid and entity.stack
      if stack and stack.valid_for_read and stack.name == shared.card then
        a6.cards_due = math.max(0, a6.cards_due - stack.count)
      end
    end
    if a6.cards_due == 0 then a6.state, a6.hold = "released", nil end
  end
end

-- Every 300 ticks until the exact hold (or surviving site) accepts the full reward.
memory.poll_axiom6 = function()
  local a6 = state.s.axiom6
  if a6.state == "stocking" then settle_axiom6(a6); return end
  if a6.state ~= "searching" then return end
  if not prototypes.entity["bnl-old-expedition"] then
    a6.state = "none"
    return
  end
  for _, player in pairs(game.connected_players) do
    local char = player.character
    if char and char.valid then
      local ship = char.surface.find_entities_filtered{name = "bnl-old-expedition", position = char.position,
        radius = axiom6_radius, limit = 1}[1]
      if ship then
        local husk = memory.spawn_husk(ship.surface, {x = ship.position.x + 6, y = ship.position.y + 3}, player.force, "found", nil, 0.12)
        if not husk then return end
        a6.state, a6.cards_due, a6.hold = "stocking", 2, ship
        a6.surface, a6.world = ship.surface.index, ship.surface
        a6.surface_name = ship.surface.name
        a6.origin_force_index = player.force.index
        a6.position = {x = ship.position.x, y = ship.position.y}
        a6.husk = husk
        settle_axiom6(a6)
        return
      end
    end
  end
end

local function merge_camp(f, force, camp, line)
  if not camp then return end
  local world = camp_world(camp, line)
  if line and world then
    if line.valid then line.forces = {force} else line = draw_direction(force, camp) end
  end
  if not f.camp then
    f.camp, f.direction = camp, line
    return
  end
  if camp.revealed and not f.camp.revealed then
    f.camp, camp = camp, f.camp
    f.direction, line = line, f.direction
  end
  camp.direction = line
  f.extra_camps = f.extra_camps or {}
  f.extra_camps[#f.extra_camps + 1] = camp
end

function memory.merge(source_index, destination)
  local forces = state.s.forces
  local source = forces[source_index]
  if not source then return end
  local target = memory.force_data(destination)
  for id, tick in pairs(source.fragments) do
    if not target.fragments[id] then
      target.fragments[id], target.count = tick, target.count + 1
    end
  end
  if not target.last_fragment then target.last_fragment = source.last_fragment end
  for q, tick in pairs(source.solved) do target.solved[q] = target.solved[q] or tick end
  for q, tick in pairs(source.locked) do
    if not target.solved[q] then target.locked[q] = math.max(target.locked[q] or 0, tick) end
  end
  target.tales = target.tales + source.tales
  target.epilogue = target.epilogue or source.epilogue
  target.last_search_card = math.max(target.last_search_card, source.last_search_card)
  target.last_mined_card = math.max(target.last_mined_card, source.last_mined_card)
  local function keep_job(job)
    if not target.decrypting then target.decrypting = job; return end
    target.decrypt_queue = target.decrypt_queue or {}
    target.decrypt_queue[#target.decrypt_queue + 1] = job
  end
  if source.decrypting then keep_job(source.decrypting) end
  for _, job in ipairs(source.decrypt_queue or {}) do keep_job(job) end
  for _, entry in ipairs(source.pending_tags or {}) do
    local surface = live_world(entry)
    if surface then tag(destination, surface, entry.position, entry.icon, entry.notice)
    elseif not entry.world then keep_legacy_tag(target, entry) end
  end
  for _, entry in ipairs(source.legacy_pending_tags or {}) do keep_legacy_tag(target, entry) end
  merge_camp(target, destination, source.camp, source.direction)
  for _, camp in ipairs(source.extra_camps or {}) do merge_camp(target, destination, camp, camp.direction) end
  forces[source_index] = nil
  changed(destination)
end

local function retry_camp(force, camp, line, ready)
  if not (camp and camp.revealed and not camp.capsule) then return end
  if (camp.tries or 0) >= camp_retry_limit or game.tick < (camp.retry or 0) then return end
  local surface = camp_world(camp, line)
  if not surface or not ready(surface, camp) then return end
  camp.tries, camp.retry = (camp.tries or 0) + 1, game.tick + camp_retry_ticks
  finish_camp(force, camp, surface, true)
end

local function each_camp(fn)
  for force_index, f in pairs(state.s.forces) do
    local force = game.forces[force_index]
    if force and force.valid then
      if f.camp then fn(force, f.camp, f.direction) end
      for _, camp in ipairs(f.extra_camps or {}) do fn(force, camp, camp.direction) end
    end
  end
end

memory.on_chunk_generated = function(event)
  local area = event.area
  local function at_chunk(surface, camp)
    return surface == event.surface and camp.x >= area.left_top.x and camp.x < area.right_bottom.x
      and camp.y >= area.left_top.y and camp.y < area.right_bottom.y
  end
  each_camp(function(force, camp, line) retry_camp(force, camp, line, at_chunk) end)
end

function memory.poll_camps()
  local function generated(surface, camp)
    return surface.is_chunk_generated({math.floor(camp.x / 32), math.floor(camp.y / 32)})
  end
  each_camp(function(force, camp, line) retry_camp(force, camp, line, generated) end)
end

-- Retire world-bound locations before an index can address another world.
function memory.on_surface_retiring(index)
  local s = state.s
  if not s then return end
  local world = game.get_surface(index)
  if not world then return end
  local function erase(rows, camps)
    for i = #(rows or {}), 1, -1 do
      local row = rows[i]
      local owner = camps and camp_world(row, row.direction) or row.world
      if owner == world then
        local line = row.direction
        if line and line.valid then line.destroy() end
        table.remove(rows, i)
      end
    end
  end
  for _, f in pairs(s.forces) do
    if f.camp and camp_world(f.camp, f.direction) == world then
      if f.direction and f.direction.valid then f.direction.destroy() end
      if f.camp.revealed and not f.camp.capsule and not f.epilogue then f.solved.q5 = nil end
      f.camp, f.direction = nil, nil
    end
    erase(f.extra_camps, true)
    erase(f.pending_tags)
  end
  erase(s.ruins.list)
  local a6 = s.axiom6
  if a6.world == world or (not a6.world and a6.husk and a6.husk.valid and a6.husk.surface == world) then
    a6.surface = index
    retire_axiom6(a6, world.name)
  end
end

-- The camp's box opened: the colony's letter.
memory.on_gui_opened = function(event)
  local entity = event.entity
  if not (entity and entity.valid and entity.name == shared.capsule) then return end
  local player = game.get_player(event.player_index)
  if not (player and player.valid) then return end
  local f = state.s.forces[player.force.index]
  if not (f and f.solved.q5) then return end
  local owned = f.camp and f.camp.capsule == entity
  if not owned then
    for _, camp in ipairs(f.extra_camps or {}) do if camp.capsule == entity then owned = true; break end end
  end
  if not owned then return end
  local force_index, surface_index, unit_number = player.force.index, entity.surface.index, entity.unit_number
  if f.epilogue then
    script.raise_event(memory_stage_event, {force_index = force_index, surface_index = surface_index,
      entity_unit_number = unit_number, success = true, stage = "epilogue", epilogue_tick = f.epilogue, reconfirmed = true})
    return
  end
  f.epilogue = game.tick
  local data = state.s.players[player.index]
  if data and data.status == "active" then
    speech.sound(data, shared.sounds.lullaby)
  end
  tell(player, {"nan-e-case.epilogue"}, {mood = "happy", ticks = 1800, chat = true})
  tell(player, {"nan-e.epilogue-after"}, {mood = "glitch", ticks = 600, silent = true})
  changed(player.force)
  script.raise_event(memory_stage_event, {force_index = force_index, surface_index = surface_index,
    entity_unit_number = unit_number, success = true, stage = "epilogue", epilogue_tick = f.epilogue})
end

-- Every 60 ticks: near the camp she notices the box; a minute after a distress beacon, the BnL update knocks.
memory.poll_players = function()
  for _, data in pairs(state.s.players) do
    local player = game.get_player(data.player_index)
    if player and data.status == "active" and data.unit and data.unit.valid then
      if data.sos_line and game.tick >= data.sos_line then
        data.sos_line = nil
        speech.sound(data, shared.sounds.glitch)
        speech.say(data, {"nan-e.sos-blocked"}, {mood = "glitch", ticks = 600, silent = true})
      end
      local f = memory.force_data(player.force)
      local camp = f.camp
      if camp and camp.capsule and camp.capsule.valid and not f.epilogue and not data.camp_seen
        and data.unit.surface == camp.capsule.surface then
        local p = data.unit.position
        if (p.x - camp.x) ^ 2 + (p.y - camp.y) ^ 2 < 400 then
          data.camp_seen = true
          speech.say(data, {"nan-e.camp-found"}, {mood = "worried", ticks = 600})
        end
      end
    end
  end
end

-- start-bnl's distress beacon built: the BnL "update" knocks at her head again.
memory.on_beacon_built = function(event)
  local player = event.player_index and game.get_player(event.player_index)
  if not player then return end
  local data = state.s.players[player.index]
  if data and data.status == "active" then
    data.sos_line = game.tick + minute
  end
end

memory.spawn_husk = nil   -- set by control.lua (nanny.spawn_husk; memory loads before nanny)

return memory
