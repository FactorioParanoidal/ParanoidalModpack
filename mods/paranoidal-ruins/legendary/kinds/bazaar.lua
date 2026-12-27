-- The Forerunners' Bazaar: a caravanserai where a nameless merchant still trades. Four stalls take
-- bulk standard materials and give quality goods. The treasury holds the relic: pay the tribute in
-- full - or break the lock and face the bazaar's guardian. After a robbery the merchant leaves.
local C = require("legendary.config")
local loot = require("legendary.loot")

local KIND = { name = "bazaar", tier = "trial", size = 64, weight = 1, relic = "pd-relic-themis-scales" }

local OFFERS = {
  { price = { { "iron-plate", 400 } }, goods = { { "inserter", 4, 5 } } },
  { price = { { "copper-plate", 300 }, { "iron-gear-wheel", 100 } }, goods = { { "assembling-machine-1", 2, 5 } } },
  { price = { { "stone", 300 }, { "coal", 300 } }, goods = { { "stone-furnace", 6, 6 } } },
  { price = { { "electronic-circuit", 150 } }, goods = { { "lab", 1, 6 } } },
  { price = { { "wood", 400 } }, goods = { { "small-electric-pole", 20, 6 } } },
  { price = { { "iron-plate", 300 }, { "copper-cable", 300 } }, goods = { { "electric-mining-drill", 2, 5 } } },
  { price = { { "raw-fish", 100 } }, goods = { { "light-armor", 1, 7 } } },
  { price = { { "steel-plate", 100 } }, goods = { { "gun-turret", 3, 5 } } },
  { price = { { "iron-plate", 200 }, { "steel-plate", 50 } }, goods = { { "submachine-gun", 1, 7 }, { "piercing-rounds-magazine", 50, 5 } } },
  { price = { { "coal", 600 } }, goods = { { "boiler", 1, 5 }, { "steam-engine", 2, 5 } } },
}
local TRIBUTE = { { "iron-plate", 2000 }, { "copper-plate", 1500 }, { "steel-plate", 400 }, { "electronic-circuit", 300 }, { "stone-brick", 500 } }
local STALLS = { { -18, -8 }, { 17, -8 }, { -18, 10 }, { 17, 10 } }

