-- On-demand service readings, not a second registry or a second simulation.
-- A read cannot trigger a sweep, pay a trade, probe a teleport or chart land.
local R = require("legendary.relics")
local K = require("legendary.kit")
local M = {}
local PAGE, TTL = 4, 600
local BLUE, GOLD = {0.4,0.86,1}, {1,0.82,0.38}
local function msg(key, ...) return { "pd-service." .. key, ... } end
local function gps(e)
  local at = e.position
  return string.format("[gps=%d,%d,%s]", math.floor(at.x), math.floor(at.y), e.surface.name)
end

function M.clear(index)
  local L = storage.legend
  local marks = L and L.service_marks
  if marks and marks[index] then
    K.clear_renders(marks[index])
    marks[index] = nil
  end
end

local function ring(view, target, radius, color)
  K.keep(view,rendering.draw_circle{surface=view.surface, players={view.player}, target=target,
    radius=radius, color=color, filled=false, width=3, draw_on_ground=true, time_to_live=TTL},true)
end

-- Show the same working rule before the choice and on the way out. Look
-- at the final prototypes on demand, never poll placed passive buildings.
local function extra(item, force)
  local e = item.place_result
  if not e then return end
  if item.name == "pd-relic-minelayer" then return msg("mine-list", R.mine_types()) end
  if item.name == "pd-relic-prism-turret" and e.attack_parameters then
    return msg("range", e.attack_parameters.range)
  end
  if item.name == "pd-relic-archive" and e.type == "lab" then
    local packs = {}
    for _, name in ipairs(e.lab_inputs or {}) do
      if prototypes.item[name] then packs[#packs+1] = "[item=" .. name .. "]" end
    end
    if #packs > 0 then return msg("packs", table.concat(packs, " ")) end
  end
  if item.name == "pd-relic-daedalus-workshop" and e.type == "assembling-machine" then
    local accepts = e.crafting_categories or {}
    for _, name in ipairs({"iron-gear-wheel", "copper-cable", "pipe", "inserter", "iron-stick"}) do
      local recipe = force.recipes[name]
      if recipe and recipe.enabled and not recipe.hidden then
        for _, category in ipairs(recipe.categories) do
          if accepts[category] then return msg("example", recipe.localised_name) end
        end
      end
    end
  end
end

function M.guide(item, force)
  local rule = item.localised_description or { "item-description." .. item.name }
  local detail = extra(item, force)
  return detail and { "", rule, "\n", detail } or rule
end

-- Use exactly the same item, grade and bar boundaries as the exchange.
-- Enough input is not proof that the output fits its filters.
local function scales(e)
  local inv = e.get_inventory(defines.inventory.chest)
  local last = inv.supports_bar() and inv.get_bar()-1 or #inv
  local groups, ready, protected = {}, 0, 0
  local closest, missing
  for i=1,last do
    local stack = inv[i]
    local need = stack.valid_for_read and R.trade_size(stack.quality.name)
    if need and not R.exchangeable(stack) then
      protected = protected + stack.count
    elseif need then
      local key = stack.name .. ":" .. need
      local n = (groups[key] or 0) + stack.count
      groups[key] = n % need
      ready = ready + math.floor(n/need)
      local gap = need-groups[key]
      if not missing or gap < missing then closest, missing = stack, gap end
    end
  end
  local status = ready > 0 and msg("scales-ready",ready)
    or closest and msg("scales-short",closest.prototype.localised_name,closest.quality.localised_name,missing)
    or msg("scales-empty")
  if protected > 0 then return {"",status," ",msg("scales-protected",protected)} end
  return status
end

local function gate(view, r)
  local e = r.entity
  local n = view.numbers[e.unit_number]
  if #view.gates == 1 then return msg("alone") end
  local next_n = n % #view.gates + 1
  local target = view.gates[next_n]
  -- This is the actual search disc at this receiving gate, not a promise
  -- that a particular character or vehicle will fit inside it.
  ring(view,{entity=e,offset={0,1.6}},4,BLUE)
  K.keep(view,rendering.draw_text{surface=view.surface, players={view.player}, target={entity=e,offset={0,-1.7}},
    text=n .. " → " .. next_n, color=GOLD, alignment="center", scale=1.3, time_to_live=TTL},true)
  local text = msg("gate",n,next_n,gps(target))
  if r.blocked_target == target.unit_number then return {"",text," · ",msg("failed")} end
  return text
end

local function reading(view, r)
  local e, name = r.entity, r.name
  if name == "pd-relic-forerunner-gate" then return gate(view,r) end
  local charge = r.ready_at and r.ready_at > game.tick and {"pd-relic-action.charging",K.clock(r.ready_at-game.tick)}
  if name == "pd-relic-funeral-bell" then
    local first = view.first[name] == e
    if first then ring(view,{entity=e,offset={0,2}},8,BLUE) end
    return {"",msg(first and "bell" or "standby")," · ",charge or {"pd-relic-action.ready"}}
  end
  if name == "pd-relic-sun-obelisk" then
    ring(view,e,25,GOLD)
    return {"pd-relic-action.solar",r.panels or 0,string.format("%.2f",(r.extra or 0)*60/1000000)}
  end
  if name == "pd-relic-deep-drill" then return {"entity-description." .. name} end
  if name == "pd-relic-time-anchor" then
    if view.first[name] ~= e then return msg("standby") end
    if view.ready > game.tick then return msg("charging",K.clock(view.ready-game.tick)) end
    return msg("anchor",e.get_inventory(defines.inventory.chest).count_empty_stacks(false,false))
  end
  if name == "pd-relic-minelayer" then
    ring(view,e,5,GOLD); ring(view,e,14,BLUE)
    local n = R.mine_count(e)
    local stock = R.mine_stock(e.get_inventory(defines.inventory.chest),r.mine)
    local next_mine = stock and msg("mine-next",prototypes.item[stock.name].localised_name,
      prototypes.quality[stock.quality].localised_name) or msg("mine-empty",6-(r.cycles or 0)%6)
    local line = {"", n >= 24 and msg("mines-full") or msg("mines",n), " ", next_mine,
      " ", msg("mine-list",R.mine_types())}
    if r.mine and prototypes.item[r.mine] then
      line[6] = {"pd-relic-action.mine",prototypes.item[r.mine].localised_name}
      if not stock and r.mine ~= "land-mine" then line[4] = {"pd-relic-action.no-stock"} end
    end
    if r.mine_failed then line[#line+1] = {""," ",msg("mine-failed")} end
    return line
  end
  if name == "pd-relic-themis-scales" then
    local status = {"",scales(e)," · ",charge or {"pd-relic-action.ready"}}
    if r.last_made == nil then return status end
    local line = {"",status," ",msg("made",r.last_made)}
    if (r.last_blocked or 0) > 0 then
      line[#line+1] = {""," ",msg("scales-blocked",r.last_blocked)}
    end
    return line
  end
  if name == "pd-relic-hammer" then
    if not prototypes.item["artillery-shell"] then return msg("no-shells") end
    local status = msg("shells",e.get_item_count("artillery-shell"))
    return r.refused and {"",status," ",msg("refused")} or status
  end
  if name == "pd-relic-rescue-beacon" then
    -- Keep only the newest original pod. Never look up replacements or
    -- follow a captured, relocated or off-surface box through the fog.
    local pod = r.pod
    if pod and pod.valid and pod.surface_index == e.surface_index and K.dist(e.position,pod.position) <= 19
      and (pod.force == game.forces.neutral or pod.force == e.force) then
      ring(view,pod,1.3,GOLD)
      return msg("pod",gps(pod))
    end
    if r.landed ~= nil then return msg(r.landed and "landed" or "missed") end
  elseif name == "pd-relic-star-telescope" then
    if r.sightings ~= nil then return msg("telescope",r.sightings) end
  elseif name == "pd-relic-eternal-spring" then
    local fluid = prototypes.fluid[r.fluid or "crude-oil"]
    if fluid then return {"pd-relic-action.flow",fluid.localised_name,string.format("%.1f",r.flow or 0)} end
  elseif name == "pd-relic-champion-banner" or name == "pd-relic-healing-spring" then
    local banner = name == "pd-relic-champion-banner"
    ring(view,e,banner and 24 or 12,BLUE)
    if r.helped ~= nil then return msg(banner and "repair" or "heal",r.helped) end
  end
  return msg("unknown")
end

function M.report(player, page)
  if page then M.clear(player.index) end
  local L, rows, count = storage.legend, {}, 0
  local surface, force = player.physical_surface_index, player.force
  for _, r in pairs(L and L.relics or {}) do
    local e = r.entity
    if e.valid and e.surface_index == surface and e.force == force and R.SCRIPTED[r.name] then
      count = count+1
      if page then rows[count] = r end
    end
  end
  if not page then
    if count > 0 then player.print(msg("brief",count)) end
    return
  end
  if count == 0 then player.print(msg("empty")); return end
  -- Gate ring, bell and same-surface anchor all use the oldest live unit
  -- number first. Page boundaries must not split that ordering.
  table.sort(rows,function(a,b) return a.entity.unit_number < b.entity.unit_number end)
  local view = { first={}, gates={}, numbers={}, player=player.index, surface=surface,
    ready=L.anchor_ready and L.anchor_ready[force.index] or 0 }
  for _, r in ipairs(rows) do
    view.first[r.name] = view.first[r.name] or r.entity
    if r.name == "pd-relic-forerunner-gate" then
      view.gates[#view.gates+1] = r.entity
      view.numbers[r.entity.unit_number] = #view.gates
    end
  end
  local pages = math.ceil(#rows/PAGE)
  page = math.max(1,math.min(page,pages))
  player.print(msg("page",page,pages))
  for i=(page-1)*PAGE+1,math.min(page*PAGE,#rows) do
    local r = rows[i]
    local check = R.next_check(r,game.tick)
    local text = {"", {"entity-name." .. r.name}, " ", gps(r.entity), " · ", reading(view,r)}
    if check then text[#text+1] = msg("next",K.clock(check-game.tick)) end
    player.print(text)
  end
  if view.renders then
    L.service_marks = L.service_marks or {}
    L.service_marks[player.index] = { renders=view.renders }
  end
end
return M
