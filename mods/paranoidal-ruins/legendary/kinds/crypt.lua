-- The Archivist's Crypt: four tablets in the yard name four runes of the door code, each as
-- "as many <objects> as stand in <hall>". Count them in the halls (decoys stand elsewhere), set the
-- four dials at the door and pull the seal. A wrong code fills the porch with poison and wakes the
-- crypt's keepers.
local C = require("legendary.config")

local KIND = { name = "crypt", tier = "trial", size = 64, weight = 1, relic = "pd-relic-archive" }

local OBJECTS = { "small-lamp", "big-rock", "wooden-chest", "torch" }
local HALLS = {
  nw = { -27, -27 }, ne = { 15, -27 }, sw = { -27, 15 }, se = { 15, 15 },
}
local HALL_ORDER = { "nw", "ne", "sw", "se" }
local DIALS = { -6, -3, 2, 5 }
local ROMAN = { "I", "II", "III", "IV" }

function KIND.layout(plan, site)
  local rng, d = plan.rng, site.data
  plan:fill(function(x, y) return ((x + y) % 5 == 0) and "rough-stone-path" or "stone-path" end, -32, -32, 31, 31)
  plan:wall_ring(-32, -32, 31, 31, { { -1, 31 }, { 0, 31 } })
  -- the crypt
  plan:fill("lab-dark-1", -7, -7, 6, 6)
  plan:wall_ring(-8, -8, 7, 7, { { -1, 7 }, { 0, 7 } })
  for x = -1, 0 do plan:put(C.WALL, x, 7, { force = "legend", invincible = true, locked = true, list = "door" }) end
  plan:vault(-3, -3)
  plan:vault(2, -3)
  -- halls: 12 x 12 rooms with a door towards the centre
  local objects = { OBJECTS[1], OBJECTS[2], OBJECTS[3], prototypes.entity.torch and "torch" or "iron-chest" }
  local types = rng.shuffle({ 1, 2, 3, 4 })
  d.code, d.secret, d.clues, d.errors = { 0, 0, 0, 0 }, {}, {}, 0
  for h, name in ipairs(HALL_ORDER) do
    local o = HALLS[name]
    local x1, y1 = o[1], o[2]
    local door_x = name:sub(2, 2) == "w" and x1 + 11 or x1
    plan:fill("refined-concrete", x1 + 1, y1 + 1, x1 + 10, y1 + 10)
    plan:wall_ring(x1, y1, x1 + 11, y1 + 11, { { door_x, y1 + 5 }, { door_x, y1 + 6 } })
    local count = rng.next(1, 9)
    local obj = objects[types[h]]
    local placed = plan:scatter(obj, count, { force = "neutral", invincible = true, locked = true, sealed = true, list = "clue-" .. h },
      { x1 + 2, y1 + 2, x1 + 9, y1 + 9 })
    -- a decoy of another kind in the same hall
    local decoy = objects[types[h % 4 + 1]]
    plan:scatter(decoy, rng.next(1, 6), { force = "neutral", invincible = true, locked = true, sealed = true }, { x1 + 2, y1 + 2, x1 + 9, y1 + 9 })
    d.secret[h] = placed
    d.clues[h] = { obj = obj, hall = name, tracked = true }
  end
  -- the rune order differs from the hall order
  d.order = rng.shuffle({ 1, 2, 3, 4 })
  -- tablets in the yard, dials and the seal at the door
  local spots = { { -12, -30 }, { 11, -30 }, { -30, 0 }, { 29, -1 } }
  for i = 1, 4 do plan:tablet("tablet-" .. i, spots[i][1], spots[i][2]) end
  for i, x in ipairs(DIALS) do plan:lever("dial-" .. i, x, 10) end
  plan:lever("seal", -1, 13)
  -- decoys in the yard (not inside the crypt, not on the porch)
  plan:reserve(-8, -8, 7, 15)
  for _, obj in ipairs(objects) do
    plan:scatter(obj, rng.next(2, 5), { force = "neutral", invincible = true, locked = true }, { -30, -12, 29, 12 })
  end
end

local function dial_label(site, K, i)
  local d = site.data
  d.labels = d.labels or {}
  local obj = d.labels[i]
  local text = ROMAN[i] .. ": " .. d.code[i]
  if obj and obj.valid then obj.text = text; return end
  d.labels[i] = K.text(site, K.abs(site, DIALS[i] + 0.5, 8.4), text, { 1, 0.85, 0.3 }, 1.6, nil, true)
end