local function price_text(list)
  local parts = { "" }
  for _, p in ipairs(list) do
    parts[#parts + 1] = string.format("[item=%s]×%d ", p[1], p[2])
  end
  return table.concat(parts)
end

local function msg(key, ...) return { "pd-hall.market-" .. key, ... } end
local function bill(key, ...) return { "pd-trail.bill-" .. key, ... } end

local function available(offer)
  for _, p in ipairs(offer.price) do
    if not prototypes.item[p[1]] then return false end
  end
  for _, g in ipairs(offer.goods) do
    if not prototypes.item[g[1]] then return false end
  end
  return true
end

function KIND.layout(plan, site)
  local rng, d = plan.rng, site.data
  plan:fill(function(x, y) return ((x * x + y * y) % 7 == 0) and "sand-2" or "sand-1" end, -32, -32, 31, 31)
  plan:fill("rough-stone-path", -24, -16, 23, 18)
  plan:wall_ring(-32, -32, 31, 31, { { -1, 31 }, { 0, 31 }, { -1, -32 }, { 0, -32 } })
  local picks = rng.shuffle({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 })
  d.stalls = {}
  for i, s in ipairs(STALLS) do
    plan:fill("orange-refined-concrete", s[1] - 2, s[2] - 2, s[1] + 2, s[2] + 2)
    plan:put("iron-chest", s[1], s[2], { force = "neutral", key = "stall-" .. i, invincible = true, locked = true })
    plan:put("small-lamp", s[1] - 2, s[2] - 2, { force = "neutral", invincible = true, locked = true })
    d.stalls[i] = { offer = picks[i], uses = 3 }
  end
  -- the treasury in the north with the tribute chest and the lock
  plan:fill("lab-dark-1", -8, -28, 7, -20)
  plan:wall_ring(-9, -29, 8, -19, { { -1, -19 }, { 0, -19 } })
  for x = -1, 0 do plan:put(C.WALL, x, -19, { force = "legend", invincible = true, locked = true, list = "door" }) end
  plan:vault(-3, -25)
  plan:vault(2, -25)
  plan:put("steel-chest", -4, -17, { force = "neutral", key = "tribute", invincible = true, locked = true })
  plan:lever("lock", 3, -17)
  plan:put("crash-site-spaceship", -6, 2, { force = "neutral", invincible = true, locked = true, sealed = true, loose = true })
end

local function offer_text(stall, offer)
  if stall.uses == 0 then return msg("sold") end
  if not available(offer) then return msg("unavailable") end
  local goods = { "" }
  for _, g in ipairs(offer.goods) do
    local quality = prototypes.quality[C.tier(g[3])]
    goods[#goods+1] = { "", "[item=" .. g[1] .. "]×", g[2], " (", quality.localised_name, ") " }
  end
  local text = msg("offer", price_text(offer.price), goods, stall.uses)
  return stall.paused and { "", bill("paused"), "\n", text } or text
end

function KIND.built(site, K)
  local d = site.data
  for i, s in ipairs(STALLS) do
    local stall = d.stalls[i]
    local offer = OFFERS[stall.offer]
    local text = site.parent and offer_text(stall, offer)
      or { "pd-legendary-bazaar.offer", price_text(offer.price), price_text(offer.goods) }
    local label = K.text(site, K.abs(site, s[1] + 0.5, s[2] - 3), text, { 1, 0.9, 0.6 }, 1, nil, true)
    if site.parent then stall.label = label end
  end
  K.text(site, K.abs(site, -3.5, -15.5), { "pd-legendary-bazaar.tribute", price_text(TRIBUTE) }, { 1, 0.8, 0.3 }, 1, nil, true)
  K.text(site, K.abs(site, 3.5, site.parent and -13.6 or -15.5), site.parent and msg("break") or { "pd-legendary-bazaar.lock" }, { 1, 0.4, 0.3 }, 1, nil, true)
end

local function result(site, route)
  local trades = 0
  for _, stall in ipairs(site.data.stalls) do trades = trades + 3 - stall.uses end
  site.result = msg(route, trades)
end

-- A price check never moves a stack. Count only normal-quality pieces,
-- like K.debit; report other grades separately even if the chest is full.
local function balance(box, price)
  local inv = box.get_inventory(defines.inventory.chest)
  if not inv then return msg("unavailable") end
  local missing, ignored = {}, 0
  for _, row in ipairs(price) do
    local name = row[1]
    if not prototypes.item[name] then return msg("unavailable") end
    local paid = inv.get_item_count({name=name, quality="normal"})
    ignored = ignored + inv.get_item_count_filtered({name=name}) - paid
    if paid < row[2] then missing[#missing+1] = {name, row[2]-paid} end
  end
  local text = #missing > 0 and bill("short",price_text(missing)) or bill("ready")
  return ignored > 0 and { "", text, "\n", bill("other",ignored) } or text
end

local function action_for(i, stall) return (stall.paused and "resume-" or "pause-") .. i end

function KIND.action(site, player, action, K)
  if not site.parent or site.state ~= "dormant" or site.data.robbed or player.physical_surface_index ~= site.surface then return end
  local i = tonumber(action:match("%-(%d)$"))
  local stall = site.data.stalls[i]
  -- A stale click from the other viewer must not undo the first click.
  if not stall or stall.uses <= 0 or action ~= action_for(i,stall) then return end
  local box, offer = K.get(site, "stall-" .. i), OFFERS[stall.offer]
  if not box or K.dist(player.physical_position,box.position) > 5 or not available(offer) then return end
  stall.paused = not stall.paused
  if stall.label and stall.label.valid then stall.label.text = offer_text(stall,offer) end
  K.float(site,box.position,bill(stall.paused and "paused" or "open"),{1,0.86,0.46})
end

function KIND.hud(site, player, flow, K)
  local d = site.data
  if d.robbed then K.station(flow, msg("closed")); return end
  local at = player.physical_position
  for i, stall in ipairs(d.stalls) do
    local box, offer = K.get(site, "stall-" .. i), OFFERS[stall.offer]
    if box and K.dist(at, box.position) <= 5 then
      local tip = offer_text(stall,offer)
      if stall.uses <= 0 or not available(offer) then K.station(flow,tip); return end
      K.station(flow,stall.paused and bill("paused") or msg("left",stall.uses),action_for(i,stall),
        bill(stall.paused and "resume" or "pause"),{ "", tip, "\n", balance(box,offer.price), "\n", bill("rule") })
      return
    end
  end
  local tribute = K.get(site,"tribute")
  if tribute and K.dist(at,tribute.position) <= 5 then
    K.station(flow,bill("tribute"),nil,nil,{ "", balance(tribute,TRIBUTE), "\n", msg("rules") })
    return
  end
  K.station(flow, msg("choice"), nil, nil, msg("rules"))
end

-- Outdoor stalls sealed by a robbery before this change. Only reopen the
-- original stalls, never search the area for replacement containers.
function KIND.reopen(site, K)
  local d = site.data
  if not d.robbed or d.accessible then return end
  for i = 1, #d.stalls do
    local chest = K.get(site, "stall-" .. i)
    if chest and chest.name == "iron-chest" and chest.force.name == "neutral" then chest.operable = true end
  end
  d.accessible = true
end

function KIND.tick(site, ctx, K)
  local d = site.data
  if ctx.tick % 300 >= C.TICK_INTERVAL or site.state ~= "dormant" then return end
  if not d.robbed then
    -- Payment closes the market before any trades on this same poll.
    local tribute = K.get(site, "tribute")
    local inv = tribute and tribute.get_inventory(defines.inventory.chest)
    if inv and K.debit(inv, TRIBUTE) then
      K.destroy_list(site, "door")
      K.say(site, { "pd-legendary-bazaar.paid" })
      if site.parent then result(site, "paid") end
      K.feat(site, "bazaar-taxpayer", nil)
      local p = ctx.players[1]
      K.solve(site, p and p.player)
      return
    end
    for i, stall in ipairs(d.stalls) do
      local chest = K.get(site, "stall-" .. i)
      local offer = OFFERS[stall.offer]
      if chest and stall.uses > 0 and not stall.paused then
        local inv = chest.get_inventory(defines.inventory.chest)
        if inv and available(offer) and K.debit(inv, offer.price) then
          for _, g in ipairs(offer.goods) do
            loot.deliver(chest, g[1], g[2], C.tier(g[3]))
          end
          stall.uses = stall.uses - 1
          if stall.label and stall.label.valid then stall.label.text = offer_text(stall, offer) end
          K.float(site, chest.position, { "pd-legendary-bazaar.deal", stall.uses }, { 1, 0.9, 0.4 })
        end
      end
    end
  end
end

function KIND.lever(site, key, player, entity, K)
  if key ~= "lock" or site.data.robbed or site.state ~= "dormant" then return end
  local d = site.data
  local guardian = K.spawn(site, "bm_fake_human_melee_5", K.abs(site, 0, -24), C.boss_tier(8))
    or K.spawn(site, "big-biter", K.abs(site, 0, -24), C.boss_tier(10))
  if not guardian then
    -- Without a guardian there is no death event to release the treasury.
    K.relever(site, key, 3.5, -16.5)
    return
  end
  d.robbed = true
  K.destroy_list(site, "door")
  K.say(site, { "pd-legendary-bazaar.robbery" })
  K.feat(site, "bazaar-robbery", player)
  site.lists = site.lists or {}
  site.lists.guardian = site.lists.guardian or {}
  table.insert(site.lists.guardian, guardian)
  K.watch(site, guardian, "guardian")
  rendering.draw_text({ text = { "pd-legendary-bazaar.guardian" }, surface = site.surface,
    target = { entity = guardian, offset = { 0, -2.4 } }, color = { 1, 0.4, 0.2 }, scale = 1.3, alignment = "center" })
  if player and player.character then K.attack(guardian, player.character) end
  for _ = 1, 3 do
    local guard = K.spawn(site, "bm_fake_human_pistol_gunner_2", K.abs(site, math.random(-6, 6), -23), C.boss_tier(2))
    if guard then
      table.insert(site.lists.guardian, guard)
      if player and player.character then K.attack(guard, player.character) end
    end
  end
  -- Stop exchanges, not access to deposits and paid goods.
  d.accessible = true
  for _, stall in ipairs(d.stalls) do
    if stall.label and stall.label.valid then stall.label.text = msg("closed") end
  end
end

function KIND.destroyed(site, tag, _, K)
  if tag == "guardian" then
    if site.parent then result(site, "robbed") end
    K.say(site, { "pd-legendary-bazaar.guardian-dead" })
    K.solve(site, nil)
  end
end

return KIND
