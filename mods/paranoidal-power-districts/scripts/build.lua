-- Building, repairing and removing transformers and load banks with their hidden parts.
local S = require("shared")
local state = require("scripts.state")
local circuit = require("scripts.circuit")
local util = require("__core__/lualib/util")

local M = {}
local D = defines.direction
local copper = defines.wire_connector_id.pole_copper

local SEC_OUT = defines.electric_interface_mode.secondary_output
local MODES = {
  [1] = defines.electric_interface_mode.primary_input,
  [2] = defines.electric_interface_mode.secondary_input,
  [3] = defines.electric_interface_mode.tertiary_input,
}

-- Electricity -> heat/steam converters. A district with one gets no bonus: its steam could run generators of the
-- main grid and the bonus would then make energy from nothing.
-- 1) boilers and reactors with an electric energy source (Bio Industries solar boiler);
-- 2) crafting machines with an electric energy source that can craft a steam recipe giving about as much steam power
--    as they draw (Angels electric boilers are assembling machines: 1.21 MW -> 1.2 MW of 165 C steam). Cooling towers
--    and other machines whose steam heat comes from hot inputs are far from that ratio and stay ordinary machines.
local function steam_power_by_category()
  local steam = prototypes.fluid["steam"]
  if not steam then return {} end
  local ok, recipes = pcall(prototypes.get_recipe_filtered,
    { { filter = "has-product-fluid", elem_filters = { { filter = "name", name = "steam" } } } })
  if not ok then recipes = prototypes.recipe end
  local by_cat = {}
  for _, r in pairs(recipes) do
    -- hidden recipes (voiding sinks) and recipes with item inputs get their heat from chemistry, not from electricity
    local plain = not r.hidden
    if plain then
      for _, i in ipairs(r.ingredients) do
        if i.type ~= "fluid" then plain = false end
      end
    end
    for _, p in ipairs(plain and r.products or {}) do
      if p.type == "fluid" and p.name == "steam" and r.energy > 0 then
        local amount = util.product_amount(p)
        local temp = p.temperature or steam.default_temperature
        local watts = amount * (temp - steam.default_temperature) * steam.heat_capacity / r.energy
        if watts > 0 then
          for _, c in ipairs(r.categories) do
            local l = by_cat[c]
            if not l then
              l = {}
              by_cat[c] = l
            end
            l[#l + 1] = watts
          end
        end
      end
    end
  end
  return by_cat
end

function M.converter_names()
  local names = {}
  for _, ty in ipairs({ "boiler", "reactor" }) do
    for name, proto in pairs(prototypes.get_entity_filtered({ { filter = "type", type = ty } })) do
      if proto.electric_energy_source_prototype then names[#names + 1] = name end
    end
  end
  local by_cat = steam_power_by_category()
  for _, ty in ipairs({ "assembling-machine", "furnace" }) do
    for name, proto in pairs(prototypes.get_entity_filtered({ { filter = "type", type = ty } })) do
      local usage = proto.energy_usage -- J per tick
      if proto.electric_energy_source_prototype and usage and usage > 0 then
        local speed = proto.get_crafting_speed() or 1
        local hit = false
        for c in pairs(proto.crafting_categories or {}) do
          for _, w in ipairs(by_cat[c] or {}) do
            local ratio = w * speed / (usage * 60)
            if ratio >= 0.5 and ratio <= 2 then
              hit = true
              break
            end
          end
          if hit then break end
        end
        if hit then names[#names + 1] = name end
      end
    end
  end
  table.sort(names)
  return names
end

function M.alt_surface(surface)
  local owners = storage.alt_owners
  local record = owners and owners[surface.index]
  if record and record.main == surface and record.alt and record.alt.valid then return record.alt end
  local base = "ppd-hidden-" .. surface.index
  local name, suffix = base, 0
  while game.get_surface(name) do
    suffix = suffix + 1
    name = base .. "-" .. suffix
  end
  local alt = game.create_surface(name, {
    default_enable_all_autoplace_controls = false,
    autoplace_controls = {},
    autoplace_settings = {
      entity = { treat_missing_as_default = false, settings = {} },
      decorative = { treat_missing_as_default = false, settings = {} },
      tile = { treat_missing_as_default = false, settings = {} },
    },
    no_enemies_mode = true,
    peaceful_mode = true,
    width = 0, height = 0,
  })
  alt.generate_with_lab_tiles = true
  alt.show_clouds = false
  alt.always_day = true
  alt.freeze_daytime = true
  storage.alt_owners = owners or {}
  storage.alt_owners[surface.index] = {main = surface, alt = alt}
  for _, force in pairs(game.forces) do
    force.set_surface_hidden(alt, true)
  end
  storage.alt[surface.index] = alt
  return alt
end

local ALT_PARTS = {"ain", "aout", "ein", "eout"}

-- Indexes may be reused. Only a create record for the departed main surface
-- authorizes retirement. A legacy cache or unrelated contents are left alone.
function M.release_alt(index)
  local owners = storage.alt_owners or {}
  local r = owners[index]
  if r and r.main and r.main.valid then return false end
  local alt = storage.alt[index]
  storage.alt[index], owners[index] = nil, nil
  for i, other in pairs(storage.alt) do
    if not other.valid then storage.alt[i], owners[i] = nil, nil end
  end
  if not (r and alt and alt.valid and r.alt == alt and alt.deletable) then return false end
  for _, other in pairs(storage.alt) do if other == alt then return false end end
  local ours, n = {}, 0
  for _, m in pairs(storage.tr) do
    if m.surface == index then
      for _, k in ipairs(ALT_PARTS) do
        local e = m[k]
        if e and e.valid and e.surface == alt and e.unit_number then ours[e.unit_number] = e; n = n + 1 end
      end
    end
  end
  for _, e in pairs(alt.find_entities_filtered{limit = n + 1}) do
    if not e.unit_number or ours[e.unit_number] ~= e then return false end
  end
  return game.delete_surface(alt)
end

local function ensure_chunk(surface, pos)
  local c = { x = math.floor(pos.x / 32), y = math.floor(pos.y / 32) }
  if not surface.is_chunk_generated(c) then
    surface.request_to_generate_chunks(pos, 0)
    surface.force_generate_chunk_requests()
  end
end

local function offset(pos, d) return { x = pos.x + d[1], y = pos.y + d[2] } end

-- nominal with the tap, output cap (125 %, 150 % while boosting) for the input and the output interface
function M.apply_limits(m)
  local tier = S.TIERS[m.tier]
  local nominal = tier.nominal * (1 + S.TAP_STEP * (m.tap or 0)) / 60
  m.nominal = nominal
  m.max_rate = nominal * (m.boosting and S.BOOST or S.LIMIT)
  local eout = m.eout
  if eout and eout.valid then
    if eout.electric_interface_mode ~= SEC_OUT then eout.electric_interface_mode = SEC_OUT end
    -- A tap/research change or a replacement interface must not reopen an isolated output.
    eout.output_flow_limit = m.output_closed and 0 or m.max_rate
  end
  if m.rate and m.rate > m.max_rate then M.set_rate(m, m.max_rate) end
end

-- buffers hold two periods at the highest output the force can have (top tap, boost); idle draw by research
function M.size_buffers(m)
  local tier = S.TIERS[m.tier]
  local f = state.force(m.force)
  local top = tier.nominal * (1 + S.TAP_STEP * (f.taps or 0)) * (f.boost and S.BOOST or S.LIMIT) / 60
  local cap = top * (2 * storage.period + 10)
  m.cap = cap
  m.idle = tier.nominal * S.IDLE * (f.amorphous and S.AMORPHOUS or 1) / 60
  if m.ein and m.ein.valid then
    m.ein.electric_buffer_size = cap
    if m.ie_last and m.ie_last > cap then m.ie_last = cap end
  end
  if m.eout and m.eout.valid then
    m.eout.electric_buffer_size = cap
    -- A smaller buffer is not delivered energy. Keep only the measurable part
    -- of the last output baseline after a period/research change.
    if m.lo and m.lo > cap then m.lo = cap end
  end
  M.apply_limits(m)
end

-- J per tick the input may draw on top of the district's consumption to fill empty buffers (both in ~30 s)
function M.charge_rate(m)
  return 2 * m.cap / S.CHARGE_TICKS
end

-- how much the input takes from the main grid per tick; the engine fills the input buffer at most this fast.
-- 0.1.0 left the prototype limit (125 % of the nominal) and the buffer refilled in 2-3 ticks once a second.
function M.set_rate(m, rate)
  if rate < 0 then rate = 0 elseif rate > m.max_rate then rate = m.max_rate end
  local old = m.rate
  if old and old <= m.max_rate and ((rate == 0) == (old == 0)) and math.abs(rate - old) <= old * 0.001 + 1 then return end
  m.rate = rate
  if m.ein and m.ein.valid then m.ein.input_flow_limit = rate end
end

function M.apply_priority(m)
  if m.ein and m.ein.valid then
    local mode = MODES[m.prio] or MODES[2]
    if m.ein.electric_interface_mode ~= mode then m.ein.electric_interface_mode = mode end
  end
end

local function make(surface, name, pos, force, quality)
  local e = surface.create_entity({ name = name, position = pos, force = force, quality = quality, create_build_effect_smoke = false })
  if e then
    e.destructible = false
  end
  return e
end

local function bushing(e, input, reversed, quality)
  local tip = input and (reversed and S.TIP_IN_R or S.TIP_IN) or (reversed and S.TIP_OUT_R or S.TIP_OUT)
  return make(e.surface, input and S.POLE_IN or S.POLE_OUT, offset(e.position, tip), e.force, quality)
end

-- create whatever hidden part is missing; returns true when all parts are valid
function M.ensure_parts(m)
  local e = m.e
  if not (e and e.valid) then return false end
  local surface, force, pos = e.surface, e.force, e.position
  local tier = S.TIERS[m.tier]
  -- a recreated bushing loses its "plug here" icon with it: m.win/m.wout = nil makes the next check redraw it
  if not (m.pin and m.pin.valid) then
    if storage.bush and m.pin_unit then storage.bush[m.pin_unit] = nil end
    m.pin = bushing(e, true, e.direction == D.south, e.quality)
    m.win = nil
  end
  if not (m.pout and m.pout.valid) then
    if storage.bush and m.pout_unit then storage.bush[m.pout_unit] = nil end
    m.pout = bushing(e, false, e.direction == D.south, e.quality)
    m.wout = nil
  end
  local alt
  local apin, apout = { x = pos.x - 0.4, y = pos.y }, { x = pos.x + 0.4, y = pos.y }
  if not (m.ain and m.ain.valid and m.ein and m.ein.valid and m.aout and m.aout.valid and m.eout and m.eout.valid) then
    alt = M.alt_surface(surface)
    -- Healthy legacy helpers remain in service. When one needs replacement,
    -- never split the pair across rooms or create more parts on an unproven surface.
    for _, k in ipairs(ALT_PARTS) do
      local e = m[k]
      if e and e.valid and e.surface ~= alt then
        m.move_buffers = m.move_buffers or {input = m.ein and m.ein.valid and m.ein.energy or 0,
          output = m.eout and m.eout.valid and m.eout.energy or 0, rate = m.rate}
        for _, part in ipairs(ALT_PARTS) do
          local old = m[part]
          if old and old.valid then old.destroy() end
          m[part] = nil
        end
        break
      end
    end
    ensure_chunk(alt, apin)
    if math.floor(apin.x / 32) ~= math.floor(apout.x / 32) then ensure_chunk(alt, apout) end
  end
  if not (m.ain and m.ain.valid) then m.ain = make(alt, S.POLE_ALT, apin, force) end
  if not (m.aout and m.aout.valid) then m.aout = make(alt, S.POLE_ALT, apout, force) end
  local new_in = false
  if not (m.ein and m.ein.valid) then
    m.ein = make(alt, tier.eei_in, apin, force)
    if m.ein then m.ein.energy = 0 end
    m.ie_last = 0
    new_in = true
  end
  if not (m.eout and m.eout.valid) then
    m.eout = make(alt, tier.eei_out, apout, force)
    if m.eout then m.eout.energy = 0 end
    m.lo = 0
  end
  if not (m.pin and m.pout and m.ain and m.aout and m.ein and m.eout) then return false end
  M.register_bushings(m)
  M.size_buffers(m)
  -- An empty new input must not fill at the prototype limit before the first transfer sets the rate.
  if new_in or m.move_buffers then
    local rate = m.move_buffers and m.move_buffers.rate or M.charge_rate(m)
    m.rate = nil
    M.set_rate(m, rate)
  end
  M.apply_priority(m)
  M.check_links(m)
  local held = m.move_buffers
  if held then
    m.ein.energy = math.min(held.input, m.ein.electric_buffer_size)
    m.eout.energy = math.min(held.output, m.eout.electric_buffer_size)
    m.ie_last, m.lo = m.ein.energy, m.eout.energy
    m.lt = game.tick
    m.achievement_interval = nil
    m.move_buffers = nil
  end
  local wires = m.move_wires
  if wires then
    for k, targets in pairs(wires) do
      local con = m[k].get_wire_connector(copper, true)
      for _, target in ipairs(targets) do
        if target.valid and target.owner.surface == surface and target.owner.force == force then
          con.connect_to(target, true, defines.wire_origin.player)
        end
      end
    end
    m.move_wires = nil
  end
  return true
end

-- the script wires between the main-surface poles and the alt poles; a wire between input and output is cut
function M.check_links(m)
  local ci = m.pin.get_wire_connector(copper, true)
  local co = m.pout.get_wire_connector(copper, true)
  local ai = m.ain.get_wire_connector(copper, true)
  local ao = m.aout.get_wire_connector(copper, true)
  local scripted, player = defines.wire_origin.script, defines.wire_origin.player
  if not ci.is_connected_to(ai, scripted) then ci.connect_to(ai, false, scripted) end
  if not co.is_connected_to(ao, scripted) then co.connect_to(ao, false, scripted) end
  if ci.is_connected_to(co, player) then ci.disconnect_from(co, player) end
  if ci.is_connected_to(co, scripted) then ci.disconnect_from(co, scripted) end
end

local function apply_tags(m, tags)
  local t = tags and tags.ppd
  if type(t) ~= "table" then return end
  if type(t.name) == "string" then m.name = t.name end
  if type(t.color) == "number" and S.COLORS[t.color] then m.color = t.color end
  if t.prio == 1 or t.prio == 2 or t.prio == 3 then m.prio = t.prio end
  m.can_shed = t.can_shed and true or false
  m.reserve = t.reserve and true or false
  if t.guard ~= nil then m.guard = t.guard and true or false end
  if t.msg == "all" or t.msg == "alarms" or t.msg == "none" then m.msg = t.msg end
  m.sig = t.sig and true or false
  if type(t.cond) == "table" then m.cond = circuit.condition(t.cond) end
  local taps = state.force(m.force).taps or 0
  if type(t.tap) == "number" then m.tap = math.max(-taps, math.min(taps, math.floor(t.tap + 0.5))) end
  m.tap_auto = t.tap_auto and true or false
  if type(t.wires) == "table" then m.bp_wires = t.wires end
end

function M.tags_of(m)
  return { ppd = { reversed = m.e.direction == D.south, name = m.name, color = m.color, prio = m.prio,
    can_shed = m.can_shed, reserve = m.reserve,
    guard = m.guard, msg = m.msg, sig = m.sig, cond = m.cond, tap = m.tap, tap_auto = m.tap_auto } }
end

-- A fast replacement mines the old body and builds the new one in the same tick. Keep the actual
-- player terminals (including their wires) for that actor and tile only; the private links die with the old room.
function M.hold_replacement(m, event)
  local e = m.e
  -- The last item may already have left the cursor. Match the actual build, not the held stack.
  local target = e.get_upgrade_target()
  if target and not S.TIER_BY_NAME[target.name] then return end
  if not (event.player_index or event.robot) or e.to_be_deconstructed() then return end
  local rows = storage.ppd_replacements or {}
  rows[#rows + 1] = { tick = event.tick, player = event.player_index, robot = event.robot,
    surface = e.surface, force = e.force, pos = e.position, from = e.name, to = target and target.name, tags = M.tags_of(m),
    pin = m.pin, pout = m.pout }
  storage.ppd_replacements = rows
  m.pin, m.pout = nil, nil
end

local function take_replacement(entity, event)
  local rows = storage.ppd_replacements
  if not (rows and event and event.tick) then return end
  local p = entity.position
  for i, row in ipairs(rows) do
    if row.tick == event.tick and row.player == event.player_index and row.robot == event.robot
      and row.from ~= entity.name and (not row.to or row.to == entity.name)
      and row.surface == entity.surface and row.force == entity.force
      and row.pos.x == p.x and row.pos.y == p.y then
      table.remove(rows, i)
      if #rows == 0 then storage.ppd_replacements = nil end
      return row
    end
  end
end

function M.expire_replacements()
  for _, row in ipairs(storage.ppd_replacements) do
    if row.pin and row.pin.valid then row.pin.destroy() end
    if row.pout and row.pout.valid then row.pout.destroy() end
  end
  storage.ppd_replacements = nil
end

function M.add_transformer(entity, tags, event)
  local tier = S.TIER_BY_NAME[entity.name]
  local unit = entity.unit_number
  if storage.tr[unit] then return storage.tr[unit] end
  local did, dnum = state.new_did(entity.force.index)
  local m = {
    e = entity, unit = unit, tier = tier.index, force = entity.force.index, surface = entity.surface.index,
    did = did, dnum = dnum, color = ((dnum - 1) % #S.COLORS) + 1, prio = 2, can_shed = false, off = false,
    reserve = false, guard = true, msg = settings.global["ppd-default-messages"].value, sig = false, cond = nil,
    lo = 0, lt = game.tick, avg = 0, ld = 0, take = 0, saved = 0, status = "idle", since = game.tick,
    h5 = {}, h60 = {}, h600 = {}, hacc = 0, hdt = 0, hn = 0,
  }
  local replacement = take_replacement(entity, event)
  if replacement then
    m.pin, m.pout = replacement.pin, replacement.pout
    tags = replacement.tags
  end
  -- The body cannot be quarter-turned. A blueprint may omit the direction of a non-rotatable prototype.
  local tag = tags and tags.ppd
  if type(tag) == "table" and type(tag.reversed) == "boolean" then
    entity.direction = tag.reversed and D.south or D.north
  elseif entity.direction ~= D.south then
    entity.direction = D.north
  end
  apply_tags(m, tags)
  storage.tr[unit] = m
  storage.order_dirty = true
  storage.topo_dirty = true
  script.register_on_object_destroyed(entity)
  if m.guard then storage.guarded = storage.guarded + 1 end
  M.reset_signals(entity)
  M.ensure_parts(m)
  entity.custom_status = { diode = defines.entity_status_diode.yellow, label = { "ppd-status.idle" } }
  storage.next_plan = math.min(storage.next_plan, game.tick + 1)
  return m
end

-- bushing pole unit_number -> its transformer and side (blueprint wires between two transformers)
function M.register_bushings(m)
  storage.bush = storage.bush or {}
  if m.pin and m.pin.valid then
    m.pin_unit = m.pin.unit_number
    storage.bush[m.pin_unit] = { u = m.unit, s = "i" }
  end
  if m.pout and m.pout.valid then
    m.pout_unit = m.pout.unit_number
    storage.bush[m.pout_unit] = { u = m.unit, s = "o" }
  end
end

-- Keep both original poles live until *every* new connection has succeeded. Reuse the exact remote
-- connector, not just its owner (a switch has two), and include ghost wires and private script links.
local function copy_connections(m, old, new)
  for id, source in pairs(old.get_wire_connectors(false)) do
    local dest = new.get_wire_connector(id, true)
    if not dest then return false end
    for _, wire in pairs(source.connections) do
      local target = wire.target
      local origin = wire.origin or defines.wire_origin.player
      if not target.valid or target.owner == m.pin or target.owner == m.pout then return false end
      local check = origin == defines.wire_origin.player
      if check and not dest.can_wire_reach(target) then return false, "wire-reach" end
      if not dest.connect_to(target, check, origin) then return false end
    end
  end
  return true
end

function M.rotate(m)
  local e, pin, pout = m.e, m.pin, m.pout
  if not (pin and pin.valid and pout and pout.valid and m.ain and m.ain.valid and m.aout and m.aout.valid) then
    return false
  end
  local reversed = e.direction ~= D.south
  local next_in, next_out
  local success, ok, reason = pcall(function()
    next_in = bushing(e, true, reversed, pin.quality)
    next_out = bushing(e, false, reversed, pout.quality)
    if not (next_in and next_out) then return false end
    local copied, why = copy_connections(m, pin, next_in)
    if not copied then return false, why end
    copied, why = copy_connections(m, pout, next_out)
    if not copied then return false, why end
    local direction = reversed and D.south or D.north
    e.direction = direction
    return e.direction == direction
  end)
  if not (success and ok) then
    if next_in and next_in.valid then next_in.destroy() end
    if next_out and next_out.valid then next_out.destroy() end
    if not success then log("ppd: rotation cancelled: " .. tostring(ok)) end
    return false, reason
  end
  storage.bush[pin.unit_number], storage.bush[pout.unit_number] = nil, nil
  m.pin, m.pout = next_in, next_out
  M.register_bushings(m)
  pin.destroy()
  pout.destroy()
  M.check_links(m)
  m.win, m.wout = nil, nil
  storage.topo_dirty = true
  storage.next_plan = math.min(storage.next_plan, game.tick + 1)
  return true
end

function M.destroy_parts(m)
  if storage.bush then
    local pin = m.pin_unit or (m.pin and m.pin.valid and m.pin.unit_number)
    local pout = m.pout_unit or (m.pout and m.pout.valid and m.pout.unit_number)
    if pin then storage.bush[pin] = nil end
    if pout then storage.bush[pout] = nil end
  end
  m.pin_unit, m.pout_unit = nil, nil
  for _, k in ipairs({ "pin", "pout", "ain", "aout", "ein", "eout" }) do
    local x = m[k]
    if x and x.valid then x.destroy() end
    m[k] = nil
  end
  M.destroy_marks(m)
end

-- render objects drawn for a transformer: alt-mode status label, "plug here" icons (cap_in/cap_out: captions of
-- 0.2.0, kept here so the layout migration destroys them)
local MARKS = { "label", "icon_in", "icon_out", "cap_in", "cap_out", "lamp_lens", "lamp_halo", "lamp_light" }
function M.destroy_marks(m)
  for _, k in ipairs(MARKS) do
    local o = m[k]
    if o and o.valid then o.destroy() end
    m[k] = nil
  end
  m.lkey, m.win, m.wout = nil, nil, nil
end

function M.remove_transformer(unit)
  local m = storage.tr[unit]
  if not m then return end
  if m.guard then storage.guarded = math.max(0, storage.guarded - 1) end
  M.destroy_parts(m)
  storage.tr[unit] = nil
  storage.order_dirty = true
  storage.topo_dirty = true
  storage.next_plan = math.min(storage.next_plan, game.tick + 1)
end

-- 0.1.0 -> 0.2.0: the transformer no longer rotates. Old ones are turned to the one direction (their footprint is
-- now 4x2, it may overlap a neighbour until rebuilt) and their bushing poles move to the new tips with the wires.
function M.migrate_layout(m)
  local e = m.e
  if not (e and e.valid) then return end
  if e.direction ~= D.north then pcall(function() e.direction = D.north end) end
  M.relocate_poles(m)
end

-- Legacy migration only. Live rotation must not destroy the originals before checking the new wires.
function M.relocate_poles(m)
  local saved = {}
  for _, k in ipairs({ "pin", "pout" }) do
    local p = m[k]
    saved[k] = {}
    if p and p.valid then
      for _, c in pairs(p.get_wire_connector(copper, true).real_connections) do
        if c.origin == defines.wire_origin.player and c.target.owner ~= m.ain and c.target.owner ~= m.aout then
          saved[k][#saved[k] + 1] = c.target
        end
      end
      if storage.bush then storage.bush[p.unit_number] = nil end
      p.destroy()
    end
    m[k] = nil
  end
  M.ensure_parts(m)
  for _, k in ipairs({ "pin", "pout" }) do
    local con = m[k] and m[k].get_wire_connector(copper, true)
    if con then
      for _, target in ipairs(saved[k]) do
        if target.valid then con.connect_to(target, false, defines.wire_origin.player) end
      end
    end
  end
end

-- Rebuild the hidden geometry at an accepted body move, without continuing to
-- draw from the old network if any new helper cannot yet be placed.
function M.move_transformer(m)
  local function energy(e) return e and e.valid and e.energy or 0 end
  local held = m.move_buffers
  m.move_buffers = held or { input = energy(m.ein), output = energy(m.eout), rate = m.rate }
  local wires = m.move_wires or {}
  for _, k in ipairs({ "pin", "pout" }) do
    local p = m[k]
    if p and p.valid then
      local con = p.get_wire_connector(copper, false)
      if con then
        local targets = wires[k] or {}
        for _, connection in ipairs(con.real_connections) do
          if connection.origin == defines.wire_origin.player then targets[#targets + 1] = connection.target end
        end
        wires[k] = targets
      end
    end
  end
  m.move_wires = wires
  M.destroy_parts(m)
  m.surface = m.e.surface.index
  m.in_net, m.out_net, m.ps_bypass, m.gathered = nil, nil, nil, false
  storage.topo_dirty = true
  storage.next_plan = math.min(storage.next_plan, game.tick + 1)
  if M.ensure_parts(m) then return true end
  -- A partial rebuild must not participate in the district before the regular repair pass.
  M.destroy_parts(m)
  return false
end

-- our combinators output only what the script writes: drop sections that came from a blueprint, a pasted vanilla
-- combinator or anything else (removing a section never touches a shared logistic group)
M.reset_signals = circuit.reset

function M.add_load_bank(entity, tags)
  local unit = entity.unit_number
  if storage.lb[unit] then return storage.lb[unit] end
  M.reset_signals(entity)
  local t = tags and tags.ppd
  if type(t) ~= "table" then t = {} end
  local lb = { e = entity, unit = unit, force = entity.force.index,
    mode = (t.mode == 1 or t.mode == 2 or t.mode == 3) and t.mode or 1,
    w = type(t.w) == "number" and math.max(0, math.min(S.LOAD_BANK_MAX, t.w)) or 0, cur = 0 }
  storage.lb[unit] = lb
  M.ensure_load_bank(lb)
  script.register_on_object_destroyed(entity)
  return lb
end

function M.remove_load_bank(unit)
  local lb = storage.lb[unit]
  if not lb then return end
  if lb.eei and lb.eei.valid then lb.eei.destroy() end
  storage.lb[unit] = nil
end

function M.ensure_load_bank(lb)
  if lb.eei and lb.eei.valid then return true end
  local e = lb.e
  if not (e and e.valid) then return false end
  lb.eei = e.surface.create_entity({ name = S.LOAD_BANK_EEI, position = e.position, force = e.force, create_build_effect_smoke = false })
  if lb.eei then
    lb.eei.destructible = false
    local power = (lb.cur or 0) / 60
    lb.eei.power_usage = power
    lb.eei.electric_buffer_size = math.max(power * 4, 1)
    lb.eei.energy = math.min(lb.move_energy or 0, lb.eei.electric_buffer_size)
    lb.move_energy = nil
  end
  return lb.eei ~= nil
end

function M.move_load_bank(lb)
  local old = lb.eei
  if old and old.valid then lb.move_energy = old.energy; old.destroy() end
  lb.eei, lb.did = nil, nil
  M.ensure_load_bank(lb)
end

return M
