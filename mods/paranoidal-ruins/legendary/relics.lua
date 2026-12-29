-- Runtime of relic buildings (rewards of legendary ruins). Relics whose effect needs a script
-- are registered when built; the rest are plain prototypes (see prototypes/legendary.lua).
local F = require("legendary.feats")
local album = require("scripts.album")
local actions = require("legendary.relic-actions")
local power = require("legendary.relic-power")

local R = {}
local GATE = "pd-relic-forerunner-gate"
local OBELISK, DRILL = "pd-relic-sun-obelisk", "pd-relic-deep-drill"

function R.activate(event) actions.activate(event, R) end

function R.reward_name(name)
  if name == "pd-relic-hephaestus-blast" then return "pd-relic-hephaestus-forge" end
  if name:sub(1, #R.PREFIX) == R.PREFIX then
    if name ~= "pd-relic-prism-beam" then return name end
  elseif name:match("^hero%-turret%-%d+%-for%-pd%-relic%-knuckle$") then
    return "pd-relic-knuckle"
  end
end
-- Membership only: current force, position and surface are read at traversal.
-- Rebuilt lazily on load; never persist an extra index of LuaObjects.
local gate_ring

R.PREFIX = "pd-relic-"
local RESCUE_EVERY = 60 * 60 * 30 -- rescue beacon: one supply pod per 30 minutes

-- Relics with scripted effects: interval in ticks (0 = event driven only).
R.SCRIPTED = {
  ["pd-relic-minelayer"] = 600,
  [OBELISK] = 60,
  [DRILL] = 60,
  ["pd-relic-forerunner-gate"] = 0,
  ["pd-relic-time-anchor"] = 0,
  ["pd-relic-themis-scales"] = 300,
  ["pd-relic-champion-banner"] = 120,
  ["pd-relic-healing-spring"] = 60,
  ["pd-relic-hammer"] = 1800,
  ["pd-relic-rescue-beacon"] = 3600,
  ["pd-relic-star-telescope"] = 36000,
  ["pd-relic-funeral-bell"] = 0,
  ["pd-relic-eternal-spring"] = 60,
}

-- Predict a check, never a delivery. on_tick samples on the 60-tick grid,
-- not on the exact placement tick. A rescue check must also pass next_drop.
function R.next_check(r, now)
  local period = R.SCRIPTED[r.name]
  if not period or period == 0 then return end
  local start = math.ceil(r.born/60)*60
  local n = math.max(1, math.floor((now-start)/period)+1)
  if r.name == "pd-relic-rescue-beacon" then
    n = math.max(n, math.ceil(((r.next_drop or r.born+RESCUE_EVERY)-start)/period))
  end
  return start+n*period
end

function R.names()
  local list = {}
  for name in pairs(R.SCRIPTED) do list[#list + 1] = name end
  table.sort(list)
  return list
end

local function state()
  local L = storage.legend
  L.relics = L.relics or {}
  L.relic_reg = L.relic_reg or {}
  L.anchor_ready = L.anchor_ready or {}
  return L
end

-- A destruction registration is stable for the body's lifetime. False marks a handled
-- body with no ticking relic (including a refused body still waiting for a robot).
function R.claim_build(entity)
  local L = state()
  local reg = script.register_on_object_destroyed(entity)
  if L.relic_reg[reg] ~= nil then return end
  -- A repeated notification can also repair the reverse link of a live
  -- record. Never restart its timer or report the same construction again.
  local id = entity.unit_number
  if id and L.relics[id] and L.relics[id].entity == entity then
    L.relic_reg[reg] = id
    return
  end
  L.relic_reg[reg] = false
  return reg
end

function R.on_built(entity, reg, cloned, source)
  if not R.SCRIPTED[entity.name] then return end
  local L = storage.legend
  local id = entity.unit_number
  L.relics[id] = { entity = entity, name = entity.name, born = game.tick }
  if source and source.valid then actions.clone(L.relics[id], L.relics[source.unit_number]) end
  if entity.name == GATE then gate_ring = nil end
  -- the first supply pod 30 minutes after placing too: rebuilding the beacon gives no early pod
  if entity.name == "pd-relic-rescue-beacon" then L.relics[id].next_drop = game.tick + RESCUE_EVERY end
  L.relic_reg[reg] = id
  if not cloned and entity.name == "pd-relic-star-telescope" then
    L.relics[id].sightings = R.telescope(entity, true)
  end
end

-- Any relic built (scripted or not) is reported to other mods.
function R.count_built(entity)
  F.force(entity.force, "relic-built", { member = R.reward_name(entity.name) })
end

function R.on_died(entity)
  local reward = entity and entity.valid and R.reward_name(entity.name)
  if reward then
    F.force(entity.force, "relic-died", { member = reward })
  end
end

function R.on_object_destroyed(event)
  local L = storage.legend
  local id = L and L.relic_reg and L.relic_reg[event.registration_number]
  if id == nil then return end
  L.relic_reg[event.registration_number] = nil
  if id then
    if L.relics[id] and L.relics[id].name == GATE then gate_ring = nil end
    L.relics[id] = nil
  end
end

local function by_number(a, b) return a.unit_number < b.unit_number end

local function of_force(name, force_index, surface_index)
  local out = {}
  local L = storage.legend
  for _, r in pairs(L and L.relics or {}) do
    if r.name == name and r.entity.valid and r.entity.force.index == force_index
      and (surface_index == nil or r.entity.surface_index == surface_index) then
      out[#out + 1] = r.entity
    end
  end
  table.sort(out, by_number)
  return out
end

function R.on_forces_merged(event)
  local L = storage.legend
  local ready = L and L.anchor_ready
  local deadline = ready and ready[event.source_index]
  if deadline then
    local dest = event.destination.index
    ready[dest] = math.max(ready[dest] or 0, deadline)
    ready[event.source_index] = nil
  end
end

-- Minelayer: plants land mines from its inventory around itself, and makes one itself every minute.
local MINES = { "land-mine", "bob-poison-mine", "bob-slowdown-mine", "bob-distractor-mine" }
function R.mine_count(e)
  return e.surface.count_entities_filtered({ position = e.position, radius = 14, type = "land-mine", force = e.force, limit = 24 })
end
local function supported_mine(name)
  local item = prototypes.item[name]
  local entity = item and item.place_result
  return entity and entity.name == name and entity.type == "land-mine"
end

function R.mine_names()
  local ordered = {}
  for _, name in ipairs(MINES) do
    if supported_mine(name) then ordered[#ordered+1] = name end
  end
  return ordered
end

function R.mine_types()
  local ordered = R.mine_names()
  for i, name in ipairs(ordered) do ordered[i] = "[item=" .. name .. "]" end
  return table.concat(ordered, " → ")
end

function R.mine_stock(inv, selected)
  local names = {}
  for _, content in ipairs(inv.get_contents()) do
    if not names[content.name] then names[content.name] = content end
  end
  for _, mine in ipairs(MINES) do
    if (not selected or mine == selected) and names[mine] and supported_mine(mine) then return names[mine] end
  end
end

local function minelayer(r)
  local e = r.entity
  local surface = e.surface
  if R.mine_count(e) >= 24 then return end
  local inv = e.get_inventory(defines.inventory.chest)
  local stock = R.mine_stock(inv, r.mine)
  if not stock and r.mine and r.mine ~= "land-mine" then return end
  r.cycles = (r.cycles or 0) + 1
  if not stock and r.cycles % 6 ~= 0 then return end
  local name, quality = stock and stock.name or "land-mine", stock and stock.quality
  if not prototypes.entity[name] or prototypes.entity[name].type ~= "land-mine" then return end
  r.mine_failed = true
  for _ = 1, 12 do
    local a, d = math.random() * 2 * math.pi, 5 + math.random() * 9
    local pos = { x = e.position.x + math.cos(a) * d, y = e.position.y + math.sin(a) * d }
    if surface.can_place_entity({ name = name, position = pos, force = e.force }) then
      local mine = surface.create_entity({ name = name, position = pos, force = e.force, quality = quality })
      if mine then
        -- Publish the build only after pairing it with the paid grade (or the free cycle).
        if stock and inv.remove({ name = name, count = 1, quality = quality }) ~= 1 then
          mine.destroy()
        else
          r.mine_failed = nil
          script.raise_script_built({ entity = mine })
        end
        return
      end
    end
  end
end

-- 2.1: LuaItemStack.item is the engine's reference to additional item
-- data (tags, grid, contents, used tools, etc.). A new name/count stack
-- cannot carry it. Never offer damaged or perishable goods either.
function R.exchangeable(stack)
  if not stack.valid_for_read or stack.item or stack.health ~= 1 or stack.spoil_tick ~= 0 then return false end
  -- A partly used first item must not be rounded up when its stack is
  -- replaced. Compare tools against their own grade, not normal quality.
  if stack.is_ammo then return stack.ammo == stack.prototype.magazine_size end
  if stack.is_tool then return stack.durability == stack.prototype.get_durability(stack.quality) end
  return true
end

local function matches(stack, content)
  return stack.valid_for_read and stack.name == content.name and stack.quality.name == content.quality
    and R.exchangeable(stack)
end

local function spend(inv, content, count, last)
  -- The synchronous exchange has counted these exact inputs, and a standard output
  -- cannot merge into them. Do not copy or reconstruct a partially retained stack.
  for i = 1, last do
    if count == 0 then break end
    local stack = inv[i]
    if matches(stack, content) then
      local take = math.min(count, stack.count)
      if take == stack.count then stack.clear() else stack.count = stack.count - take end
      count = count - take
    end
  end
end

-- A stack setter alone does not establish that the slot filter admits a new
-- normal output. Have the engine evaluate its ItemFilter, including equal-level
-- defect qualities; never empty an actual input just to probe the destination.
local function accepts(inv, i, trial)
  local filter = inv.supports_filters() and inv.get_filter(i)
  return not filter or trial.get_item_count_filtered(filter) > 0
end

local function offer_normal(inv, last, name, wanted)
  if wanted <= 0 then return 0 end
  -- Even an unfiltered chest can contain a special pile of this name.
  local trial = game.create_inventory(1)
  local cap, made = prototypes.item[name].stack_size, 0
  -- First compatible existing piles, then empty accessible slots only.
  for pass = 1, 2 do
    for i = 1, last do
      if made == wanted then break end
      local dst = inv[i]
      if (pass == 2 and not dst.valid_for_read) or (pass == 1 and dst.valid_for_read and
          dst.name == name and dst.quality.name == "normal" and dst.count < cap and R.exchangeable(dst)) then
        local n = math.min(cap, wanted - made)
        if trial[1].set_stack({name = name, quality = "normal", count = n}) and accepts(inv, i, trial) then
          dst.transfer_stack(trial[1], n)
          made = made + n - (trial[1].valid_for_read and trial[1].count or 0)
        end
      end
    end
  end
  trial.destroy()
  return made
end

local function replace_with_normal(inv, i, output)
  local slot = inv[i]
  if not slot.can_set_stack(output) then return false end
  if inv.supports_filters() and inv.get_filter(i) then
    local probe = game.create_inventory(1)
    local ok = probe[1].set_stack({name = output.name, quality = "normal", count = 1}) and accepts(inv, i, probe)
    probe.destroy()
    if not ok then return false end
  end
  return slot.set_stack(output)
end

-- Scales of Themis: k+1 items of defect grade -k become one standard item.
function R.trade_size(quality)
  local grade = tonumber((quality or ""):match("^ic%-defect%-([1-5])$"))
  if grade then return grade+1 end
end
local function scales(r)
  r.last_made, r.last_blocked = 0, 0
  local inv = r.entity.get_inventory(defines.inventory.chest)
  for _, content in ipairs(inv.get_contents()) do
    if not inv.valid then return end
    local need = R.trade_size(content.quality)
    if need then
      local last = inv.supports_bar() and inv.get_bar() - 1 or #inv
      local count = 0
      for i = 1, last do if matches(inv[i], content) then count = count + inv[i].count end end
      local batches = math.floor(count / need)
      local made = offer_normal(inv, last, content.name, batches)
      if batches > 0 then
        spend(inv, content, made * need, last)
        local left = batches - made
        -- A complete exchange can also make room by consuming an entire input slot.
        -- Replace that slot atomically; never debit a partial stack speculatively.
        for i = 1, last do
          if left == 0 then break end
          local stack = inv[i]
          if matches(stack, content) then
            local count = stack.count
            local trade = math.ceil(count / need)
            local output = { name = content.name, quality = "normal", count = trade }
            if trade <= left and replace_with_normal(inv, i, output) then
              spend(inv, content, trade * need - count, last)
              made, left = made + trade, left - trade
            end
          end
        end
        -- A debit can also have opened ordinary room in another slot.
        if left > 0 then
          local extra = offer_normal(inv, last, content.name, left)
          spend(inv, content, extra * need, last)
          made = made + extra
        end
        -- Only the final shortfall is blocked: the input slot itself may
        -- have accepted the entire output. Log no hypothetical exchanges.
        r.last_blocked = r.last_blocked + (batches - made)
        if made > 0 then
          r.last_made = r.last_made + made
          album.exchanged(r.entity.force, content, made * need, made)
          F.force(r.entity.force, "themis", { member = r.name, amount = made * need })
        end
      end
    end
  end
end

local REPAIR_TYPES = { "ammo-turret", "electric-turret", "fluid-turret", "artillery-turret", "turret", "wall", "gate" }
local function banner(r)
  local e, helped = r.entity, 0
  -- Lamps never enter REPAIR_TYPES: nearby banners cannot heal each other.
  if game.tick >= (r.repair_after or 0) and e.health < e.max_health then
    e.health = math.min(e.max_health, e.health + e.max_health * 0.03)
    helped = 1
  end
  for _, t in pairs(e.surface.find_entities_filtered({ position = e.position, radius = 24, force = e.force, type = REPAIR_TYPES })) do
    if t.valid and t.health and t.health < t.max_health then
      t.health = math.min(t.max_health, t.health + t.max_health * 0.03)
      helped = helped + 1
    end
  end
  r.helped = helped
end

local function spring(r)
  local e, helped = r.entity, 0
  for _, c in pairs(e.surface.find_entities_filtered({ position = e.position, radius = 12, type = "character" })) do
    if c.valid and c.health and not e.force.is_enemy(c.force) and c.health < c.max_health then
      c.health = math.min(c.max_health, c.health + 25)
      helped = helped + 1
    end
  end
  r.helped = helped
end

local function hammer(r)
  local e = r.entity
  r.refused = nil
  if prototypes.item["artillery-shell"] and e.get_item_count("artillery-shell") < 5 then
    r.refused = e.insert({ name = "artillery-shell", count = 1 }) == 0
  end
end

local POD_GOODS = {
  { "iron-plate", 50, 150 }, { "copper-plate", 50, 150 }, { "steel-plate", 10, 40 },
  { "electronic-circuit", 10, 40 }, { "iron-gear-wheel", 20, 60 }, { "firearm-magazine", 20, 60 },
  { "piercing-rounds-magazine", 10, 30 }, { "repair-pack", 10, 30 }, { "raw-fish", 5, 15 },
  { "coal", 50, 150 }, { "stone-brick", 50, 100 }, { "engine-unit", 2, 8 }, { "explosives", 10, 30 },
}
local function rescue(r)
  -- Older records may predate next_drop initialization; use their placement tick,
  -- not zero, without resetting any timer already stored in the save.
  if game.tick < (r.next_drop or (r.born + RESCUE_EVERY)) then return end
  r.next_drop = game.tick + RESCUE_EVERY
  r.landed, r.pod = false, nil
  local e = r.entity
  local surface = e.surface
  local pos = surface.find_non_colliding_position("crash-site-chest-1", {
    x = e.position.x + math.random(-6, 6), y = e.position.y + math.random(-6, 6) }, 10, 0.5)
  if not pos then return end
  local pod = surface.create_entity({ name = "crash-site-chest-1", position = pos, force = "neutral" })
  if not pod then return end
  r.landed, r.pod = true, pod
  for _ = 1, 4 do
    local g = POD_GOODS[math.random(#POD_GOODS)]
    if prototypes.item[g[1]] then pod.insert({ name = g[1], count = math.random(g[2], g[3]) }) end
  end
  surface.create_entity({ name = "big-explosion", position = pos })
  e.force.print({ "pd-legendary-relic.rescue-drop", string.format("[gps=%d,%d,%s]", math.floor(pos.x), math.floor(pos.y), surface.name) })
end

-- Star telescope: shows the owner force every legendary ruin of its surface.
function R.telescope(entity, announce)
  local L = storage.legend
  local count, new, known_open, outstanding = 0, 0, 0, 0
  local force, surface = entity.force, entity.surface
  local index = surface.index
  for _, site in pairs(L.sites) do
    if not site.parent and not site.forced and site.surface == index and site.state ~= "waiting"
        and site.state ~= "lost" and not site.unavailable then
      count = count + 1
      if announce and site.portal and site.found[force.index] then
        if site.state == "dormant" then known_open = known_open + 1 end
        -- A legacy manifest can still live only in its original hall.
        local room = not site.cargo and L.sites[site.room]
        local cargo = site.cargo or room and room.parent == site.id and not room.forced and room.cargo
        if cargo and cargo.teams[force.index] and cargo.pending and #cargo.pending > 0 then outstanding = outstanding + 1 end
      end
      local tag = site.tags[force.index]
      local known = (tag and tag.valid) or (site.tag_wait and site.tag_wait[force.index])
      if not site.found[force.index] and not known then
        new = new + 1
        site.tag_wait = site.tag_wait or {}
        site.tag_wait[force.index] = site.state == "ruined" and "signal-skull"
          or site.state == "solved" and "signal-unlock" or "signal-lock"
        L.tags_pending = true
        force.chart(surface, {
          { site.x - site.half - 32, site.y - site.half - 32 }, { site.x + site.half + 32, site.y + site.half + 32 } })
      end
    end
  end
  if new > 0 then force.print({ "pd-legendary-relic.telescope", count })
  elseif announce then
    -- Keep the periodic sweep quiet. Installation with no new target still
    -- gives the owner a useful reminder without charting any extra terrain.
    force.print({ "pd-hall.scope-quiet", known_open, outstanding })
  end
  return new
end

local HANDLERS = {
  ["pd-relic-minelayer"] = minelayer,
  ["pd-relic-themis-scales"] = scales,
  ["pd-relic-champion-banner"] = banner,
  ["pd-relic-healing-spring"] = spring,
  ["pd-relic-hammer"] = hammer,
  ["pd-relic-rescue-beacon"] = rescue,
  ["pd-relic-star-telescope"] = function(r) r.sightings = R.telescope(r.entity) end,
  ["pd-relic-eternal-spring"] = actions.flow,
  [DRILL] = power.drill,
}

-- Older saves registered passive relics as false (or not at all). Bind only
-- the two new scripted types once, without replaying construction or rewards.
local function adopt(L)
  for _, surface in pairs(game.surfaces) do
    for _, e in pairs(surface.find_entities_filtered{name = {OBELISK, DRILL}}) do
      local id = e.unit_number
      if not L.relics[id] and not e.to_be_deconstructed() then
        R.on_built(e, script.register_on_object_destroyed(e), true)
      end
    end
  end
  L.local_relics = true
end

function R.on_tick(tick)
  if tick % 60 ~= 0 or not storage.legend then return end
  local L = storage.legend
  if not L.local_relics then adopt(state()) end
  if L.bell_squads and next(L.bell_squads) then actions.squads(L, tick) end
  if not L.relics then return end
  local covered
  for id, r in pairs(L.relics) do
    if not r.entity.valid then
      if r.name == GATE then gate_ring = nil end
      L.relics[id] = nil
    elseif r.name == OBELISK then
      covered = covered or {}
      power.obelisk(r, covered)
    else
      if r.ready_at then actions.release(r, tick) end
      local interval = R.SCRIPTED[r.name]
      local handler = HANDLERS[r.name]
      -- A placement between sweeps is also in the modulo window at age
      -- 1..59. It must not earn a free cycle (especially on repeated rebuilds).
      if handler and interval > 0 then
        local age = tick - r.born
        if age >= interval and age % interval < 60 then handler(r) end
      end
    end
  end
end

-- Forerunner gates: stepping on one sends the player to the next gate of the force (ring order).
local gate_moving, moving_vehicles = {}, {}

local function other_rider(vehicle, player, char)
  if vehicle.type ~= "car" and vehicle.type ~= "spider-vehicle" then return end
  local rider = vehicle.get_driver()
  if rider == player or rider == char then rider = vehicle.get_passenger() end
  if not (rider and rider.valid) then return end
  if rider.object_name == "LuaEntity" then
    if rider.type ~= "character" then return end
    rider = rider.player
  end
  if rider and rider.valid and rider ~= player and rider.physical_vehicle == vehicle then return rider end
end

-- A blocked landing neither earns a traversal nor consumes the rider's
-- cooldown. Suppress repeated movement messages at this particular exit.
local function blocked(player, record, target)
  if not (record and target.valid) then return end
  if record.blocked_target == target.unit_number and game.tick-record.blocked_at < 300 then return end
  record.blocked_target, record.blocked_at = target.unit_number, game.tick
  local at = target.position
  local gps = string.format("[gps=%d,%d,%s]", math.floor(at.x), math.floor(at.y), target.surface.name)
  player.print({ "pd-service.blocked", gps }, { sound=defines.print_sound.never })
end

function R.on_player_changed_position(player)
  local L = storage.legend
  if not (L and L.relics) or not next(L.relics) or gate_moving[player.index] then return end
  local char = player.character
  if not (char and char.valid) then return end
  local last = L.gate_cooldown and L.gate_cooldown[player.index]
  if last and game.tick - last < 120 then return end
  if not gate_ring then
    gate_ring = {}
    for _, r in pairs(L.relics) do
      if r.name == GATE and r.entity.valid then gate_ring[#gate_ring + 1] = r.entity end
    end
    table.sort(gate_ring, by_number)
  end
  if #gate_ring < 2 then return end
  local pos, surface, force = char.position, char.surface_index, player.force
  local source, first, target
  for _, gate in ipairs(gate_ring) do
    if gate.valid and gate.surface_index == surface and gate.force == force then
      if source then target = gate; break end
      first = first or gate
      local gp = gate.position
      if math.abs(gp.x - pos.x) < 0.9 and math.abs(gp.y - pos.y) < 0.9 then source = gate end
    end
  end
  if not source then return end
  target = target or first
  if source == target then return end
  local at = target.position
  local mover = player.physical_vehicle or char
  local record = L.relics[source.unit_number]
  local dest = target.surface.find_non_colliding_position(mover.name, { x = at.x, y = at.y + 1.6 }, 4, 0.5)
  if not dest then return blocked(player,record,target) end
  -- A vehicle move may report a second passenger before the pilot returns.
  local body = mover ~= char and mover.unit_number
  if body and moving_vehicles[body] then return end
  local companion = body and other_rider(mover, player, char)
  local id = player.index
  gate_moving[id] = true
  if body then moving_vehicles[body] = true end
  local moved = mover.teleport(dest)
  if body then moving_vehicles[body] = nil end
  gate_moving[id] = nil
  if not moved then return blocked(player,record,target) end
  if record then record.blocked_at, record.blocked_target = nil, nil end
  L.gate_cooldown = L.gate_cooldown or {}
  L.gate_cooldown[id] = game.tick
  -- The vehicle guard ends with teleport(). A subsequent position event
  -- from the other seat must not send both riders through the next gate.
  if companion and companion.valid and mover.valid and companion.physical_vehicle == mover then
    L.gate_cooldown[companion.index] = game.tick
  end
  if target.valid then target.surface.create_entity({ name = "spark-explosion", position = dest }) end
  F.player(player, "gate", { member = "pd-relic-forerunner-gate" })
end

-- Time anchor: on death the character's belongings are pulled into the force's anchor.
local CHARACTER_INVENTORIES = { "character_main", "character_guns", "character_ammo", "character_armor", "character_trash" }
local function selected_anchor(player, surface_index)
  local L = storage.legend
  if not (L and L.relics) then return end
  local anchors = of_force("pd-relic-time-anchor", player.force.index, nil)
  local anchor = anchors[1]
  for _, a in ipairs(anchors) do
    if a.surface_index == surface_index then anchor = a; break end
  end
  return anchor, L.anchor_ready and L.anchor_ready[player.force.index] or 0
end

local function carried(char, free)
  local stacks, first = 0, nil
  for _, key in ipairs(CHARACTER_INVENTORIES) do
    local inv = char.get_inventory(defines.inventory[key])
    if inv then
      for i = 1, #inv do
        local item = inv[i]
        if item.valid_for_read then
          stacks = stacks + 1
          if free and stacks > free and not first then
            first = { "", "[item=" .. item.name .. "] ", item.prototype.localised_name, " × ", item.count,
              " · ", item.quality.localised_name }
          end
        end
      end
    end
  end
  return stacks, first
end

-- Conservative, on demand only. No cloned blueprints/equipment, simulated
-- transfers or reservations. Merging and matching filters can help at death.
function R.anchor_summary(player, surface_index)
  local char = player.character
  if not (char and char.valid) then return end
  local anchor, ready = selected_anchor(player, surface_index)
  if not anchor then return end
  if game.tick < ready then return { "pd-legendary-relic.anchor-charging", math.ceil((ready-game.tick)/3600) } end
  local inv = anchor.get_inventory(defines.inventory.chest)
  local free = inv.count_empty_stacks(false, false)
  local n, first = carried(char, free)
  local gps = string.format("[gps=%d,%d,%s]", math.floor(anchor.position.x), math.floor(anchor.position.y), anchor.surface.name)
  return { "", { "pd-anchor.preview", gps, free, n }, first and { "pd-anchor.risk", first } or "" }
end

function R.anchor_command(command)
  local p = command.player_index and game.get_player(command.player_index)
  if p then p.print(R.anchor_summary(p, p.physical_surface_index) or { "pd-anchor.absent" }) end
end

function R.on_pre_player_died(player)
  local char = player.character
  if not (char and char.valid) then return end
  local L = storage.legend
  local anchor, ready = selected_anchor(player, char.surface_index)
  if not anchor then return end
  L.anchor_ready = L.anchor_ready or {}
  if game.tick < ready then
    player.print({ "pd-legendary-relic.anchor-charging", math.ceil((ready - game.tick) / 3600) })
    return
  end
  local store = anchor.get_inventory(defines.inventory.chest)
  local moved = 0
  for _, inv_name in ipairs(CHARACTER_INVENTORIES) do
    local inv = char.get_inventory(defines.inventory[inv_name])
    if inv then
      for i = 1, #inv do
        local stack = inv[i]
        if stack.valid_for_read then
          -- Existing stacks and compatible filtered slots can accept items even
          -- when no unfiltered empty slot remains. Charge for actual transfers.
          moved = moved + store.transfer_from_stack(stack)
        end
      end
    end
  end
  local remaining = carried(char)
  if remaining > 0 then
    L.anchor_left = L.anchor_left or {}
    L.anchor_left[player.index] = { stacks = remaining, surface = char.surface_index, position = char.position }
  end
  if moved > 0 then
    L.anchor_ready[player.force.index] = game.tick + 60 * 60 * 20
    F.player(player, "anchor", { member = "pd-relic-time-anchor" })
    local gps = string.format("[gps=%d,%d,%s]", math.floor(anchor.position.x), math.floor(anchor.position.y), anchor.surface.name)
    local name = player.name
    player.force.print(name ~= "" and { "pd-legendary-relic.anchor-saved", name, gps }
      or { "pd-legendary-relic.anchor-saved-anonymous", gps })
  end
end

-- Funeral bell: a respawned player appears next to the force's bell on the same surface.
function R.on_player_respawned(player)
  local char = player.character
  if not (char and char.valid) then return end
  local L = storage.legend
  local left = L and L.anchor_left and L.anchor_left[player.index]
  if left then
    L.anchor_left[player.index] = nil
    local where = game.get_surface(left.surface)
    if where then
      local gps = string.format("[gps=%d,%d,%s]", math.floor(left.position.x), math.floor(left.position.y), where.name)
      player.print({ "pd-anchor.left", left.stacks, gps })
    end
  end
  local bell = of_force("pd-relic-funeral-bell", player.force.index, char.surface_index)[1]
  if not bell then return end
  local dest = bell.surface.find_non_colliding_position(char.name, { x = bell.position.x, y = bell.position.y + 2 }, 8, 0.5)
  if dest and char.teleport(dest, bell.surface) then
    player.print({ "pd-legendary-relic.bell" })
    F.player(player, "bell", { member = "pd-relic-funeral-bell" })
  end
end

-- Persisted legacy-record fixtures are available only in the isolated regression profile.
if script.active_mods["pd-port21-diag"] then
  remote.add_interface("paranoidal-relics-test", {
    set = function(entity, values)
      assert(entity and entity.valid and entity.name == "pd-relic-rescue-beacon")
      local r = assert(state().relics[entity.unit_number], "маяк не зарегистрирован")
      if values.born ~= nil then r.born = values.born end
      if values.next_drop ~= nil then r.next_drop = values.next_drop or nil end
    end,
    get = function(entity)
      local r = entity and entity.valid and storage.legend and storage.legend.relics[entity.unit_number]
      return r and {born = r.born, next_drop = r.next_drop, entity = r.entity} or nil
    end,
  })
end

return R
