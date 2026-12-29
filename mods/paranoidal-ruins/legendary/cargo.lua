-- One manifest per expedition. The preview has no side effects; confirmation fixes
-- the actual stacks. A room, a player and a physical chest are NOT reward IDs.
local C = require("legendary.config")
local P = require("legendary.plan")
local salvage = require("legendary.salvage")
local album = require("scripts.album")
local M = {}

M.categories = { "arms", "gear", "modules", "industry" }

-- A missing finds block denotes an old two-shipment agreement, even in a trial.
function M.required(offer)
  return offer.finds and offer.finds.tier == "trial" and 1 or 2
end

local function usable(name)
  local item = prototypes.item[name]
  return item and not item.hidden
end

local function knows(force, name)
  local r = force.recipes[name]
  return r and r.enabled and not r.hidden and usable(name)
end

local function add(out, name, count, quality)
  if usable(name) then out[#out + 1] = { name = name, count = count, quality = quality } end
end

-- A mod can keep a recipe ID but replace its output.
local function known_product(force, name)
  if not knows(force, name) then return false end
  for _, product in ipairs(force.recipes[name].products) do
    if product.type == "item" and product.name == name then return true end
  end
  return false
end

-- The actual 2.1 line starts below yellow, and uses turbo- (not bob-turbo-).
-- Aliases are peers, not additional quality steps. Only quote one step ahead.
local SERIES = { [0] = { "bob-basic-" }, { "" }, { "fast-" }, { "express-" },
  { "turbo-", "bob-turbo-" }, { "bob-ultimate-" } }

local function complete(prefix)
  local belt
  for _, suffix in ipairs({ "transport-belt", "underground-belt", "splitter" }) do
    local name = prefix .. suffix
    local e = usable(name) and prototypes.item[name].place_result
    if not e or e.type ~= suffix then return false end
    if belt and e.belt_speed ~= belt.belt_speed then return false end
    if suffix == "transport-belt" then belt = e
    elseif suffix == "underground-belt" and belt.related_underground_belt
        and belt.related_underground_belt.name ~= e.name then return false end
  end
  return true
end

local function belts(force, rng)
  local best = 0
  for i = 1, #SERIES do
    for _, prefix in ipairs(SERIES[i]) do
      if known_product(force, prefix .. "transport-belt") then best = i end
    end
  end
  local rank = math.max(1, best)
  for i = math.min(#SERIES, best + 1), 0, -1 do
    for _, prefix in ipairs(SERIES[i]) do
      if complete(prefix) then return prefix, rank, rng.next(2, 4) * 8 end
    end
  end
  return nil, rank, 0
end

local function compatible(gun, ammo)
  if not (gun and gun.type == "gun" and ammo and ammo.type == "ammo") then return false end
  local category = ammo.ammo_category
  local attack = gun.attack_parameters
  if not (category and attack) then return false end
  for _, name in ipairs(attack.ammo_categories or {}) do
    if name == category.name then return true end
  end
  return false
end

local function armament(force, out, q)
  local function pair(gun, ammo, count)
    if not (usable(gun) and usable(ammo) and compatible(prototypes.item[gun], prototypes.item[ammo])) then return false end
    add(out, gun, 1, q)
    add(out, ammo, count, q)
    return true
  end
  if known_product(force, "rocket-launcher") and pair("rocket-launcher", "explosive-rocket", 32) then
    add(out, "defender-capsule", 10, q)
  elseif pair("submachine-gun", "piercing-rounds-magazine", 80) or pair("submachine-gun", "firearm-magazine", 80) then
    add(out, "gun-turret", 3, q)
  end
end

local function equipment(force, out, q)
  if known_product(force, "modular-armor") and usable("solar-panel-equipment") and usable("battery-equipment") then
    add(out, "solar-panel-equipment", 4, q)
    add(out, "battery-equipment", 2, q)
    add(out, known_product(force, "exoskeleton-equipment") and "exoskeleton-equipment" or "energy-shield-equipment", 1, q)
  else
    add(out, usable("heavy-armor") and "heavy-armor" or "light-armor", 1, q)
    add(out, "repair-pack", 24, q)
    add(out, "car", 1, q)
  end
end

local function reserve(out, count, q)
  local name = usable("repair-pack") and "repair-pack" or "iron-plate"
  add(out, name, count, q)
end

-- Each row is the entire supplement for that outcome, not a series of
-- cumulative payments. The same quote survives a failed shift and a reload.
local function oil_supply(force, q)
  local rows = { {}, {}, {}, {} }
  if not known_product(force, "pipe") then
    rows.reserve = true
    for n = 2, 4 do reserve(rows[n], 8 * (n - 1), q) end
    return rows
  end
  local underground = known_product(force, "pipe-to-ground")
  local tank, pump = known_product(force, "storage-tank"), known_product(force, "pump")
  for n = 2, 4 do
    local count = 8
    if n >= 3 and not underground then count = count + 8 end
    if n == 4 and not (tank or pump) then count = count + 8 end
    add(rows[n], "pipe", count, q)
    if n >= 3 and underground then add(rows[n], "pipe-to-ground", 2, q) end
    if n == 4 and tank then add(rows[n], "storage-tank", 1, q) end
    if n == 4 and pump then add(rows[n], "pump", 1, q) end
  end
  return rows
end

-- One fortification kit per mortar disabled by its own shell. A manually
-- spiked mortar neither adds a kit nor costs the crew a shipment.
local function siege_supply(force, q)
  local kit = { items = {} }
  if known_product(force, "stone-wall") then add(kit.items, "stone-wall", 4, q) end
  if known_product(force, "grenade") then add(kit.items, "grenade", 2, q) end
  if #kit.items == 0 then
    if known_product(force, "firearm-magazine") then add(kit.items, "firearm-magazine", 6, q)
    else kit.reserve = true; reserve(kit.items, 4, q) end
  end
  return kit
end

local function portion(stack, count)
  return { name = stack.name, count = count, quality = stack.quality }
end

-- Quote the Director's four options from the actual offer, not from a second
-- technology scan. A missing part makes the *pair* use the old reserve instead.
local function recall_parts(packs, belt_family, quality)
  local parts = { reserve = {} }
  reserve(parts.reserve, 16, quality)
  -- armament() only emits a matched gun/ammo pair or a non-ammo reserve.
  for _, stack in ipairs(packs[1]) do
    if prototypes.item[stack.name].type == "ammo" then
      parts[1] = { portion(stack, math.floor(stack.count / 4)) }
      break
    end
  end
  for _, stack in ipairs(packs[2]) do
    if stack.name == "battery-equipment" then parts[2] = { portion(stack, 1) }
    elseif stack.name == "repair-pack" then parts[2] = { portion(stack, 6) } end
  end
  for _, stack in ipairs(packs[3]) do
    if prototypes.item[stack.name].type == "module" then parts[3] = { portion(stack, 1) }; break end
  end
  local line = packs[4]
  if belt_family and #line == 3 then
    -- belts() selected a complete family; keep its actual three IDs and grades.
    parts[4] = { portion(line[1], 8), portion(line[2], 2), portion(line[3], 1) }
  else
    for _, stack in ipairs(line) do
      if stack.name == "fast-inserter" or stack.name == "inserter" then parts[4] = { portion(stack, 2) } end
    end
  end
  return parts
end

-- Only an open preview has options. The entrance and hall share the sealed
-- quote, including the reserve decision, even if a prototype later disappears.
function M.recall(offer)
  if not offer.recall_parts then return offer.recall end
  local items, selected, missing = {}, 0, false
  for i = 1, 4 do
    if offer.picked[i] then
      selected = selected + 1
      local part = offer.recall_parts[i]
      if part then
        for _, stack in ipairs(part) do items[#items + 1] = stack end
      else
        missing = true
      end
    end
  end
  if selected ~= M.required(offer) then return end
  if missing then return { reserve = true, items = offer.recall_parts.reserve } end
  return { items = items }
end

function M.confirm(offer)
  if offer.recall_parts then offer.recall, offer.recall_parts = M.recall(offer), nil end
end

function M.preview(site, kind, force)
  local rng = P.rng(site.seed)
  local prefix, step, count = belts(force, rng)
  local limits = kind.tier == "citadel" and C.CITADEL_QUALITY or C.TRIAL_QUALITY
  local rank = math.min(limits[2], limits[1] + step - 1 + rng.next(0, 1))
  local q = C.tier(rank)
  local packs = { {}, {}, {}, {} }
  armament(force, packs[1], q)
  equipment(force, packs[2], q)
  for _, name in ipairs({ "speed-module", "efficiency-module", "productivity-module" }) do
    local id = name
    for n = 2, 3 do if known_product(force, name .. "-" .. n) then id = name .. "-" .. n end end
    add(packs[3], id, 2, q)
  end
  if prefix then
    add(packs[4], prefix .. "transport-belt", count, q)
    add(packs[4], prefix .. "underground-belt", 4, q)
    add(packs[4], prefix .. "splitter", 2, q)
  else
    add(packs[4], "assembling-machine-2", 2, q)
    add(packs[4], known_product(force, "fast-inserter") and "fast-inserter" or "inserter", 6, q)
  end
  for _, pack in ipairs(packs) do
    if #pack == 0 then reserve(pack, 20, q) end
  end
  -- Preview is side-effect free. The first team to confirm fixes the manifest
  -- for everyone. Only forces that actually join the attempt can claim it.
  return { packs = packs, force = force.index, quality = q, relic = kind.relic, teams = {},
    recall_parts = site.kind == "director" and recall_parts(packs, prefix, q) or nil,
    oil = site.kind == "oilfield" and oil_supply(force, q) or nil,
    hammer = site.kind == "hammer" and siege_supply(force, q) or nil,
    finds = salvage.quote(site, kind, force, known_product, compatible),
    relic_count = C.relic_count(site.kind), picked = { true, false, false, kind.tier == "citadel" } }
end

local function available(items)
  if not items or #items == 0 then return false end
  for _, stack in ipairs(items) do
    if not usable(stack.name) or not prototypes.quality[stack.quality] or not stack.count or stack.count <= 0 then return false end
  end
  return true
end

-- A retained item ID is not a usable relic if another mod redirects its
-- placement. Only reject a new quote; never rewrite a confirmed balance.
function M.relic_item(offer)
  local name = offer and offer.relic
  local item = name and prototypes.item[name]
  if not (item and not item.hidden and item.place_result) then return end
  local placed = item.place_result.name
  if placed == name or (name == "pd-relic-hephaestus-forge" and placed == "pd-relic-hephaestus-blast") then return item end
end

function M.valid(offer)
  if not (offer and offer.packs and offer.picked and prototypes.quality[offer.quality]
    and M.relic_item(offer)) then return false end
  local n = 0
  for i = 1, 4 do
    if offer.picked[i] then
      if not available(offer.packs[i]) then return false end
      n = n + 1
    end
  end
  if n ~= M.required(offer) then return false end
  if offer.finds then
    for _, list in ipairs({ offer.finds.base, offer.finds.bonus }) do
      if #list > 0 and not available(list) then return false end
    end
  end
  if offer.oil then
    for i = 2, 4 do if not available(offer.oil[i]) then return false end end
  end
  local kit = offer.hammer or M.recall(offer)
  return not kit or available(kit.items)
end

local function queue(pending, stack, top_up)
  if top_up then
    for _, row in ipairs(pending) do
      if row.name == stack.name and row.quality == stack.quality then
        row.count = row.count + stack.count
        return
      end
    end
  end
  pending[#pending + 1] = portion(stack, stack.count)
end

-- Keep shortages as exact, persistent balances. No fall-through to a second
-- random roll, no spill under a vault, no duplicate if a run is reconstructed.
local function transfer(pending, target)
  local moved, scales = 0, false
  for _, stack in ipairs(pending) do
    if stack.count > 0 and prototypes.item[stack.name] and (not stack.quality or prototypes.quality[stack.quality]) then
      local n = target.insert(stack)
      if n > 0 and stack.name == "pd-relic-themis-scales" then scales = true end
      stack.count, moved = stack.count - n, moved + n
    end
  end
  for i = #pending, 1, -1 do if pending[i].count == 0 then table.remove(pending, i) end end
  return moved, scales
end

-- Legacy Colosseum pauses and pre-salvage contracts only.
function M.repairs(extra, bonus)
  return usable("repair-pack") and 4 * math.max(0, (extra or 0) + (bonus or 0)) or 0
end

function M.pay(site)
  local offer = site.cargo
  if not offer or offer.paid or offer.pending or site.training or site.replaying
      or site.state and site.state ~= "solved" then return end
  local oil, hammer = offer.oil, offer.hammer
  if oil or hammer then
    -- Four final verdicts, never the number of clicks or shells. Saving no
    -- tanks means retry; four manual disables are a valid Hammer victory.
    local count = 0
    for i = 1, 4 do
      if not site.sections or site.sections[i] == nil then return end
      if site.sections[i] then count = count + 1 end
    end
    if oil and count == 0 then return end
    local terms = oil or hammer
    terms.earned = count
  end
  local pending = {}
  if site.data.relic ~= false and offer.relic then
    -- Manifests predating relic_count promised one relic except for Gates.
    local quantity = offer.relic_count or (site.kind == "gates" and 4 or 1)
    queue(pending, { name = offer.relic, count = quantity, quality = "normal" })
  end
  if not site.data.relic_only then
    for i, pack in ipairs(offer.packs) do
      if offer.picked[i] then
        for _, item in ipairs(pack) do queue(pending, item) end
      end
    end
    local kit = offer.recall
    if oil then
      for _, item in ipairs(oil[oil.earned]) do queue(pending, item, true) end
    elseif hammer then
      if hammer.earned > 0 then
        for _, item in ipairs(hammer.items) do queue(pending, portion(item, item.count * hammer.earned), true) end
      end
    elseif kit then
      -- Neither the fourth stamp nor a dispatch animation is settlement.
      kit.earned = site.kind == "director" and site.data.stamped == 4 and site.data.recall_complete == true
      if kit.earned then
        for _, item in ipairs(kit.items) do queue(pending, item, true) end
      end
    elseif not offer.finds then
      -- Previously confirmed manifests retain their original terms.
      local repairs = M.repairs(site.data.extra_stacks, site.data.bonus)
      if repairs > 0 then add(pending, "repair-pack", repairs, offer.quality) end
    end
  end
  if offer.finds then salvage.settle(site, offer.finds, pending, queue) end
  offer.pending, offer.paid, offer.packs = pending, true, nil
  if not next(offer.teams) then
    -- Keep the fallback right to collect without inventing an entrant.
    offer.teams[offer.force], offer.claim_only = true, true
  end
end

function M.owed(site)
  local p = site and site.cargo and site.cargo.pending
  return p and #p > 0
end

function M.can_claim(site, player)
  if not M.owed(site) then return false end
  if site.cargo.teams[player.force.index] then return true end
  for id in pairs(site.cargo.teams) do if game.forces[id] then return false end end
  return true -- every participating force has gone away
end

function M.collect(site, player)
  -- The panel resolves the entrance/room from the physical position at
  -- click time. A stale button in remote view is not an inventory endpoint.
  if not M.can_claim(site, player) or player.controller_type ~= defines.controllers.character
      or not (player.character and player.character.valid) then return end
  local inv = player.get_main_inventory()
  if not (inv and inv.valid) then return end
  local n, scales = transfer(site.cargo.pending, inv)
  -- A partial stack changes the receipt even when the row count is unchanged.
  if n > 0 then site.cargo.revision = (site.cargo.revision or 0) + 1 end
  if scales and site.kind == "bazaar" and not site.forced then album.received_scales(player.force) end
  player.print({ "pd-expedition.received", n, #site.cargo.pending })
end

return M
