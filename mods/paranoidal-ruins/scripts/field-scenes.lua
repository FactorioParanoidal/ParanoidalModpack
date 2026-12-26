-- Inputs to the field album. Only the original bodies handed over by the
-- builder can testify. This module never fills a box or powers a machine.
local pen = require("scripts.chalk")
local S = {}
S.YARD = "pd-defect-yard"
S.REJECT = { name="burner-inserter", quality="ic-defect-5" }
local PIPE = { name="pipe", quality="normal" }
local GOLD, ICE, LEAF = {1,0.8,0.34}, {0.45,0.9,1}, {0.5,1,0.6}
local function msg(key, ...) return { "pd-album." .. key, ... } end

local EXHIBITS = {
  "rocket-fuel", "low-density-structure", "nuclear-fuel", "processing-unit",
  "speed-module", "productivity-module", "flying-robot-frame", "exoskeleton-equipment",
  "night-vision-equipment", "uranium-235", "bob-titanium-plate", "bob-gold-plate", "uranium-238",
}
local cases, items = {}, {}
for i, item in ipairs(EXHIBITS) do
  cases[i] = "case" .. i
  items[cases[i]] = item
end
S.chapters = {
  { name="water", cards={"well", "silt", "fish", "ash", "nursery"} },
  { name="convoy", cards={"crate", "convoy", "ration", "drones", "runway"} },
  { name="light", cards={"embers", "stones", "line", "home", "film", "race"} },
  { name="shift", cards={"iron", "brick", "gear", "belt", "saw"} },
  { name="museum", cards=cases },
}