function KIND.built(site, K)
  local d = site.data
  for rune = 1, 4 do
    local hall = d.order[rune]
    local clue = d.clues[hall]
    -- Use the objects actually created, not attempted placements. Plans
    -- saved before tracking was introduced retain their original code.
    if clue.tracked then
      local key = "clue-" .. hall
      local objects = site.training and d.witnesses[hall] or K.list(site, key)
      d.secret[hall] = #objects
      if site.exercise and not site.training then
        -- Remember the actual marked positions, not an intended scatter count
        -- or a live reference to a prop/chest.
        local original = site.exercise.initial
        original.witnesses = original.witnesses or {}
        local witnesses = {}
        for i, o in ipairs(objects) do witnesses[i] = {position=o.position} end
        original.witnesses[hall], original.secret[hall] = witnesses, #objects
      end
      if site.parent then
        -- Mark actual witnesses, not attempted placements. The same shape in
        -- the yard, and lookalikes of a different type, do not bear a seal.
        for _, object in ipairs(objects) do
          K.text(site, { x = object.position.x, y = object.position.y - 0.8 }, ROMAN[rune],
            { 1, 0.85, 0.4 }, 0.9, nil, true)
        end
        local o = HALLS[clue.hall]
        K.ground_text(site, K.abs(site, o[1] + 6, o[2] + 1.5), { "pd-hall.crypt-room", ROMAN[rune] },
          { 1, 0.85, 0.4 }, 1.2, true)
      end
      if site.lists then site.lists[key] = nil end
    end
    local tablet = K.get(site, "tablet-" .. rune)
    local place = site.training and site.lever_pos["tablet-" .. rune]
    local at = tablet and tablet.position or place and K.abs(site, place[1], place[2])
    if at then
      local symbol = prototypes.entity[clue.obj] and ("[entity=" .. clue.obj .. "] ") or ""
      K.text(site, { x = at.x, y = at.y - 2 },
        { "pd-legendary-crypt.tablet", ROMAN[rune], { "", symbol, { "pd-legendary-crypt.obj-" .. clue.obj } },
          { "pd-legendary-crypt.hall-" .. clue.hall } },
        { 0.85, 0.85, 1 }, 1.1, nil, true)
    end
  end
  for i = 1, 4 do dial_label(site, K, i) end
  K.text(site, K.abs(site, -0.5, 14.6), { "pd-legendary-crypt.seal" }, { 1, 0.5, 0.3 }, 1.2, nil, true)
end

local function beside(site, player)
  local at = player.physical_position
  for i, x in ipairs(DIALS) do
    if (at.x-site.x-x-0.5)^2 + (at.y-site.y-10.5)^2 < 2.25 then return i end
  end
end

function KIND.hud(site, player, flow, K)
  local d = site.data
  local i = not d.open and beside(site, player)
  K.station(flow, "I: " .. d.code[1] .. "   II: " .. d.code[2] .. "   III: " .. d.code[3] .. "   IV: " .. d.code[4],
    i and "reverse-" .. i, i and (ROMAN[i] .. "  -1"), { "pd-hall.crypt-turn" })
end

function KIND.action(site, player, action, K)
  local i = beside(site, player)
  if i and action == "reverse-" .. i and not site.data.open then
    site.data.code[i] = (site.data.code[i] + 9) % 10
    dial_label(site, K, i)
  end
end

function KIND.lever(site, key, player, entity, K)
  local d = site.data
  if site.parent and d.open then return end
  local i = tonumber(key:match("^dial%-(%d)$"))
  if DIALS[i] then
    d.code[i] = (d.code[i] + 1) % 10
    K.relever(site, key, DIALS[i] + 0.5, 10.5)
    dial_label(site, K, i)
    return
  end
  if key ~= "seal" or d.reseal then return end
  local right = true
  for rune = 1, 4 do
    if d.code[rune] ~= d.secret[d.order[rune]] then right = false end
  end
  if right then
    K.destroy_list(site, "door")
    K.say(site, { "pd-legendary-crypt.open" })
    K.sound(site, "utility/game_won", K.abs(site, 0, 7))
    d.open = true
  else
    if d.errors then d.errors = d.errors + 1 end
    if site.training then
      d.reseal = K.now(site) + K.ticks(10)
      K.say(site, { "pd-practice.seal", K.clock(K.ticks(10)) })
      return
    end
    K.say(site, { "pd-legendary-crypt.wrong" })
    K.fact(site, "crypt-wrong", player)
    for _ = 1, 8 do K.cloud(site, K.abs(site, math.random(-8, 8), math.random(8, 16))) end
    -- Failed guesses replenish one guard detail. Do not despawn any
    -- survivors already present in an older save.
    for _ = #K.list(site, "guardian") + 1, 3 do
      local keeper = K.spawn(site, "bm_fake_human_melee_2", K.abs(site, math.random(-20, 20), -14), C.boss_tier(3))
        or K.spawn(site, "medium-biter", K.abs(site, math.random(-20, 20), -14), C.boss_tier(3))
      if keeper and player and player.character then K.attack(keeper, player.character) end
      if keeper then
        site.lists = site.lists or {}
        site.lists.guardian = site.lists.guardian or {}
        table.insert(site.lists.guardian, keeper)
      end
    end
    K.relever(site, "seal", -0.5, 13.5, K.ticks(10))
  end
end

-- A seal already cooling down in an old save is not in the respawn queue.
function KIND.tick(site, ctx, K)
  local d = site.data
  if d.reseal and ctx.tick >= d.reseal then
    d.reseal = nil
    K.relever(site, "seal", -0.5, 13.5)
  end
end

function KIND.step(site, p, K)
  if site.data.open and p.rx > -7 and p.rx < 7 and p.ry > -7 and p.ry < 7 then K.solve(site, p.player) end
end

return KIND
