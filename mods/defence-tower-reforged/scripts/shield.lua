-- Defence tower: turret shields (from King's Turret Shields 1.110.0 by Kingdud; Paranoidal 9.111.0).
--
-- After "Shield generation" every defence tower of the force protects the eligible turrets of the force
-- inside its square (the repair zone, +-range tiles from the centre, growing with the range research).
-- Its shield is one hidden electric-energy-interface under the tower (the "buffer"); the electric
-- network recharges it without any Lua. The tower does not protect itself.
--
-- The engine delivers only the hits that would kill a covered turret (damage filter: turret type AND
-- final health <= 0). Such a hit is intercepted: the tower pays the whole hull and the turret
-- survives. Every other hit is left to the engine and repaired later from the shield, without repair
-- packs (the repair beams leave these turrets alone): each covered turret is looked at by a tick
-- schedule, every HOT ticks while it keeps being damaged, the gap doubling up to IDLE ticks once it
-- is not. Cost follows the turrets under fire and the hits that would kill, not the number of hits.
--
-- Who pays for a turret inside several towers: the one with the highest cached charge fraction. The
-- cache (g.est) is the buffer energy read at the tower's own shield look every TOWER_LOOK ticks and
-- after every payment, so choosing costs no engine call; one read and one write of the chosen buffer
-- per payment (looks of one tick share one read/write per tower). An emptied tower stops for
-- BROKEN_TICKS; a payment it cannot make goes on to the next one.
--
-- Area work (covering a tower square, the ring after a range research, switching towers to a new
-- shield level) is queued and spread: at most WORK_STEPS searches or switches per tick. A smaller
-- square only unlinks in Lua. An undamaged turret is looked at every IDLE ticks only: a hit that would
-- kill it is intercepted anyway, the looks only repair chip damage and give the eps back.
--
-- Engine costs measured on 2.0.77 (bench 2026-10-21): an event to a handler that reads it ~7 us,
-- an entity property read/write 0.15-0.3 us, a health write that makes an entity fully healthy
-- ~5.7 us (hence turrets under fire are repaired to t.top, just below their maximum, and get the
-- rest SUSTAIN ticks after the last damage).
local shared = require("kts_shared")
local A = require("scripts.area")

local S = {}

local cfg = shared.read(settings.startup)
local J_PER_HP = cfg.kj_per_hp * 1000
local MAX_LEVEL = cfg.research and cfg.max_level or 0

local TECH_BASE, TECH_SIZE, TECH_RATE = shared.tech_base, shared.tech_size, shared.tech_rate
local TOOL, TOWER, BUFFER_PREFIX = shared.tool, shared.tower, shared.buffer_prefix
local TURRET_TYPES = shared.turret_types
local BAR, STEPS = shared.bar_short, shared.bar_short_steps
local HIT, HIT_SMOKE = shared.hit_animation, shared.hit_smoke
local HIT_FRAMES, HIT_SPEED = shared.hit_frames, shared.hit_speed
local HIT_TICKS = math.floor(HIT_FRAMES / HIT_SPEED + 0.5) -- 30; 9 / 0.3 is 30.000000000000004
local UNPLUGGED = "utility/electricity_icon_unplugged"

local HOT = 3 -- ticks between looks at a turret damaged at its last look or just intercepted
local IDLE = 1800 -- longest gap between two looks at an undamaged turret
local UNPAID = 60 -- longest gap between two looks at a damaged turret no tower can repair now
local SUSTAIN = 60 -- ticks after the last seen damage a turret is kept eps below its maximum
local TOWER_LOOK = 30 -- ticks between two shield looks at a tower (cached charge, bar, power icon)
local BROKEN_TICKS = 10 -- an emptied tower neither repairs nor intercepts for this many ticks
local MIN_SAVE = 1 -- health points; an intercept that cannot give back this much is not made
local EMPTY = 1 -- J; a buffer below this counts as empty
local SPREAD = 30 -- first looks at new records are spread over this many ticks
local FX_INTERVAL = 5 -- a turret gets at most one bubble update per this many ticks
local EXTEND_BEFORE = 10 -- a bubble is extended when fewer ticks than this are left
local WORK_STEPS = 8 -- area searches (or tower level switches) per tick

local EAST, WEST, SOUTH = defines.direction.east, defines.direction.west, defines.direction.south
local KIND_PLAIN, KIND_FLUID, KIND_LASER = 1, 2, 3
local BAR_OFFSET = {0, 0.75}
local PLUG_OFFSET = {0.6, 0.25}

local ceil, min, max, abs = math.ceil, math.min, math.max, math.abs
local ring = A.ring

local TURRET_TYPE = {}
for _, t in ipairs(TURRET_TYPES) do
	TURRET_TYPE[t] = true
end

-- Links to the repair side (set by control.lua).
local hooks = {
	range_of = function() return 7 end, -- (force_index) half side of the tower square
	towers_at = function() return nil end, -- (surface_index, x, y) {[uid] = repair record} or nil
	force_changed = function() end, -- (force_index, on) the shield of a force was switched on/off
	turret_off = function() end, -- (turret) taken out of the shield by the toggle
	turret_on = function() end, -- (turret) given back to the shield by the toggle
	hot = function() end, -- (surface_index, x, y, tick) damage seen at a turret
	moved = function() end, -- coordinate a changed owner/site with the repair registry
}

function S.set_hooks(h)
	for k, v in pairs(h) do
		hooks[k] = v
	end
end

local animated = settings.global["kts-animated-effect"].value

-- Bound storage tables (bind()), all in storage.shield.
local gens -- [tower unit_number] = tower record, see add_gen()
local turrets -- [turret unit_number] = turret record, see new_record()
local disabled -- [turret unit_number] = {turret = LuaEntity, icon = LuaRenderObject}
local levels -- [force index] = {on = bool, size = int, rate = int, name = buffer prototype}
local buckets -- [tick] = array of keys: turret unit_number, or -tower unit_number
local stats -- counters, see S.init_storage()

local function bind()
	local s = storage.shield
	if s then
		gens, turrets, disabled, levels, buckets, stats = s.gens, s.turrets, s.disabled, s.levels, s.buckets, s.stats
	else
		gens, turrets, disabled, levels, buckets, stats = nil, nil, nil, nil, nil, nil
	end
end

---------------------------------------------------------------------------------------------------
-- Caches derived from prototypes and startup settings only (identical on every peer).
---------------------------------------------------------------------------------------------------
local stats_cache = {}
local function stats_of(lv)
	local s = stats_cache[lv.name]
	if not s then
		s = shared.stats(cfg, lv.size, lv.rate)
		stats_cache[lv.name] = s
	end
	return s
end

-- Only buildable player turrets: helpers such as the Bio Industries arboretum area (an
-- ammo-turret without player-creation) and hidden fakes are never protected.
local eligible_cache = {}
local function eligible(name)
	local v = eligible_cache[name]
	if v == nil then
		local p = prototypes.entity[name]
		v = p ~= nil and TURRET_TYPE[p.type] == true and not p.hidden and p.has_flag("player-creation")
		eligible_cache[name] = v
	end
	return v
end

local kind_cache = {}
local function kind_of(turret)
	local name = turret.name
	local k = kind_cache[name]
	if not k then
		if turret.type == "fluid-turret" then
			k = KIND_FLUID
		elseif name == "laser-turret" then
			k = KIND_LASER
		else
			k = KIND_PLAIN
		end
		kind_cache[name] = k
	end
	return k
end

local names_list
local function buffer_names()
	if not names_list then
		names_list = {}
		for size = 0, MAX_LEVEL do
			for rate = 0, MAX_LEVEL do
				names_list[#names_list + 1] = shared.buffer_name(size, rate)
			end
		end
	end
	return names_list
end

---------------------------------------------------------------------------------------------------
-- Research levels per force (stored: game state is not readable in on_load).
---------------------------------------------------------------------------------------------------
local function completed(tech)
	if not tech then
		return 0
	end
	local done = tech.researched and tech.level or tech.level - 1
	if done < 0 then
		return 0
	elseif done > MAX_LEVEL then
		return MAX_LEVEL
	end
	return done
end

local function compute_level(force)
	local on, size, rate
	if cfg.research then
		local techs = force.technologies
		local base = techs[TECH_BASE]
		on = base ~= nil and base.researched
		size, rate = completed(techs[TECH_SIZE]), completed(techs[TECH_RATE])
	else
		on = force.name ~= "enemy" and force.name ~= "neutral"
		size, rate = 0, 0
	end
	return {on = on, size = size, rate = rate, name = shared.buffer_name(size, rate)}
end

local function level(force_index)
	local lv = levels[force_index]
	if not lv then
		lv = compute_level(game.forces[force_index])
		levels[force_index] = lv
	end
	return lv
end

---------------------------------------------------------------------------------------------------
-- Tick schedule. on_tick is always registered (the repair side needs it too).
---------------------------------------------------------------------------------------------------
-- key: turret unit_number, or -unit_number of a tower. tick is always in the future.
local function schedule(key, tick)
	local list = buckets[tick]
	if list then
		list[#list + 1] = key
	else
		buckets[tick] = {key}
	end
end

local function look_at(t, tick)
	t.due = tick
	schedule(t.unit, tick)
end

-- Damage seen or intercepted: the next look comes within HOT ticks.
local function hot(t, tick)
	t.period = HOT
	local due = tick + HOT
	if not t.due or t.due > due then
		look_at(t, due)
	end
end

---------------------------------------------------------------------------------------------------
-- A scheduled volley shares balances, a lethal hit settles immediately.
---------------------------------------------------------------------------------------------------
local debit, flush = require("scripts.payment")(J_PER_HP, BROKEN_TICKS)
local function pay(t, hp, tick, minimum)
	return debit(t, gens, stats, hp, tick, minimum)
end

---------------------------------------------------------------------------------------------------
-- Turret records and coverage. t.gens: units of the covering towers by distance (then unit).
---------------------------------------------------------------------------------------------------
local function set_limits(t, turret)
	local max_health = turret.max_health
	t.max = max_health
	t.eps = max(0.01, max_health * 1e-6)
	t.top = min(max_health, max(MIN_SAVE, max_health - t.eps))
end

local function new_record(turret, tick)
	local p = turret.position
	local unit = turret.unit_number
	local t = {
		unit = unit, turret = turret, surface = turret.surface_index, x = p.x, y = p.y, force = turret.force_index,
		gens = {}, kind = kind_of(turret), seen = -SUSTAIN - 1, period = HOT, vis = 0, fx_exp = 0,
	}
	set_limits(t, turret)
	turrets[unit] = t
	look_at(t, tick + 1 + unit % SPREAD)
	return t
end

local function dist2(g, t)
	local dx, dy = g.x - t.x, g.y - t.y
	return dx * dx + dy * dy
end

local function link(t, g)
	if g.members[t.unit] then
		return
	end
	local list = t.gens
	local d = dist2(g, t)
	local i = #list
	while i >= 1 do
		local o = gens[list[i]]
		local od = dist2(o, t)
		if od < d or (od == d and o.unit < g.unit) then
			break
		end
		list[i + 1] = list[i]
		i = i - 1
	end
	list[i + 1] = g.unit
	g.members[t.unit] = true
	g.count = g.count + 1
	if #list == 1 then hooks.turret_on(t.turret) end
end

local function unlink(t, unit)
	local list = t.gens
	for i = 1, #list do
		if list[i] == unit then
			table.remove(list, i)
			return
		end
	end
end

-- Removing coverage is not a paid heal. A small real hit is indistinguishable from shield slack.
local function drop(t)
	turrets[t.unit] = nil
	t.due = nil
	local list = t.gens
	for i = 1, #list do
		local g = gens[list[i]]
		if g and g.members[t.unit] then
			g.members[t.unit] = nil
			g.count = g.count - 1
		end
	end
	t.gens = {}
	local fx = t.fx
	if fx and fx.valid then
		fx.destroy()
	end
end

-- The tower square, the same test as the repair side: the turret centre within +-range.
local function inside(g, x, y, r)
	return abs(x - g.x) <= r and abs(y - g.y) <= r
end

local function live_cover(g, surface, force, p, range)
	if not (g and g.on and g.surface == surface and g.force == force) then return false end
	local tower = g.entity
	if not (tower.valid and tower.surface_index == surface and tower.force_index == force) then return false end
	local pos = tower.position
	return abs(p.x - pos.x) <= range and abs(p.y - pos.y) <= range
end

-- Research alone does not transfer a target: coverage can still be queued or a helper missing.
-- An existing shield with an empty buffer still owns the turret; do not spend packs for it.
function S.handles(entity, name)
	if not (levels and eligible(name)) then return false end
	local unit, force = entity.unit_number, entity.force_index
	local t = turrets[unit]
	if not t or disabled[unit] or not level(force).on then return false end
	local surface, p, range = entity.surface_index, entity.position, hooks.range_of(force)
	for _, id in ipairs(t.gens) do
		local g = gens[id]
		if g and g.buf and g.buf.valid and live_cover(g, surface, force, p, range) then return true end
	end
	return false
end

-- A turret that is eligible, not switched off and inside at least one shielding tower of its force
-- gets a record. The towers near it come from the chunk map of the repair side.
local function cover_turret(turret, tick)
	local unit = turret.unit_number
	local t = turrets[unit]
	if disabled[unit] or not eligible(turret.name) then return nil end
	local p = turret.position
	local s, f = turret.surface_index, turret.force_index
	if not level(f).on then return nil end
	local list = hooks.towers_at(s, p.x, p.y)
	if not list then return nil end
	local r = hooks.range_of(f)
	for uid in pairs(list) do
		local g = gens[uid]
		if g and not g.members[unit] and live_cover(g, s, f, p, r) then
			t = t or new_record(turret, tick)
			link(t, g)
		end
	end
	return t
end

-- An individual entity can change force without a force-merge event. Cull
-- only obsolete links; a current-owner tower may already have linked it.
local function reconcile(t, tick, expand)
	local turret = t.turret
	local p, s, f = turret.position, turret.surface_index, turret.force_index
	if disabled[t.unit] or not level(f).on then
		drop(t)
		hooks.turret_off(turret)
		return nil
	end
	local moved = t.surface ~= s or t.force ~= f or t.x ~= p.x or t.y ~= p.y
	local r = hooks.range_of(f)
	for i = #t.gens, 1, -1 do
		local g = gens[t.gens[i]]
		if moved or not live_cover(g, s, f, p, r) then
			if g and g.members[t.unit] then
				g.members[t.unit] = nil
				g.count = g.count - 1
			end
			table.remove(t.gens, i)
		end
	end
	t.x, t.y, t.surface, t.force = p.x, p.y, s, f
	if moved or expand or #t.gens == 0 then cover_turret(turret, tick) end
	if #t.gens == 0 then
		drop(t)
		hooks.turret_off(turret)
		return nil
	end
	if t.max ~= turret.max_health then set_limits(t, turret) end
	return t
end

-- Links the turrets of one rectangle of the tower square +-r (called only for shielding towers).
local function cover_rect(g, rect, r, tick)
	local found = g.entity.surface.find_entities_filtered({area = rect, type = TURRET_TYPES, force = g.force})
	for i = 1, #found do
		local turret = found[i]
		local unit = turret.unit_number
		if not disabled[unit] and eligible(turret.name) then
			local p = turret.position
			if inside(g, p.x, p.y, r) then
				link(turrets[unit] or new_record(turret, tick), g)
			end
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Towers.
---------------------------------------------------------------------------------------------------
local function destroy_render(o)
	if o and o.valid then
		o.destroy()
	end
end

-- Creates, replaces or removes the hidden buffer for the force level. energy: carried energy
-- (nil = keep the current buffer energy).
local function set_level(g, lv, energy)
	local buf = g.buf
	local old_valid = buf ~= nil and buf.valid
	if not lv.on then
		if old_valid then
			buf.destroy()
		end
		g.buf, g.name, g.on, g.cap, g.est, g.pending = nil, nil, false, 0, 0, nil
		return true
	end
	if g.on and g.name == lv.name and old_valid then return true end
	if energy == nil then energy = old_valid and buf.energy or g.pending or 0 end
	local new = g.entity.surface.create_entity({
		name = lv.name, position = {g.x, g.y}, force = g.force, create_build_effect_smoke = false,
	})
	if not (new and new.valid) then
		if not old_valid then
			g.buf, g.name, g.on, g.cap, g.est, g.pending = nil, nil, false, 0, 0, energy
		end
		return false
	end
	new.destructible = false
	if old_valid then
		buf.destroy()
	end
	local st = stats_of(lv)
	energy = min(max(energy, 0), st.buffer)
	new.energy = energy
	g.buf, g.name, g.on, g.cap, g.est, g.pending = new, lv.name, true, st.buffer, energy, nil
	return true
end

-- The whole square of a shielding tower: one search.
local function cover_gen(g, tick)
	local r = hooks.range_of(g.force)
	cover_rect(g, ring(g.x, g.y, -1, r)[1], r, tick)
end

-- A tower follows the shield level of its force: new buffer, coverage when the shield comes on, its
-- turrets released when it goes off.
local function sync(g, tick)
	local was = g.on
	local ready = set_level(g, level(g.force), nil)
	if not ready then
		g.due = tick + TOWER_LOOK
		schedule(-g.unit, g.due)
	end
	if g.on and not was then
		g.last, g.paid = -1, 0
		cover_gen(g, tick)
		g.due = tick + 1
		schedule(-g.unit, g.due)
	elseif was and not g.on then
		for tu in pairs(g.members) do
			local t = turrets[tu]
			if t then
				unlink(t, g.unit)
				if #t.gens == 0 then
					drop(t)
					if not ready then hooks.turret_off(t.turret) end
				end
			end
		end
		g.members, g.count = {}, 0
		destroy_render(g.bar)
		destroy_render(g.plug)
		g.bar, g.plug, g.step = nil, nil, -1
	end
end

-- Queued work, one step per search or switch:
--   {op = "cover", unit}: the whole square of a tower whose shield is on
--   {op = "ring", unit, from, k}: the ring between +-from and the current range, rectangle k of 4
--   {op = "sync", unit}: the tower follows the shield level of its force
-- Steps done in the current tick: reset at the first use in a new tick, so no state between ticks.
local steps_tick, steps_used = -1, 0
local function spend(tick)
	if steps_tick ~= tick then
		steps_tick, steps_used = tick, 0
	end
	if steps_used >= WORK_STEPS then
		return false
	end
	steps_used = steps_used + 1
	return true
end

-- One step of a job; true when the job is finished.
local function step(job, tick)
	local g = gens[job.unit]
	if not (g and g.entity.valid) then
		return true
	end
	local op = job.op
	if op == "sync" then
		sync(g, tick)
		return true
	end
	if not g.on then
		return true -- switched off meanwhile; a sync covers it again when it comes back
	end
	if op == "cover" then
		cover_gen(g, tick)
		return true
	end
	local r = hooks.range_of(g.force)
	if r <= job.from then
		return true -- shrunk again meanwhile
	end
	local rects = ring(g.x, g.y, job.from, r)
	cover_rect(g, rects[job.k], r, tick)
	job.k = job.k + 1
	return job.k > #rects
end

-- The queue (saves of 9.112.0 have none until the configuration change; other mods may raise research
-- events before it).
local function queue()
	local s = storage.shield
	local q = s.queue
	if not q then
		q = {head = 1, tail = 0}
		s.queue = q
	end
	return q
end

local function run_queue(tick)
	local q = queue()
	while q.head <= q.tail and spend(tick) do
		local h = q.head
		if step(q[h], tick) then
			q[h] = nil
			q.head = h + 1
		end
	end
	if q.head > q.tail then
		q.head, q.tail = 1, 0
	end
end

-- Work asked for by an event: done at once while this tick's budget lasts and nothing waits, the rest
-- is queued.
local function work(job)
	local q = queue()
	if q.head > q.tail then
		local tick = game.tick
		while spend(tick) do
			if step(job, tick) then
				return
			end
		end
	end
	local t = q.tail + 1
	q.tail = t
	q[t] = job
end

local function add_gen(entity, energy, tick, broken)
	local unit = entity.unit_number
	local g = gens[unit]
	if g then
		return g
	end
	local p = entity.position
	g = {
		unit = unit, entity = entity, surface = entity.surface_index, x = p.x, y = p.y, force = entity.force_index,
		members = {}, count = 0, on = false, cap = 0, est = 0, paid = 0, last = -1, broken = broken or -1, step = -1,
	}
	gens[unit] = g
	script.register_on_object_destroyed(entity)
	if not set_level(g, level(g.force), energy or 0) then
		g.due = tick + TOWER_LOOK
		schedule(-unit, g.due)
	elseif g.on then
		work({op = "cover", unit = unit})
		g.due = tick + 1
		schedule(-unit, g.due)
	end
	return g
end

local function remove_gen(unit)
	local g = gens[unit]
	if not g then
		return
	end
	gens[unit] = nil
	g.due = nil
	local buf = g.buf
	if buf and buf.valid then
		buf.destroy()
	end
	destroy_render(g.bar)
	destroy_render(g.plug)
	for tu in pairs(g.members) do
		local t = turrets[tu]
		if t then
			unlink(t, unit)
			if #t.gens == 0 then
				drop(t)
			end
		end
	end
	g.members, g.count = {}, 0
end

-- Shield look at a tower: cached charge, charge bar, "no power" icon.
local function look_gen(g, tick)
	g.due = nil
	local entity = g.entity
	if not entity.valid then
		return -- on_object_destroyed removes the record
	end
	local pos = entity.position
	if entity.force_index ~= g.force or entity.surface_index ~= g.surface or pos.x ~= g.x or pos.y ~= g.y then
		hooks.moved(entity)
		return
	end
	local lv = level(g.force)
	if not lv.on or not g.on or not (g.buf and g.buf.valid) or g.name ~= lv.name then
		if not spend(tick) then
			g.due = tick + TOWER_LOOK
			schedule(-g.unit, g.due)
			return
		end
		sync(g, tick)
		if g.due or not g.on then return end -- retry, first look or disabled
	end
	local buf = g.buf
	local energy = buf.energy
	local cap = g.cap
	g.est = energy
	local step = 0
	if energy >= EMPTY then
		step = min(STEPS, max(1, ceil(energy * STEPS / cap - 1e-9)))
	end
	if step ~= g.step then
		local bar = g.bar
		if bar and bar.valid then
			bar.sprite = BAR .. step
		else
			g.bar = rendering.draw_sprite({
				sprite = BAR .. step, target = {entity = entity, offset = BAR_OFFSET}, surface = g.surface,
			})
		end
		g.step = step
	end
	-- Not full and not more than the payments since the last look explain: no recharge.
	local unplugged = g.last >= 0 and energy < cap - EMPTY and energy <= g.last - g.paid + EMPTY
	if unplugged ~= (g.plug ~= nil) then
		if unplugged then
			g.plug = rendering.draw_sprite({
				sprite = UNPLUGGED, target = {entity = entity, offset = PLUG_OFFSET}, surface = g.surface,
				x_scale = 0.5, y_scale = 0.5, render_layer = "entity-info-icon",
			})
		else
			destroy_render(g.plug)
			g.plug = nil
		end
	end
	g.last, g.paid = energy, 0
	g.due = tick + TOWER_LOOK
	schedule(-g.unit, g.due)
end

---------------------------------------------------------------------------------------------------
-- Turret look: repair from the towers.
---------------------------------------------------------------------------------------------------
local function look_turret(t, tick)
	t.due = nil
	local turret = t.turret
	if not turret.valid then
		drop(t) -- removed by any means; nothing else tracks covered turrets
		return
	end
	if reconcile(t, tick) ~= t then return end
	stats.looks = stats.looks + 1
	local h = turret.health
	local lost = t.max - h
	local eps = t.eps
	if lost > 1.5 * eps then
		t.seen = tick
		local paid = pay(t, t.top - h, tick)
		if paid > 0 then
			turret.health = h + paid
			stats.repairs = stats.repairs + 1
			stats.repaired_hp = stats.repaired_hp + paid
			t.period = HOT
			hooks.hot(t.surface, t.x, t.y, tick)
		else
			-- Empty, broken or switched off towers: look less often until one can pay.
			t.period = min(UNPAID, t.period * 2)
		end
	else
		-- Any positive gap between two engine floats is real. Retry a partial or
		-- unpaid top-up like other outstanding repairs, not like an idle turret.
		if lost > 0 and tick - t.seen > SUSTAIN then
			local paid = pay(t, lost, tick)
			if paid > 0 then
				turret.health = h + paid
				stats.giveback = stats.giveback + 1
				lost = t.max - turret.health
			end
		end
		t.period = min(lost > 0 and UNPAID or IDLE, t.period * 2)
	end
	look_at(t, tick + t.period)
end

function S.on_tick(event)
	local tick = event.tick
	local q = storage.shield.queue
	if q and q.head <= q.tail then
		run_queue(tick)
	end
	local list = buckets[tick]
	if not list then
		return
	end
	buckets[tick] = nil
	local later
	for i = 1, #list do
		local key = list[i]
		if key > 0 then
			local t = turrets[key]
			if t and t.due == tick then
				look_turret(t, tick)
			end
		else
			local g = gens[-key]
			if g and g.due == tick then
				later = later or {}
				later[#later + 1] = g
			end
		end
	end
	flush()
	if later then
		for i = 1, #later do
			local g = later[i]
			-- A second move in the same tick may have left two keys due now.
			-- Consume the live deadline only once, not once per old key.
			if gens[g.unit] == g and g.due == tick then look_gen(g, tick) end
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Intercepting a hit that would kill a covered turret: the hot path.
---------------------------------------------------------------------------------------------------
-- The bubble is one render object per turret. Under continued interception it is not drawn again:
-- shortly before it ends its time to live is extended, and it keeps looping.
local function hit_effect(t, turret, tick)
	t.vis = tick + FX_INTERVAL
	if not animated then
		local p = turret.position
		turret.surface.create_trivial_smoke({name = HIT_SMOKE, position = {p.x, p.y - 0.48}})
		return
	end
	local left = t.fx_exp - tick
	if left >= EXTEND_BEFORE then
		return
	end
	local fx = t.fx
	if left > 0 and fx and fx.valid then
		fx.time_to_live = HIT_TICKS
	else
		local dx, dy = -0.06, -0.38
		local kind = t.kind
		if kind == KIND_LASER then
			dx, dy = -0.04, -0.54
		elseif kind == KIND_FLUID then
			-- The flamethrower head is off-centre; the effect goes to its end, as in 1.1.
			local d = turret.direction
			if d == EAST then
				dx = -0.56
			elseif d == SOUTH then
				dy = -0.88
			elseif d == WEST then
				dx = 0.44
			else
				dy = 0.12
			end
		end
		-- Animation frames follow the game tick; the offset makes the bubble start at frame 0.
		t.fx = rendering.draw_animation({
			animation = HIT, target = {entity = turret, offset = {dx, dy}}, surface = turret.surface_index,
			time_to_live = HIT_TICKS, animation_speed = HIT_SPEED,
			animation_offset = -(tick * HIT_SPEED) % HIT_FRAMES + 0.001, render_layer = "wires",
		})
	end
	t.fx_exp = tick + HIT_TICKS
end

-- The engine has already applied the hit: the turret has 0 health and dies after the handlers
-- unless one gives health back. The tower pays the whole hull up to t.top (it also covers the not
-- yet repaired damage of earlier hits).
function S.on_lethal(event)
	local turret = event.entity
	if not (turrets and turret.valid) or (turret.health or 0) > 0 then
		return -- already destroyed or saved by another handler
	end
	local tick = event.tick
	local t = turrets[turret.unit_number]
	if t then
		local q = storage.shield.queue
		t = reconcile(t, tick, q and q.head <= q.tail)
	else
		-- A queued area scan must not postpone protection against a fatal hit.
		t = cover_turret(turret, tick)
	end
	if not t then return end
	local paid = pay(t, t.top, tick, MIN_SAVE)
	flush()
	if paid < MIN_SAVE then
		stats.lost = stats.lost + 1
		return
	end
	turret.health = paid
	stats.saved = stats.saved + 1
	if paid < t.top then
		stats.partial = stats.partial + 1
	end
	t.seen = tick
	hot(t, tick)
	hooks.hot(t.surface, t.x, t.y, tick)
	if tick >= t.vis then
		hit_effect(t, turret, tick)
	end
end

S.lethal_filter = {}
for _, t in ipairs(TURRET_TYPES) do
	S.lethal_filter[#S.lethal_filter + 1] = {filter = "type", type = t}
	S.lethal_filter[#S.lethal_filter + 1] = {filter = "final-health", comparison = "<=", value = 0, mode = "and"}
end

---------------------------------------------------------------------------------------------------
-- Switching turrets out of the shield and back (shortcut tool).
---------------------------------------------------------------------------------------------------
local function off_icon(turret)
	return rendering.draw_sprite({
		sprite = UNPLUGGED, target = {entity = turret, offset = {0.7, -0.8}}, surface = turret.surface_index,
		x_scale = 0.18, y_scale = 0.18, render_layer = "entity-info-icon",
	})
end

local function disable(turret)
	local unit = turret.unit_number
	if disabled[unit] then
		return
	end
	local t = turrets[unit]
	if t then
		drop(t)
	end
	disabled[unit] = {turret = turret, icon = off_icon(turret)}
	script.register_on_object_destroyed(turret)
	hooks.turret_off(turret)
end

local function enable(turret, tick)
	local unit = turret.unit_number
	local entry = disabled[unit]
	if not entry then
		return
	end
	destroy_render(entry.icon)
	disabled[unit] = nil
	cover_turret(turret, tick)
end

local function on_selected(event, on)
	if event.item ~= TOOL then
		return
	end
	local player = game.get_player(event.player_index)
	if not player then return end
	local entities = event.entities
	for i = 1, #entities do
		local turret = entities[i]
		if turret.valid and turret.force_index == player.force_index and eligible(turret.name) then
			if on then
				enable(turret, event.tick)
			else
				disable(turret)
			end
		end
	end
end

function S.on_player_selected_area(event)
	on_selected(event, false)
end

function S.on_player_alt_selected_area(event)
	on_selected(event, true)
end

---------------------------------------------------------------------------------------------------
-- Building, replacing, moving.
---------------------------------------------------------------------------------------------------
-- Off state of a turret destroyed by a script, for a replacement built at the same place in the
-- same tick (HeroTurrets promotes a turret by destroy + create).
local function stash(turret, tick)
	local unit = turret.unit_number
	local t = turrets[unit]
	if t then
		drop(t)
	end
	local entry = disabled[unit]
	if not entry then
		return
	end
	destroy_render(entry.icon)
	disabled[unit] = nil
	local carry = storage.shield.carry
	if carry.tick ~= tick then
		carry = {tick = tick}
		storage.shield.carry = carry
	end
	local p = turret.position
	carry[#carry + 1] = {surface = turret.surface_index, force = turret.force_index, kind = turret.type,
		x = p.x, y = p.y, off = true}
end

local function take_carried(turret, tick)
	local carry = storage.shield.carry
	if carry.tick ~= tick then
		return nil
	end
	local p = turret.position
	local surface = turret.surface_index
	for i = #carry, 1, -1 do
		local c = carry[i]
		if c.surface == surface and c.force == turret.force_index and c.kind == turret.type
			and c.x == p.x and c.y == p.y then
			table.remove(carry, i)
			return c
		end
	end
	return nil
end

local function built_turret(turret, tick, carried)
	if carried and carried.off then
		disable(turret)
		return
	end
	cover_turret(turret, tick)
end

-- Every non-ghost build reaches here (the repair side needs all of them); only towers and turrets matter.
function S.on_built(event)
	local entity = event.entity or event.destination
	if not (entity and entity.valid) then
		return
	end
	local name = entity.name
	if name == TOWER then
		add_gen(entity, 0, event.tick)
	elseif eligible(name) then
		built_turret(entity, event.tick, nil)
	end
end

function S.on_script_built(event)
	local entity = event.entity
	if not (entity and entity.valid) then
		return
	end
	local name = entity.name
	if name == TOWER then
		add_gen(entity, 0, event.tick)
	elseif eligible(name) then
		built_turret(entity, event.tick, take_carried(entity, event.tick))
	end
end

function S.on_script_destroy(event)
	local entity = event.entity
	if not (entity and entity.valid) then
		return
	end
	if entity.name == TOWER then
		remove_gen(entity.unit_number)
	elseif eligible(entity.name) then
		stash(entity, event.tick)
	end
end

function S.on_cloned(event)
	local clone = event.destination
	if not (clone and clone.valid) then
		return
	end
	local name = clone.name
	if clone.type == "electric-energy-interface" then
		-- A buffer copied by an area clone has no owner; the cloned tower gets its own.
		if name:sub(1, #BUFFER_PREFIX) == BUFFER_PREFIX then
			clone.destroy()
		end
		return
	end
	local source = event.source
	if name == TOWER then
		local g = source.valid and gens[source.unit_number]
		local energy = g and (g.buf and g.buf.valid and g.buf.energy or g.pending) or 0
		add_gen(clone, energy, event.tick, g and g.broken)
		return
	end
	if eligible(name) then
		built_turret(clone, event.tick, {off = source.valid and disabled[source.unit_number] ~= nil})
	end
end

local function same_site(record, entity)
	local p = entity.position
	return record and record.x == p.x and record.y == p.y
		and record.surface == entity.surface_index and record.force == entity.force_index
end

-- Native and Dolly notifications about the same accepted move converge on the
-- recorded pose; a later move to a different position in this tick still counts.
function S.on_moved(entity, tick)
	if not (entity and entity.valid) then
		return
	end
	local unit = entity.unit_number
	local name = entity.name
	if name == TOWER then
		local g = gens[unit]
		if same_site(g, entity) then return end
		local energy = g and (g.buf and g.buf.valid and g.buf.energy or g.pending) or 0
		remove_gen(unit)
		add_gen(entity, energy, tick, g and g.broken)
		return
	end
	if not eligible(name) then
		return
	end
	local t = turrets[unit]
	if same_site(t, entity) then return end
	if t then drop(t) end
	cover_turret(entity, tick)
end

function S.on_object_destroyed(event)
	if event.type ~= defines.target_type.entity then
		return
	end
	local unit = event.useful_id
	if gens[unit] then remove_gen(unit) end
	if turrets[unit] then drop(turrets[unit]) end
	disabled[unit] = nil
end

---------------------------------------------------------------------------------------------------
-- Research, forces, the zone size.
---------------------------------------------------------------------------------------------------
local function relevel(force)
	local fi = force.index
	local old = levels[fi]
	local lv = compute_level(force)
	levels[fi] = lv
	if old and old.on == lv.on and old.name == lv.name then
		return
	end
	-- Every tower of the force follows, a few per tick (new buffer, coverage on, turrets released off).
	for _, g in pairs(gens) do
		if g.force == fi then
			work({op = "sync", unit = g.unit})
		end
	end
	if (old and old.on or false) ~= lv.on then
		hooks.force_changed(fi, lv.on)
	end
end

function S.on_research(event)
	local research = event.research
	local name = research.name
	if name == TECH_BASE or name == TECH_SIZE or name == TECH_RATE then
		relevel(research.force)
	end
end

function S.on_force_event(event)
	relevel(event.force)
end

function S.on_force_created(event)
	levels[event.force.index] = compute_level(event.force)
end

-- The range research changed the square of every tower of the force from +-old to +-new. Larger: only
-- the ring is searched (queued); smaller: links outside the new square are dropped in Lua. Records
-- inside keep their schedule.
function S.range_changed(force_index, old, new)
	if new > old then
		for _, g in pairs(gens) do
			if g.force == force_index and g.on then
				work({op = "ring", unit = g.unit, from = old, k = 1})
			end
		end
		return
	end
	local tick = game.tick
	for _, t in pairs(turrets) do
		if t.force == force_index then
			if t.turret.valid then reconcile(t, tick) else drop(t) end
		end
	end
end

function S.on_runtime_mod_setting_changed(event)
	if event.setting == "kts-animated-effect" then
		animated = settings.global["kts-animated-effect"].value
	end
end

---------------------------------------------------------------------------------------------------
-- Lifecycle. control.lua: init_storage() + compute_levels(), then the repair rebuild, then
-- full_rescan() (coverage needs the repair zones).
---------------------------------------------------------------------------------------------------
local STAT_KEYS = {"saved", "partial", "lost", "looks", "repairs", "repaired_hp", "giveback", "fallback", "broken"}

function S.init_storage()
	local s = storage.shield or {}
	storage.shield = s
	s.gens = s.gens or {}
	s.turrets = s.turrets or {}
	s.disabled = s.disabled or {}
	s.levels = s.levels or {}
	s.buckets = s.buckets or {}
	s.carry = s.carry or {tick = -1}
	s.queue = s.queue or {head = 1, tail = 0}
	s.stats = s.stats or {}
	for _, k in ipairs(STAT_KEYS) do
		s.stats[k] = s.stats[k] or 0
	end
	bind()
end

function S.compute_levels()
	for fi in pairs(levels) do
		levels[fi] = nil
	end
	for _, force in pairs(game.forces) do
		levels[force.index] = compute_level(force)
	end
end

-- Rebuild buffers (including removal of ownerless ones) and coverage for the ordered repair snapshot.
function S.full_rescan(tower_groups)
	local tick = game.tick
	for unit, entry in pairs(disabled) do
		if not entry.turret.valid then
			disabled[unit] = nil
		end
	end
	for _, t in pairs(turrets) do
		drop(t) -- removes the bubble
	end
	local energy_of, broken_of = {}, {}
	for unit, g in pairs(gens) do
		energy_of[unit] = g.buf and g.buf.valid and g.buf.energy or g.pending
		broken_of[unit] = g.broken
		destroy_render(g.bar)
		destroy_render(g.plug)
	end
	local s = storage.shield
	s.gens, s.turrets, s.buckets, s.queue = {}, {}, {}, {head = 1, tail = 0}
	bind()
	S.compute_levels()
	local names = buffer_names()
	for _, surface in pairs(game.surfaces) do
		local found = surface.find_entities_filtered({type = "electric-energy-interface", name = names})
		for i = 1, #found do
			found[i].destroy()
		end
	end
	for _, found in ipairs(tower_groups) do
		for i = 1, #found do
			local e = found[i]
			if e.valid then add_gen(e, energy_of[e.unit_number] or 0, tick, broken_of[e.unit_number]) end
		end
	end
end

function S.on_load()
	bind()
end

---------------------------------------------------------------------------------------------------
-- Numbers for the command and the remote interface.
---------------------------------------------------------------------------------------------------
function S.coverage_pending()
	local q = storage.shield.queue
	return q and q.head <= q.tail
end

-- force_index nil: all forces. Returns towers with a shield, protected turrets, stored J.
function S.counts(force_index)
	local n_gens, n_turrets, energy = 0, 0, 0
	for _, g in pairs(gens) do
		if g.on and g.buf and g.buf.valid and (not force_index or g.force == force_index) then
			n_gens = n_gens + 1
			energy = energy + g.buf.energy
		end
	end
	for _, t in pairs(turrets) do
		if t.turret.valid and (not force_index or t.turret.force_index == force_index)
			and S.handles(t.turret, t.turret.name) then
			n_turrets = n_turrets + 1
		end
	end
	return n_gens, n_turrets, energy
end

-- Shield values of a force: nil if its shield is off, else the level and the buffer stats.
function S.force_info(force_index)
	local lv = level(force_index)
	if not lv.on then
		return nil
	end
	return lv, stats_of(lv)
end

function S.stats()
	local out = {}
	for k, v in pairs(stats) do
		out[k] = v
	end
	return out
end

S.J_PER_HP = J_PER_HP

return S
