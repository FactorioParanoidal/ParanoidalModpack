-- Hidden portion of a single expedition manifest. Roll once per quote, never
-- from the HUD, payout, retry or claim path. No shared/world random stream.
local P = require("legendary.plan")
local C = require("legendary.config")
local shelves = require("legendary.salvage-pool")
local rules = require("legendary.salvage-rules")
local S = {}

local function grade(rng, citadel, early)
  local roll = rng.next(1, 100)
  local rank
  if citadel then
    rank = roll <= 20 and 1 or roll <= 55 and 2 or roll <= 85 and 3 or roll <= 97 and 4 or 5
  else
    rank = roll <= 25 and 0 or roll <= 75 and 1 or roll <= 95 and 2 or 3
  end
  return C.tier(early and math.min(rank, 1) or rank)
end

-- Validate whole sets, including the recipe output of every gated companion.
-- Only these short-lived candidates reference the static catalogue.
local function catalogue(rule, force, knows, compatible)
  local choices = {}
  local function eligible(row)
    local access = row[5]
    local gated = access == "known" or access == "rare"
    local function present(id)
      local item = prototypes.item[id]
      return item and not item.hidden and (not gated or knows(force, id))
    end
    if not present(row[1]) or row.until_item and knows(force, row.until_item)
        or row.grid and not knows(force, "modular-armor") then return false end
    if row[6] then
      for _, part in ipairs(row[6]) do if not present(part[1]) then return false end end
    end
    local item = prototypes.item[row[1]]
    if item.type == "gun" then return row[6] and compatible(item, prototypes.item[row[6][1][1]]) end
    return true
  end
  for _, shelf in ipairs(shelves) do
    local affinity = shelf[1] == rule[1] and 2 or shelf[1] == rule[2] and 1 or 0
    for _, row in ipairs(shelf[2]) do
      if eligible(row) then
        local scarce = row[5] == "scarce" or row[5] == "rare"
        choices[#choices + 1] = { row = row, affinity = affinity,
          favourite = row[1] == rule.favourite,
          cost = 1 + (row[6] and #row[6] or 0), scarce = scarce,
          early = scarce and not knows(force, row[1]) }
      end
    end
  end
  return choices
end

local function fits(c, used, room, scarce)
  if c.cost > room or c.scarce and scarce == 0 or used[c.row[1]] then return false end
  if c.row[6] then
    for _, part in ipairs(c.row[6]) do if used[part[1]] then return false end end
  end
  return true
end

-- First try the requested shelves. If depleted, widen to related goods, then
-- the general pool. No rejection loop, split kit or repeated filler item.
local function pick(choices, rng, used, room, scarce, preference)
  local best, total = -1, 0
  for _, c in ipairs(choices) do
    local match = math.min(preference, c.affinity)
    if match >= best and fits(c, used, room, scarce) then
      if match > best then best, total = match, 0 end
      -- Boost the signature only on the opening draw. Reapplying that weight
      -- to every merit draw makes small early shelves almost deterministic.
      total = total + c.row[2] * (preference == 2 and c.favourite and 2 or 1)
      c.ticket = total
    else c.ticket = nil end
  end
  if total == 0 then return end
  local ticket = rng.next(1, total)
  for _, c in ipairs(choices) do
    if c.ticket and c.affinity >= best and c.ticket >= ticket then return c end
  end
end

function S.quote(site, kind, force, knows, compatible)
  local rule = rules[site.kind]
  local rng = P.rng(site.seed + 741103)
  -- Diffuse nearby seeds before the first small-range draw.
  rng.next(); rng.next()
  local citadel = kind.tier == "citadel"
  local count = citadel and rng.next(8, 12) or rng.next(5, 7)
  local choices = catalogue(rule, force, knows, compatible)
  local used, scarce = {}, citadel and 3 or 2
  local function draw(n, merit)
    local out = {}
    local function put(id, amount, quality)
      used[id] = true
      out[#out + 1] = { name = id, count = amount, quality = quality }
    end
    while #out < n do
      -- A partial score earns a prefix, so each merit position must stand alone.
      local affinity = not merit and #out == 0 and 2 or #out < math.ceil(n * 0.4) and 1 or 0
      local c = pick(choices, rng, used, merit and 1 or n - #out, scarce, affinity)
      if not c then break end
      if c.scarce then scarce = scarce - 1 end
      local row, q = c.row, grade(rng, citadel, c.early)
      local range = citadel and row.citadel
      put(row[1], rng.next(range and range[1] or row[3], range and range[2] or row[4]), q)
      if row[6] then for _, part in ipairs(row[6]) do put(part[1], part[2], q) end end
    end
    return out
  end
  local base = draw(count, false)
  local bonus = draw(rule[3], true)
  local limit = rule[5]
  if type(limit) == "table" then limit = { table.unpack(limit) } end
  return { tier = kind.tier, base = base, bonus = bonus, test = rule[4], limit = limit,
    depleted = (#base < count or #bonus < rule[3]) or nil }
end

-- The exact earned finds remain a read-only receipt after collection. Only the
-- copies in pending can be transferred; discard unearned draws at settlement.
function S.settle(site, finds, pending, queue)
  local n = site.data.relic_only and 0 or rules.earned(site, finds)
  if site.data.relic_only then finds.base = {} end
  for i = #finds.bonus, n + 1, -1 do finds.bonus[i] = nil end
  finds.earned = n
  for _, list in ipairs({ finds.base, finds.bonus }) do
    for _, item in ipairs(list) do queue(pending, item, true) end
  end
end

return S