-- A reading needs one surviving container. Experiments need every named
-- input, except that any two of the six fire baskets will do.
local scenes = {
  ["pd-museum"] = { read=cases, hint="museum" },
  ["pd-curio-cabinet"] = { read=cases, hint="museum" },
  ["pd-old-well"] = { read={"well"}, hint="well" },
  ["pd-swamp-village"] = { read={"silt", "fish", "ash"}, hint="pier" },
  ["pd-already-looted"] = { read={"crate"}, hint="crate" },
  ["pd-vehicle-graveyard"] = { read={"convoy"}, hint="convoy" },
  ["pd-refugee-camp"] = { read={"ration"}, hint="ration" },
  ["pd-robot-graveyard"] = { read={"drones"}, hint="drones" },
  ["pd-abandoned-biofarm"] = { goal="nursery", parts={"seed"}, kind="container" },
  ["pd-torch-circle"] = { goal="embers", parts={"wick1","wick2","wick3","wick4","wick5","wick6"}, kind="burner-generator" },
  ["pd-stone-circle"] = { goal="stones", parts={"dial"}, kind="container" },
  ["pd-pole-line"] = { goal="line", parts={"point"}, kind="lamp" },
  ["pd-cinema"] = { goal="film", parts={"light1"}, kind="lamp", replay="reel" },
  ["pd-runway"] = { goal="runway", parts={"light1","light5","light6","light10"}, kind="lamp" },
  ["pd-tenement"] = { goal="home", parts={"window1","window2","window3"}, kind="lamp" },
  ["pd-stadium"] = { goal="race", parts={"runners"}, replay="runners" },
  [S.YARD] = { goal="yard", parts={"source", "output"} },
  ["pd-pop-up-smelter"] = { goal="iron", product="iron-plate" },
  ["pd-brickworks"] = { goal="brick", product="stone-brick" },
  ["pd-gear-smithy"] = { goal="gear", product="iron-gear-wheel" },
  ["pd-broken-assembler"] = { goal="belt", product="bob-basic-transport-belt" },
  ["pd-sawmill"] = { goal="saw", product="wooden-chest" },
}
local splits = {}
for i = 1, 2 do
  local lap = { north={"north"..i..":-1", "lap"..i, "north"..i..":1"}, south={} }
  for x = -1, 1 do lap.south[#lap.south+1] = "south"..i..":"..x end
  splits[i] = lap
  local parts = scenes["pd-stadium"].parts
  for _, section in ipairs({lap.north, lap.south}) do
    for _, key in ipairs(section) do parts[#parts+1] = key end
  end
end

local function original(e, kind)
  return e and e.valid and e.type == kind and e.force == game.forces.neutral
end

local function yard_available()
  return prototypes.quality[S.REJECT.quality] and prototypes.item[S.REJECT.name] and prototypes.item[PIPE.name]
end

function S.bind(name, parts, work)
  local spec = scenes[name]
  if not spec then return end
  local refs = {}
  if spec.read then
    for _, id in ipairs(spec.read) do
      local e = parts[id == "ration" and "cache" or id]
      if original(e, "container") then refs[id] = e end
    end
  elseif spec.goal == "yard" then
    -- Commissioning verified the exact filter. Remember the rolled input,
    -- not the stock a player happens to see at the next discovery sweep.
    if work.scene ~= "pipe" or not original(work.point,"inserter")
      or not original(parts.source,"container") or not original(parts.output,"container")
      or not yard_available() then return end
    local input = parts.source.get_inventory(defines.inventory.chest)
    local pipes = input.get_item_count(PIPE)
    if pipes == 0 or input.get_item_count(S.REJECT) == 0 then return end
    work.yard_pipes = pipes
    refs.source, refs.output, refs.arm = parts.source, parts.output, work.point
  elseif spec.product then
    local machine = work.mill or work.point
    if not (original(machine, "furnace") or original(machine, "assembling-machine"))
      or not original(parts.output, "container") then return end
    refs.machine, refs.output = machine, parts.output
  else
    if spec.goal == "line" and work.scene ~= "span" then return end
    local n = 0
    for _, id in ipairs(spec.parts) do
      local kind = spec.kind or (id == "runners" and "container" or "transport-belt")
      if original(parts[id], kind) then refs[id], n = parts[id], n+1 end
    end
    if n < (spec.goal == "embers" and 2 or #spec.parts) then return end
    if spec.replay == "reel" and original(parts.reel,"container") then refs.reel = parts.reel end
  end
  if next(refs) then return refs end
end

local function present(s, e, force)
  if not (e.valid and e.surface_index == s.surface and (e.force == force or e.force == game.forces.neutral)) then return false end
  local at = e.position
  return math.abs(at.x-s.x) <= s.half and math.abs(at.y-s.y) <= s.half
end

function S.observed(s)
  local spec = scenes[s.name]
  return spec and not s.resting and not spec.read and spec.goal ~= "yard" and (spec.goal ~= "race" or s.splits ~= nil)
end

-- Only an explicit local open can authorise another showing or race. Never
-- re-run commissioning, reload the belts or replace a missing fuel box.
function S.rearm(s)
  local key = scenes[s.name].replay
  if key and s.refs[key] then
    s.resting, s.splits, s.frame, s.power = true, nil, nil, nil
    s.encore, s.cut = nil, nil
    return true
  end
end

function S.pending(s, seen, force)
  local spec = scenes[s.name]
  if not spec then return false end
  if spec.goal == "yard" and not yard_available() then return false end
  -- A second copy can be in flight when the first one finishes. It may
  -- offer a replay, never auto-start one or develop another copy of the page.
  if seen[spec.goal] and not s.encore and not s.resting and not S.rearm(s) then return false end
  local n = 0
  for id, e in pairs(s.refs) do
    if not present(s, e, force) or spec.read and seen[id] then
      if not spec.read and spec.goal ~= "embers" and (id ~= "reel" or s.resting) then return false end
      s.refs[id] = nil
    else n = n+1 end
  end
  return n >= (spec.goal == "embers" and 2 or 1)
end

local STOPS = { {-2.25,0.5}, {0.5,2.4}, {2.4,0.5} }
function S.hint(s)
  local spec = scenes[s.name]
  if spec.product then return msg("do-shift", prototypes.item[spec.product] and prototypes.item[spec.product].localised_name or spec.product) end
  if spec.goal == "stones" then return msg("do-stones", (s.step or 0)+1) end
  if spec.goal == "yard" and s.inspect_next then return msg("yard-" .. s.inspect_next) end
  if s.resting then return msg("replay-" .. spec.goal) end
  if s.splits then return msg("do-running") end
  return msg("do-" .. (spec.hint or spec.goal))
end

-- A lead points at the surviving object or the next stop, never a scan of
-- the area. Keep the route usable after the chalk fades or with notices off.
function S.guide(s)
  local spec, hint = scenes[s.name], S.hint(s)
  local target
  if spec.read then
    local numbers = {}
    for _, id in ipairs(spec.read) do
      local e = s.refs[id]
      if e then
        target = target or e
        if spec.read == cases then numbers[#numbers+1] = id:sub(5) end
      end
    end
    if #numbers > 0 then hint = msg("cases",table.concat(numbers,", ")) end
  elseif s.resting then target = s.refs[spec.replay]
  elseif spec.goal == "yard" then target = s.refs[s.inspect_next or "arm"]
  elseif spec.product then target = s.refs.output
  elseif spec.goal == "stones" then
    local at = STOPS[(s.step or 0)+1]
    return hint, { x=s.x+at[1], y=s.y+at[2] }
  elseif s.splits then
    hint = msg("splits",s.splits[1],s.splits[2],hint)
  elseif spec.goal == "film" and s.frame then
    hint = msg("frame",s.frame,hint)
  else
    for _, key in ipairs(spec.parts) do
      if s.refs[key] then target = s.refs[key]; break end
    end
  end
  return hint, target and target.position or s
end

function S.show(s, force)
  local g, spec = pen(s, force), scenes[s.name]
  if spec.goal ~= "line" then g.text(0, -s.half-1.6, S.hint(s), GOLD, 0.95) end
  if spec.product then
    local at = s.refs.output.position
    g.dot(at.x-s.x,at.y-s.y,0.88,GOLD,true)
  elseif spec.goal == "yard" then
    for _, key in ipairs(spec.parts) do
      local at = s.refs[key].position
      g.dot(at.x-s.x,at.y-s.y,0.8,key == "source" and GOLD or ICE,true)
    end
  elseif spec.read then
    for id, e in pairs(s.refs) do
      local at = e.position
      g.text(at.x-s.x, at.y-s.y-1.15, id:match("^case(%d+)$") or "?", ICE)
    end
  elseif spec.goal == "nursery" then g.dot(3.5,-5.5,1.1,ICE,true)
  elseif spec.goal == "home" then g.text(-8,11,"301",GOLD,1.5)
  elseif spec.goal == "stones" then
    for i, t in ipairs(STOPS) do g.text(t[1],t[2],i,ICE) end
  end
end

local function contains(box, item)
  local inv = prototypes.item[item] and box.get_inventory(defines.inventory.chest)
  return inv and inv.get_item_count_filtered({ name = item }) > 0
end

-- Inspect the split at the original arm, not an empty input or a pipe
-- someone added to the output while the original stock was untouched.
local function sorted(s)
  local r = s.refs
  local arm = r.arm
  if not arm.use_filters or arm.inserter_filter_mode ~= "whitelist" or arm.filter_slot_count == 0
    or arm.pickup_target ~= r.source or arm.drop_target ~= r.output then return false end
  local f = arm.get_filter(1)
  if not f or f.name ~= PIPE.name or f.quality ~= PIPE.quality or f.comparator and f.comparator ~= "=" then return false end
  local input = r.source.get_inventory(defines.inventory.chest)
  local output = r.output.get_inventory(defines.inventory.chest)
  return input.get_item_count(PIPE) < s.baseline and input.get_item_count(S.REJECT) > 0
    and output.get_item_count(PIPE) > 0 and output.get_item_count(S.REJECT) == 0
end

-- The archive describes the label, not a promise of loot. Some cases may
-- roll zero items. A different item placed in the case is not the exhibit.
function S.open(s, key, player, show)
  local spec = scenes[s.name]
  if spec.read then
    local item = items[key]
    if item and not contains(s.refs[key], item) then return key, "label" end
    return key
  elseif spec.goal == "yard" then
    if not sorted(s) then s.inspect_next = nil
    elseif s.inspect_next == key then return "yard"
    else s.inspect_next = key == "source" and "output" or "source" end
    if show then player.print(S.hint(s), {sound=defines.print_sound.never}) end
  elseif key == "runners" and not s.splits then
    s.encore, s.resting, s.splits = s.resting, nil, {0, 0}
    if show then player.print(msg("do-running")) end
  elseif key == "reel" and s.resting then
    s.encore, s.resting = true, nil
    if show then player.print(msg("do-film")) end
  end
end

-- Two three-tile checkpoints on each real belt. Record sightings of a
-- material, not the identity of a particular stack or an inferred lap time.
local RUNNERS = { "iron-plate", "copper-plate" }
local function passes(refs, keys, item)
  if not prototypes.item[item] then return false end
  local filter, line = { name=item }, defines.transport_line
  for _, key in ipairs(keys) do
    local belt = refs[key]
    if belt.get_transport_line(line.left_line).get_item_count(filter) > 0
      or belt.get_transport_line(line.right_line).get_item_count(filter) > 0 then return true end
  end
  return false
end

local function race(s, force, show)
  local marks = s.splits
  if not marks then return end
  for i, split in ipairs(splits) do
    local south = marks[i] == 0
    if passes(s.refs, south and split.south or split.north, RUNNERS[i]) then
      marks[i] = marks[i]+1
      if show then pen(s,force,180).text(0, south and 6+i or -6-i, i==1 and "Fe" or "Cu", LEAF, 1.4) end
    end
  end
  if marks[1] == 2 or marks[2] == 2 then
    local winner = marks[1] == marks[2] and "tie" or marks[1] == 2 and "iron" or "copper"
    if show then pen(s,force,300).text(0,2,winner == "tie" and "Fe = Cu" or winner == "iron" and "Fe" or "Cu",GOLD,2.1) end
    return "race", winner
  end
end

-- A four-frame slide show: an envelope unfolds into the last paper bird.
-- Each exposure lasts only until the next sample. With no power or audience
-- the screen goes dark; the reel keeps its place.
local function project(s, force)
  local i = s.frame
  local g = pen(s,force,120)
  for _, k in ipairs({-1,1}) do g.line(0.5,5,k*4.8,-4.2,GOLD) end
  g.line(-4.8,-5.25,4.8,-5.25,{0.04,0.07,0.14},76)
  local sunrise = i==4 and (s.cut == "sun" or s.cut == "both")
  g.dot(3,-5.6,0.6,GOLD,i==4 and not sunrise)
  if sunrise then
    for n=1,3 do g.line(2.2,-4.8+n*0.17,3.8,-4.8+n*0.17,GOLD,3) end
  end
  if i==4 and (s.cut == "flock" or s.cut == "both") then
    -- Six wingmen appear behind the bird from the envelope.
    for n=1,3 do
      local x = 1.8-1.75*n
      for _, sign in ipairs({-1,1}) do
        local y = -5.3+sign*(0.2+0.2*n)
        g.path({x-0.44,y-0.25,x,y,x+0.44,y-0.25},ICE,4)
      end
    end
  end
  if i == 1 then
    g.path({-4,-6,-1.5,-6,-1.5,-4.6,-4,-4.6,-4,-6,-2.75,-5,-1.5,-6},ICE,4)
  else
    local x, y = (i-3)*1.8, i==3 and -4.85 or -5.3
    local tip = i==2 and -4.65 or -6.2
    g.path({x-1.1,tip,x,y,x+1.1,tip},nil,6)
    g.line(x,y,x-0.45,y+0.25,ICE,4)
    for j=1,i-1 do g.line(x-1.1-j*0.65,y,x-1.4-j*0.65,y,ICE) end
  end
end

local function walk(s, player, show)
  if player.physical_vehicle then return end
  local i, p = (s.step or 0)+1, player.physical_position
  local stop = STOPS[i]
  if (p.x-s.x-stop[1])^2 + (p.y-s.y-stop[2])^2 <= 1.15^2 then
    s.step, s.last = i, game.tick
    if i == #STOPS then return "stones" end
    stop = STOPS[i+1]
  end
  if show and s.marked ~= game.tick then
    s.marked = game.tick
    pen(s,player.force,120).dot(stop[1],stop[2],1.15,LEAF,true)
  end
end

function S.sample(s, player, show, period)
  local spec = scenes[s.name]
  if s.resting or spec.read or s.last == game.tick then return end
  -- A second player may be standing on the right stone, but may not move
  -- a shared reel, split timer or sequence twice in the same sample.
  if spec.goal == "stones" then return walk(s, player, show) end
  s.last = game.tick
  local r, goal = s.refs, spec.goal
  if spec.product then
    -- Old stock alone is not a shift. Remember a matching batch so a slow
    -- unloader may finish after the furnace stops. These five layouts use
    -- recipes named for their products. No assumption about stack quality.
    if not s.batch then
      local done = r.machine.products_finished
      if done <= s.baseline then return end
      s.baseline = done
      local recipe = r.machine.get_recipe()
      if not recipe and r.machine.type == "furnace" then recipe = r.machine.previous_recipe end
      local name = recipe and recipe.name
      -- previous_recipe carries a RecipeID, not necessarily a simple string.
      if name and type(name) ~= "string" then name = name.name end
      if name ~= spec.product then return end
      s.batch = true
    end
    if contains(r.output, spec.product) then return goal end
  elseif goal == "nursery" then
    if contains(r.seed, "water-barrel") and (contains(r.seed, "bi-seed") or contains(r.seed, "seedling")) then return goal end
  elseif goal == "embers" then
    local n = 0
    for _, e in pairs(r) do
      local b = e.burner
      if b and b.currently_burning and b.remaining_burning_fuel > 0 then n = n+1 end
    end
    if n >= 2 then return goal end
  elseif goal == "race" then return race(s, player.force, show)
  elseif spec.kind == "lamp" then
    for _, key in ipairs(spec.parts) do
      if r[key].status ~= defines.entity_status.working then s.power = nil; return end
    end
    local stable = s.power == game.tick-period
    s.power = game.tick
    if not stable then return end
    if goal == "film" then
      s.frame = (s.frame or 0)+1
      if show then project(s, player.force) end
      if s.frame < 4 then return end
    end
    return goal
  end
end

-- A chapter is assembled in any order. Its last page gets a seal here,
-- at the actual place the team finished, even at the travelling exhibition.
local function seal(g, y, chapter)
  if chapter == "museum" then
    for n=1,12 do
      local a = n*math.pi/6
      g.dot(1.55*math.sin(a),y-1.55*math.cos(a),0.14,GOLD)
    end
    g.text(0,y,"XIII",ICE,1.4)
  elseif chapter == "water" then
    for i=-1,1 do g.path({-2,y+i*0.6,-1,y+i*0.6-0.3,1,y+i*0.6+0.3,2,y+i*0.6},ICE,4) end
  elseif chapter == "convoy" then
    for i=-2,2 do g.dot(i*1.1,y,0.32,GOLD,true) end
    g.path({-0.9,y-1.4,0,y-0.7,0.9,y-1.4},ICE,5)
  elseif chapter == "light" then
    for i=-1,1 do g.line(i,y-0.5,i,y+0.5,GOLD,14) end
    g.path({-2,y-0.6,0,y-1.5,2,y-0.6},ICE,4)
  else
    g.dot(0,y,1.4,ICE,true); g.path({0,y-1,0,y,0.5,y-0.8},GOLD,5)
  end
end

function S.develop(s, force, id, completed)
  local g = pen(s,force,600)
  local ref = s.refs[id]
  if ref then
    local at = ref.position
    g.dot(at.x-s.x,at.y-s.y,0.9,LEAF,true)
  end
  if completed then seal(g,s.half+5.4,completed) end
  if id == "drones" then
    for i=0,3 do
      local y = -6.5 + 2*i
      for _, k in ipairs(i == 0 and {0} or {-1,1}) do
        local x = k*i*1.7
        g.path({x-0.7,y-0.6,x,y,x+0.7,y-0.6},GOLD,5)
      end
    end
  elseif id == "convoy" then
    for i=0,4 do g.dot(i%2==0 and -2.6 or 3.4,i*5-10,0.45,GOLD,true) end
    g.text(-3.4,-12.1,"+ 1",ICE)
  elseif id == "crate" then
    for i=1,5 do g.line(i*0.6,i*0.6+i%2*0.5,i*0.6+0.26,i*0.6+i%2*0.5+0.26,GOLD,6) end
  elseif id == "runway" then
    for i=-2,2 do g.path({i*5-1,1,i*5,0,i*5-1,-1},LEAF,6) end
  elseif id == "nursery" then
    for i=0,4 do
      local x = -6.5 + 2*i
      g.path({x,6,x,4,x-0.7,3.55,x,4,x+0.7,3.3},LEAF,6)
    end
  elseif id == "stones" or id == "embers" then
    g.dot(0,0,2.8,GOLD,true)
    for i=0,7 do g.dot(2.8*math.cos(i*math.pi/4),2.8*math.sin(i*math.pi/4),0.18,ICE) end
  elseif id == "home" then
    g.path({0,14,0,10,-5,10,-8,10,-8,8.5},GOLD,6)
  elseif id == "well" then
    for i=1,3 do g.dot(0,0,i*0.6,ICE,true) end
  end
  if not s.stamp_until or s.stamp_until <= game.tick then
    g.text(0,s.half+2.9,msg("saved"),LEAF)
    s.stamp_until = game.tick+600
  end
end
return S
