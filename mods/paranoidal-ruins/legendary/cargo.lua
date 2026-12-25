-- One manifest per expedition. The preview has no side effects; confirmation fixes
-- the actual stacks. A room, a player and a physical chest are NOT reward IDs.
local C = require("legendary.config")
local P = require("legendary.plan")
local M = {}

M.categories = { "arms", "gear", "modules", "industry" }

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

-- Use complete families, not a highest suffix search: a belt without its matching
-- undergrounds is a particularly poor prize on a modded map.
local function belts(force, rng)
  local options = { "", "fast-", "express-", "bob-turbo-", "bob-ultimate-" }
  local best = 1
  for i, prefix in ipairs(options) do
    if knows(force, prefix .. "transport-belt") then best = i end
  end
  for i = math.min(#options, best + 1), 1, -1 do
    local prefix = options[i]
    if usable(prefix .. "transport-belt") and usable(prefix .. "underground-belt") and usable(prefix .. "splitter") then
      return prefix, best, rng.next(2, 4) * 8
    end
  end
  return nil, best, 0
end

local function equipment(force, out, q)
  if knows(force, "modular-armor") and usable("solar-panel-equipment") and usable("battery-equipment") then
    add(out, "solar-panel-equipment", 4, q)
    add(out, "battery-equipment", 2, q)
    add(out, knows(force, "exoskeleton-equipment") and "exoskeleton-equipment" or "energy-shield-equipment", 1, q)
  else
    add(out, usable("heavy-armor") and "heavy-armor" or "light-armor", 1, q)
    add(out, "repair-pack", 24, q)
    add(out, "car", 1, q)
  end
end

local function portion(stack, count)
  return { name = stack.name, count = count, quality = stack.quality }
end

-- Quote the Director's four options from the actual offer, not from a second
-- technology scan. A missing part makes the *pair* use the old reserve instead.
local function recall_parts(packs, belt_family, quality)
  local parts = { reserve = { { name = "repair-pack", count = 16, quality = quality } } }
  local gun, ammo, category
  for _, stack in ipairs(packs[1]) do
    local item = prototypes.item[stack.name]
    if item.type == "gun" then gun = item.attack_parameters end
    if item.type == "ammo" then ammo, category = stack, item.ammo_category end
  end
  if gun and category then
    for _, name in ipairs(gun.ammo_categories or {}) do
      if name == category.name then parts[1] = { portion(ammo, math.floor(ammo.count / 4)) }; break end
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
      if stack.name == "fast-inserter" then parts[4] = { portion(stack, 2) } end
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
  if selected ~= 2 then return end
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
  local arms = packs[1]
  if knows(force, "rocket-launcher") and usable("explosive-rocket") then
    add(arms, "rocket-launcher", 1, q)
    add(arms, "explosive-rocket", 32, q)
    add(arms, "defender-capsule", 10, q)
  else
    add(arms, "submachine-gun", 1, q)
    add(arms, usable("piercing-rounds-magazine") and "piercing-rounds-magazine" or "firearm-magazine", 80, q)
    add(arms, "gun-turret", 3, q)
  end
  equipment(force, packs[2], q)
  for _, name in ipairs({ "speed-module", "efficiency-module", "productivity-module" }) do
    local id = name
    for n = 2, 3 do if knows(force, name .. "-" .. n) then id = name .. "-" .. n end end
    add(packs[3], id, 2, q)
  end
  if prefix then
    add(packs[4], prefix .. "transport-belt", count, q)
    add(packs[4], prefix .. "underground-belt", 4, q)
    add(packs[4], prefix .. "splitter", 2, q)
  else
    add(packs[4], "assembling-machine-2", 2, q)
    add(packs[4], "fast-inserter", 6, q)
  end
  for _, pack in ipairs(packs) do
    if #pack == 0 then add(pack, "repair-pack", 20, q) end
  end
  -- Preview is side-effect free. The first team to confirm fixes the manifest
  -- for everyone. Only forces that actually join the attempt can claim it.
  return { packs = packs, force = force.index, quality = q, relic = kind.relic, teams = {},
    recall_parts = site.kind == "director" and recall_parts(packs, prefix, q) or nil,
    relic_count = site.kind == "gates" and 4 or 1, picked = { true, false, false, true } }
end

function M.valid(offer)
  if not (offer and offer.packs and offer.picked and prototypes.quality[offer.quality]
    and offer.relic and prototypes.item[offer.relic]) then return false end
  local n = 0
  for i = 1, 4 do
    if offer.picked[i] then
      if #offer.packs[i] == 0 then return false end
      for _, stack in ipairs(offer.packs[i]) do if not usable(stack.name) then return false end end
      n = n + 1
    end
  end
  if n ~= 2 then return false end
  local kit = M.recall(offer)
  if kit then
    for _, stack in ipairs(kit.items) do
      if not usable(stack.name) or not prototypes.quality[stack.quality] then return false end
    end
  end
  return true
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
  local moved = 0
  for _, stack in ipairs(pending) do
    if stack.count > 0 and prototypes.item[stack.name] and (not stack.quality or prototypes.quality[stack.quality]) then
      local n = target.insert(stack)
      stack.count, moved = stack.count - n, moved + n
    end
  end
  for i = #pending, 1, -1 do if pending[i].count == 0 then table.remove(pending, i) end end
  return moved
end

function M.pay(site)
  local offer = site.cargo
  if not offer or offer.paid or offer.pending then return end
  local pending = {}
  if site.data.relic ~= false and offer.relic then
    queue(pending, { name = offer.relic, count = offer.relic_count, quality = "normal" })
  end
  if not site.data.relic_only then
    for i, pack in ipairs(offer.packs) do
      if offer.picked[i] then
        for _, item in ipairs(pack) do queue(pending, item) end
      end
    end
    local kit = offer.recall
    if kit then
      -- Neither the fourth stamp nor a dispatch animation is settlement.
      kit.earned = site.kind == "director" and site.data.stamped == 4 and site.data.recall_complete == true
      if kit.earned then
        for _, item in ipairs(kit.items) do queue(pending, item, true) end
      end
    else
      -- Other halls and already prepared Directors retain their original terms.
      local extra = math.max(0, (site.data.extra_stacks or 0) + (site.data.bonus or 0))
      if extra > 0 then add(pending, "repair-pack", 4 * extra, offer.quality) end
    end
  end
  offer.pending, offer.paid, offer.packs = pending, true, nil
  if not next(offer.teams) then offer.teams[offer.force] = true end
end

function M.owed(site)
  local p = site.cargo and site.cargo.pending
  return p and #p > 0
end

function M.can_claim(site, player)
  if not M.owed(site) then return false end
  if site.cargo.teams[player.force.index] then return true end
  for id in pairs(site.cargo.teams) do if game.forces[id] then return false end end
  return true -- every participating force has gone away
end

function M.collect(site, player)
  if not M.can_claim(site, player) then return end
  local inv = player.get_main_inventory()
  if not (inv and inv.valid) then return end
  local n = transfer(site.cargo.pending, inv)
  -- A partial stack changes the receipt even when the row count is unchanged.
  if n > 0 then site.cargo.revision = (site.cargo.revision or 0) + 1 end
  player.print({ "pd-expedition.received", n, #site.cargo.pending })
end

return M
