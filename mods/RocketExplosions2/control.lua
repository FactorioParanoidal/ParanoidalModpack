-- RocketExplosions2 (Paranoidal fork of darkfrei's Rocket Explosions): every launch order may fail.
--
-- Success chance of a launch (decided when the launch is ordered):
--   base failure  = default chance * (0.1*a + 0.1*b + 0.8*a*b)
--   a = research factor ^ researched levels of "Rocket failure revision"
--   b = launch factor ^ experience of the force (successful launches + failed launches * failure share)
--   success       = min(1, (1 - base failure) * (1 + silo bonus) ^ successful launches of this place
--                          + quality bonus * quality steps of the silo above normal)
-- The launches of a place are kept per surface position: they stay when the silo is thrown back to a
-- construction site and rebuilt there.
--
-- A failure is carried out on the next tick. The first failure of a force is nuclear; later failures are
-- nuclear, a big blast or an accident, the heavier outcomes getting rarer with every failure:
--   nuclear  - atomic rocket on the silo; the silo becomes a stage 4 construction site of
--              Rocket-Silo-Construction (same quality, launches of the place kept, modules thrown out
--              on the ground around it, marked for deconstruction);
--   blast    - big explosion with fires and burning debris; the silo becomes a stage 4 site (as above);
--   accident - the rocket breaks up: burning debris flies around, the silo stays.
-- The site or silo keeps 2-15% of its health and cannot be damaged until the blast waves have passed and
-- no fire burns within 16 tiles (at most 10 minutes): a burning ground fire would otherwise finish it, and
-- a lost site or silo leaves a ghost nothing can build.
-- Launches on Blueprint Sandboxes surfaces never fail and count nothing.
-- Silos of EXEMPT_SILOS (the MIRV2 ballistic missile silo) are left alone: no roll, no label, no panel, no counts.
--
-- storage.forces[force index] = {failures, nuclear, blast, accident, won, forced}
-- storage.sites["surface:x:y"] = {launches, perfect}
-- storage.silos[unit number]   = {entity, label}  (rocket silos with a reliability label)
-- storage.pending              = scheduled jobs {tick, action, ...}; on_tick is registered only while
--                                there are jobs.

local REVISION = "rocket-failure-revision"
local RSC = "RocketSiloCon"
local replace_failed_silo = require("failure-site")
local PROTECT_TICKS = 240
local FIRE_CHECK_TICKS = 120
local FIRE_RADIUS = 16
local PROTECT_MAX_TICKS = 36000
local ALERT_TICKS = 1800
local HEALTH_MIN, HEALTH_MAX = 0.02, 0.15
local GUI = "re2_reliability"
-- number of random lines per message kind in locale (re2-quip.<kind>-N)
local QUIPS = {
	nuclear = 8, blast = 8, accident = 8, success = 10, first = 4, perfect = 4, rollback = 5,
}
local DEBRIS = 6
-- Rocket-silo type entities that are no space rockets (Paranoidal decision 2026-11-05): a ballistic missile flies to a
-- target on the map, its launch never fails and counts for nothing here. The type filter of the events still sees them.
local EXEMPT_SILOS = {["ballistic-missile-silo"] = true}

local function exempt(silo)
	return EXEMPT_SILOS[silo.name] == true
end

local function setting(name)
	return settings.global[name].value
end

local function percent(value)
	return string.format("%.1f%%", value * 100)
end

local function gps(surface, position)
	return string.format("[gps=%.1f,%.1f,%s]", position.x, position.y, surface.name)
end

local function quip(kind)
	return {"re2-quip." .. kind .. "-" .. math.random(QUIPS[kind])}
end

---------------------------------------------------------------------------------------------------
-- State

local function init_storage()
	storage.forces = storage.forces or {}
	storage.sites = storage.sites or {}
	storage.silos = storage.silos or {}
	storage.pending = storage.pending or {}
end

local function force_data(force)
	local data = storage.forces[force.index]
	if not data then
		data = {failures = 0, nuclear = 0, blast = 0, accident = 0}
		storage.forces[force.index] = data
	end
	return data
end

local function site_key(surface, position)
	return string.format("%d:%.1f:%.1f", surface.index, position.x, position.y)
end

local function site_data(surface, position, create)
	local key = site_key(surface, position)
	local data = storage.sites[key]
	if not data and create then
		data = {launches = 0}
		storage.sites[key] = data
	end
	return data
end

local function in_sandbox(entity, cache)
	if string.find(entity.force.name, "^bpsb%-sb%-") then return true end
	local surface = entity.surface
	if string.find(surface.name, "^bpsb%-lab%-") then return true end
	-- A renamed, non-isolated lab can have neither prefix. Resolve it through
	-- the lab owner; cache only within a single synchronous label refresh.
	local index = surface.index
	if cache and cache[index] ~= nil then return cache[index] end
	local api = remote.interfaces["blueprint-sandboxes"]
	local lab = api and api.is_lab_surface and remote.call("blueprint-sandboxes", "is_lab_surface", index) or false
	if cache then cache[index] = lab end
	return lab
end

-- Steps above normal along the "next" chain of qualities; defects and unknown qualities count 0.
local quality_steps
local function quality_step(quality)
	if not quality_steps then
		quality_steps = {}
		local seen, step = {}, 0
		local current = prototypes.quality["normal"]
		while current and not seen[current.name] do
			seen[current.name] = true
			quality_steps[current.name] = step
			step = step + 1
			current = current.next
		end
	end
	return quality_steps[quality.name] or 0
end

-- Highest finished level of rocket-failure-revision, -2 ... -6 and the infinite -7.
local function revision_level(force)
	local technologies = force.technologies
	local first = technologies[REVISION]
	if not (first and first.researched) then
		return 0
	end
	local level = 1
	local index = 2
	while true do
		local technology = technologies[REVISION .. "-" .. index]
		if not technology then
			break
		end
		if technology.researched then
			level = math.max(level, technology.prototype.max_level)
		else
			-- level of an unfinished technology = the level in research; the one before it is finished
			level = math.max(level, technology.level - 1)
			break
		end
		index = index + 1
	end
	return level
end

-- Shares of the outcomes of a failure, by the failures the force had before it.
local function outcome_shares(failures)
	if failures <= 0 then
		return {nuclear = 1, blast = 0, accident = 0}
	end
	local nuclear = math.max(0.03, 0.5 ^ failures)
	local blast = (1 - nuclear) * math.max(0.25, 0.9 - 0.1 * failures)
	return {nuclear = nuclear, blast = blast, accident = 1 - nuclear - blast}
end

-- Only labels share a research snapshot, and only within one synchronous pass.
-- Launch orders, panels and remote queries always read the live force.
local function reliability(silo, chance_only, revisions)
	local force = silo.force
	local data = force_data(force)
	local level = revisions and revisions[force.index]
	if not level then
		level = revision_level(force)
		if revisions then revisions[force.index] = level end
	end
	local successes = force.rockets_launched
	local experience = successes + data.failures * setting("re-failure-experience") / 100
	local a = (setting("re-research-factor") / 100) ^ level
	local b = (setting("re-launch-factor") / 100) ^ experience
	local base_failure = setting("re-default-failure-chance") / 100 * (0.1 * a + 0.1 * b + 0.8 * a * b)
	local site = site_data(silo.surface, silo.position)
	local launches = site and site.launches or 0
	local multiplier = (1 + setting("re-silo-bonus") / 100) ^ launches
	local quality = silo.quality
	local step = quality_step(quality)
	local quality_bonus = step * setting("re-quality-bonus") / 100
	-- A forced streak can overflow the site factor while base success is zero.
	local scaled = base_failure < 1 and (1 - base_failure) * multiplier or 0
	local success = math.min(1, scaled + quality_bonus)
	if chance_only then return success end
	return {
		level = level,
		successes = successes,
		failures = data.failures,
		experience = experience,
		base_success = 1 - base_failure,
		launches = launches,
		multiplier = multiplier,
		quality = quality.name,
		step = step,
		quality_bonus = quality_bonus,
		success = success,
		shares = outcome_shares(data.failures),
	}
end

---------------------------------------------------------------------------------------------------
-- Visibility: label over every rocket silo, a panel next to the silo window

local function label_color(success)
	if success >= 1 then
		return {r = 0.4, g = 1, b = 0.4}
	elseif success >= 0.9 then
		return {r = 1, g = 0.9, b = 0.3}
	elseif success >= 0.7 then
		return {r = 1, g = 0.6, b = 0.2}
	end
	return {r = 1, g = 0.3, b = 0.3}
end

-- Announce the first observed threshold crossing at this site. Preserve the old
-- launch-order random draw at its original place, even if a refresh announced first.
local function notify_perfect(silo, value, ordered)
	if value < 1 then return end
	local site = site_data(silo.surface, silo.position, true)
	if site.perfect then return end
	local phrase
	if ordered then
		site.perfect = true
		phrase = quip("perfect")
		if site.threshold_announced then return end
	else
		if site.threshold_announced then return end
		phrase = {"re2-quip.perfect-" .. (1 + silo.unit_number % QUIPS.perfect)}
	end
	site.threshold_announced = true
	silo.force.print({"", {"re2-message.perfect", gps(silo.surface, silo.position), site.launches}, " ", phrase},
		{color = {r = 0.5, g = 1, b = 0.5}})
end

local function update_label(record, changed, pass)
	local silo = record.entity
	if not (silo and silo.valid) then
		return false
	end
	if in_sandbox(silo, pass and pass.labs) then
		if record.label and record.label.valid then record.label.destroy() end
		record.label, record.label_force, record.below_perfect = nil, nil, nil
		return true
	end
	local value = reliability(silo, true, pass and pass.revisions)
	if value >= 1 and (record.below_perfect or (changed and record.below_perfect == nil)) then
		notify_perfect(silo, value, false)
	end
	record.below_perfect = value < 1
	local text = {"re2-label.reliability", percent(value)}
	local color = label_color(value)
	local alt = setting("re-label-alt-mode")
	local label = record.label
	if label and label.valid then
		label.text = text
		label.color = color
		label.only_in_alt_mode = alt
		if record.label_force ~= silo.force.index then label.forces = {silo.force} end
	else
		record.label = rendering.draw_text({
			text = text,
			color = color,
			surface = silo.surface,
			target = {entity = silo, offset = {0, -5.2}},
			forces = {silo.force},
			scale = 1.6,
			alignment = "center",
			vertical_alignment = "middle",
			only_in_alt_mode = alt,
		})
	end
	record.label_force = silo.force.index
	return true
end

local function forget(unit_number)
	local record = storage.silos[unit_number]
	if record and record.label and record.label.valid then
		record.label.destroy()
	end
	storage.silos[unit_number] = nil
end

local function watch_silo(record)
	if not record.registration then
		record.registration = script.register_on_object_destroyed(record.entity)
	end
end

local function track(silo, pass)
	if not (silo and silo.valid and silo.type == "rocket-silo" and silo.unit_number) then
		return
	end
	if exempt(silo) then
		forget(silo.unit_number) -- a label drawn before the exemption
		return
	end
	local record = storage.silos[silo.unit_number]
	if not record then
		record = {entity = silo}
		storage.silos[silo.unit_number] = record
	end
	watch_silo(record)
	update_label(record, false, pass)
end

local function label_pass()
	return {labs = {}, revisions = {}}
end

-- force: only the silos of this force (all when nil).
local function update_labels(force)
	local pass = label_pass()
	for unit_number, record in pairs(storage.silos) do
		local silo = record.entity
		if not (silo and silo.valid) then
			forget(unit_number)
		elseif exempt(silo) then
			forget(unit_number)
		elseif not force or silo.force == force then
			update_label(record, force ~= nil, pass)
		end
	end
end

local function add_row(table_element, caption, value, tooltip)
	table_element.add({type = "label", caption = caption, tooltip = tooltip})
	local label = table_element.add({type = "label", caption = value, tooltip = tooltip})
	label.style.font = "default-bold"
	return label
end

local function build_panel(player, silo)
	local relative = player.gui.relative
	if relative[GUI] then
		relative[GUI].destroy()
	end
	if in_sandbox(silo) or exempt(silo) then
		return
	end
	local r = reliability(silo)
	local frame = relative.add({
		type = "frame",
		name = GUI,
		caption = {"re2-gui.title"},
		direction = "vertical",
		anchor = {gui = defines.relative_gui_type.rocket_silo_gui, position = defines.relative_gui_position.right},
	})
	local inner = frame.add({type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"})
	local rows = inner.add({type = "table", column_count = 2})
	rows.style.horizontal_spacing = 16
	add_row(rows, {"re2-gui.research"}, tostring(r.level), {"re2-gui.research-tooltip"})
	add_row(rows, {"re2-gui.force-experience"},
		{"re2-gui.experience-value", r.successes, r.failures, string.format("%.1f", r.experience)},
		{"re2-gui.force-experience-tooltip", setting("re-failure-experience")})
	add_row(rows, {"re2-gui.base-success"}, percent(r.base_success), {"re2-gui.base-success-tooltip"})
	add_row(rows, {"re2-gui.silo-launches"},
		{"re2-gui.silo-value", r.launches, string.format("%.3f", r.multiplier)},
		{"re2-gui.silo-launches-tooltip", setting("re-silo-bonus")})
	add_row(rows, {"re2-gui.quality"},
		{"re2-gui.quality-value", "[quality=" .. r.quality .. "]", r.step, string.format("%.0f", r.quality_bonus * 100)},
		{"re2-gui.quality-tooltip", setting("re-quality-bonus")})
	inner.add({type = "line"})
	local total = inner.add({type = "table", column_count = 2})
	total.style.horizontal_spacing = 16
	local success = add_row(total, {"re2-gui.success"}, percent(r.success))
	success.style.font = "default-large-bold"
	success.style.font_color = label_color(r.success)
	if r.success < 1 then
		add_row(total, {"re2-gui.failure"}, percent(1 - r.success))
		add_row(total, {"re2-gui.outcomes"},
			{"re2-gui.outcomes-value", percent(r.shares.nuclear), percent(r.shares.blast), percent(r.shares.accident)},
			{"re2-gui.outcomes-tooltip"})
	end
	local footer = inner.add({type = "label", caption = r.success >= 1 and {"re2-gui.footer-perfect"} or {"re2-gui.footer"}})
	footer.style.single_line = false
	footer.style.maximal_width = 330
	footer.style.font_color = {r = 0.7, g = 0.7, b = 0.7}
end

local function update_panels(force)
	for _, player in pairs(force.connected_players) do
		local opened = player.opened_gui_type == defines.gui_type.entity and player.opened
		if opened and opened.valid and opened.type == "rocket-silo" then
			build_panel(player, opened)
		end
	end
end

local function refresh(force)
	update_labels(force)
	update_panels(force)
end

---------------------------------------------------------------------------------------------------
-- Scheduler

local on_tick
local running_jobs
local bind_saved_labels = false

local function register_tick()
	if bind_saved_labels or (storage.pending and #storage.pending > 0) then
		script.on_event(defines.events.on_tick, on_tick)
	else
		script.on_event(defines.events.on_tick, nil)
	end
end

local function schedule(job)
	-- A legacy nonempty queue with no minimum is scanned on its first tick.
	if #storage.pending == 0 or (storage.next_job_tick and job.tick < storage.next_job_tick) then
		storage.next_job_tick = job.tick
	end
	table.insert(storage.pending, job)
	register_tick()
end

---------------------------------------------------------------------------------------------------
-- Failures

local function throw_debris(surface, position, count, min_distance, max_distance)
	for _ = 1, count do
		local angle = math.random() * 2 * math.pi
		local distance = min_distance + math.random() * (max_distance - min_distance)
		local target = {x = position.x + math.cos(angle) * distance, y = position.y + math.sin(angle) * distance}
		surface.create_entity({
			name = "re2-rocket-debris-" .. math.random(DEBRIS),
			position = position,
			target = target,
			speed = distance / (50 + math.random(50)),
			force = "neutral",
		})
	end
end

local function protect(entity, fraction, tick)
	entity.health = entity.max_health * fraction
	local unit = entity.unit_number
	storage.silo_protections = storage.silo_protections or {}
	local protections = storage.silo_protections
	local record = protections[unit]
	if not record then
		record = {entity = entity, unit = unit, restore = entity.destructible, count = 0}
		protections[unit] = record
	end
	record.count = record.count + 1
	entity.destructible = false
	schedule({tick = tick + PROTECT_TICKS, action = "unprotect", protection = record, until_tick = tick + PROTECT_MAX_TICKS})
end

-- All deadlines, including ones already removed into the tick's due list,
-- follow the same record. Only a producer that retired the exact stage calls this.
local function transfer_stage_protection(previous_unit, successor)
	local protections = storage.silo_protections
	local record = protections and protections[previous_unit]
	if not record or record.entity.valid or not (successor and successor.valid) then return false end
	local unit = successor.unit_number
	if not unit or protections[unit] then return false end
	protections[previous_unit] = nil
	record.restore = record.restore and successor.destructible
	record.entity, record.unit = successor, unit
	protections[unit] = record
	successor.destructible = false
	return true, not record.restore
end

local function alert(force, entity, kind, tick)
	local recipients = {}
	for _, player in pairs(force.players) do
		recipients[#recipients + 1] = player
		player.add_custom_alert(entity, {type = "item", name = "rocket-silo"}, {"re2-alert." .. kind}, true)
	end
	force.play_sound({path = "utility/alert_destroyed"})
	schedule({tick = tick + ALERT_TICKS, action = "clear_alert", entity = entity, recipients = recipients, kind = kind})
end

-- The rocket and its cargo pod of a failed launch never leave: no on_rocket_launched, no ascending pod.
local function destroy_rocket(rocket)
	if rocket and rocket.valid then
		local pod = rocket.attached_cargo_pod
		if pod and pod.valid then
			pod.destroy()
		end
		if rocket.valid then rocket.destroy() end
	end
end

local function has_legacy_protection(entity)
	local function contains(jobs)
		for _, job in pairs(jobs or {}) do
			if job.action == "unprotect" and not job.protection and job.entity == entity then return true end
		end
	end
	return contains(storage.pending) or contains(running_jobs)
end

-- Replaces the silo by a stage 4 construction site (or, without Rocket-Silo-Construction, a new silo).
-- The modules of the silo are thrown out on the ground around the site (put back into a new silo).
-- Returns the surviving entity, whether it is a construction site, and dropped/retained module counts.
local function throw_back(silo, job)
	local owned = storage.silo_protections and storage.silo_protections[silo.unit_number]
	local keep = not silo.destructible and not owned and not has_legacy_protection(silo)
	return replace_failed_silo(silo, RSC, keep, transfer_stage_protection, job)
end

-- A failure belongs to the launch site, not to the next owner or to a
-- different surface reached by teleporting the silo during the one-tick delay.
local function at_launch_site(entity, surface, position, force)
	if not (entity and entity.valid) then return false end
	if not position then return true end -- pending order from an older save
	if not (surface.valid and force.valid) or entity.surface ~= surface or entity.force ~= force then return false end
	local p = entity.position
	return p.x == position.x and p.y == position.y
end

local function carry_out_failure(job, tick)
	local silo = job.silo
	destroy_rocket(job.rocket)
	if not at_launch_site(silo, job.surface, job.position, job.force) or in_sandbox(silo) or exempt(silo) then return end
	local surface, position, force = silo.surface, silo.position, silo.force
	local fraction = HEALTH_MIN + math.random() * (HEALTH_MAX - HEALTH_MIN)
	local kind = job.kind
	local target, rolled_back, dropped, retained
	if kind == "accident" then
		target = silo
		protect(silo, fraction, tick)
		surface.create_entity({name = "big-explosion", position = position})
		throw_debris(surface, position, 5 + math.random(4), 8, 24)
	else
		-- The replacement can raise events while this job is in the due list.
		job.force = force
		target, rolled_back, dropped, retained = throw_back(silo, job)
		force = job.force
		if not (surface.valid and force.valid) then return end
		if not at_launch_site(target, surface, position, force) then target = nil end
		if target then
			protect(target, fraction, tick)
		end
		if kind == "nuclear" then
			surface.create_entity({name = "atomic-rocket", position = position, target = target or position, speed = 1,
				force = "neutral"})
		else
			surface.create_entity({name = "re2-rocket-blast", position = position, target = target or position, speed = 1,
				force = "neutral"})
			throw_debris(surface, position, 8 + math.random(6), 10, 32)
		end
	end
	if target and target.valid then
		track(target)
		alert(force, target, kind, tick)
	end
	local where = gps(surface, position)
	local message = {"", {"re2-message.failure-" .. kind, where, percent(job.chance), job.number}, " ", quip(kind)}
	if target and target.valid then
		local health = string.format("%.0f%%", target.health / target.max_health * 100)
		if rolled_back then
			message = {"", message, "\n", {"re2-message.rollback", health}, " ", quip("rollback")}
		elseif kind ~= "accident" then
			message = {"", message, "\n", {"re2-message.rebuilt", health}}
		else
			message = {"", message, "\n", {"re2-message.accident-health", health}}
		end
	elseif kind ~= "accident" then
		message = {"", message, "\n", {"re2-message.rebuild-failed"}}
	end
	if dropped and dropped > 0 then
		message = {"", message, " ", {"re2-message.modules-dropped", dropped}}
	end
	if retained and retained > 0 then
		message = {"", message, " ", {"re2-message.modules-retained", retained}}
	end
	force.print(message, {color = {r = 1, g = 0.45, b = 0.35}})
	refresh(force)
end

local function run(job, tick)
	if job.action == "fail" then
		carry_out_failure(job, tick)
	elseif job.action == "unprotect" then
		local record = job.protection
		local entity = record and record.entity or job.entity
		local valid = entity and entity.valid
		if valid and tick < (job.until_tick or 0) and entity.surface.count_entities_filtered({type = "fire", position = entity.position, radius = FIRE_RADIUS, limit = 1}) > 0 then
			job.tick = math.min(tick + FIRE_CHECK_TICKS, job.until_tick)
			schedule(job)
			return
		end
		if record then
			record.count = record.count - 1
			if record.count == 0 then
				storage.silo_protections[record.unit] = nil
				if valid and (record.restore or record.legacy_release == entity) then entity.destructible = true end
			end
		elseif valid then
			-- An older deadline can expire under a newer guard which captured
			-- destructible=false. Defer that release, but only for this entity:
			-- a successor stage has its own underlying damage flag.
			local current = storage.silo_protections and storage.silo_protections[entity.unit_number]
			if not current then entity.destructible = true
			elseif current.entity == entity then current.legacy_release = entity end
		end
	elseif job.action == "refresh_surface" then
		local surface = job.surface
		if not (surface and surface.valid) then return end
		local pass = label_pass()
		for _, record in pairs(storage.silos) do
			local silo = record.entity
			if silo and silo.valid and silo.surface == surface then update_label(record, false, pass) end
		end
		for _, player in pairs(game.connected_players) do
			local opened = player.opened_gui_type == defines.gui_type.entity and player.opened
			if opened and opened.valid and opened.type == "rocket-silo" and opened.surface == surface then
				build_panel(player, opened)
			end
		end
	elseif job.action == "refresh_launch_count" then
		if job.force and job.force.valid then refresh(job.force) end
	elseif job.action == "clear_alert" then
		local entity = job.entity
		-- A legacy timeout has no message identity. Do not remove unrelated alerts.
		if entity and entity.valid and job.kind and job.recipients then
			local filter = {entity = entity, type = defines.alert_type.custom, icon = {type = "item", name = "rocket-silo"},
				message = {"re2-alert." .. job.kind}}
			for _, player in ipairs(job.recipients) do
				if player.valid then player.remove_alert(filter) end
			end
		end
	end
end

on_tick = function(event)
	if bind_saved_labels then
		bind_saved_labels = false
		for unit, record in pairs(storage.silos) do
			local silo = record.entity
			if silo and silo.valid and not exempt(silo) then watch_silo(record) else forget(unit) end
		end
		storage.silo_lifecycle_bound = true
	end
	if storage.next_job_tick and event.tick < storage.next_job_tick then return end
	local due, keep, earliest = {}, {}, nil
	for _, job in ipairs(storage.pending) do
		if job.tick <= event.tick then
			due[#due + 1] = job
		else
			keep[#keep + 1] = job
			if not earliest or job.tick < earliest then earliest = job.tick end
		end
	end
	storage.pending, storage.next_job_tick = keep, earliest
	running_jobs = due
	for _, job in ipairs(due) do
		run(job, event.tick)
	end
	running_jobs = nil
	register_tick()
end

---------------------------------------------------------------------------------------------------
-- Launch

local function pick_outcome(shares)
	local roll = math.random()
	if roll < shares.nuclear then
		return "nuclear"
	elseif roll < shares.nuclear + shares.blast then
		return "blast"
	end
	return "accident"
end

local function on_success(silo, r)
	local force = silo.force
	local data = force_data(force)
	local site = site_data(silo.surface, silo.position, true)
	site.launches = site.launches + 1
	local where = gps(silo.surface, silo.position)
	if not data.won and force.rockets_launched == 0 then
		data.won = true
		force.play_sound({path = "rocket-win"})
		force.print({"", {"re2-message.first-success", where, percent(1 - r.success)}, " ", quip("first")},
			{color = {r = 0.5, g = 1, b = 0.5}})
	elseif r.success < 1 then
		data.won = true
		-- Keep the original random draw even when nobody requests routine reports.
		local message = {"", {"re2-message.success", where, percent(1 - r.success)}, " ", quip("success")}
		for _, player in pairs(force.connected_players) do
			if settings.get_player_settings(player)["re-success-messages"].value then
				player.print(message, {color = {r = 0.7, g = 0.9, b = 0.7}})
			end
		end
	end
	notify_perfect(silo, reliability(silo, true), true)
end

script.on_event(defines.events.on_rocket_launch_ordered, function(event)
	local silo = event.rocket_silo
	-- before the forced outcome is taken: it waits for the next launch of a real rocket silo
	if not (silo and silo.valid) or in_sandbox(silo) or exempt(silo) then
		return
	end
	local force = silo.force
	local data = force_data(force)
	local r = reliability(silo)
	local forced = data.forced
	data.forced = nil
	local failed
	if forced then
		failed = forced ~= "success"
	else
		failed = math.random() >= r.success
	end
	if not failed then
		on_success(silo, r)
		refresh(force)
		return
	end
	local kind = forced and forced ~= "success" and forced or pick_outcome(r.shares)
	data.failures = data.failures + 1
	data[kind] = (data[kind] or 0) + 1
	schedule({
		tick = event.tick + 1,
		action = "fail",
		kind = kind,
		silo = silo,
		surface = silo.surface,
		position = silo.position,
		force = force,
		rocket = event.rocket,
		chance = 1 - r.success,
		number = data.failures,
	})
end)

---------------------------------------------------------------------------------------------------
-- Tracking and refresh events

local silo_filter = {{filter = "type", type = "rocket-silo"}}

local function on_built(event)
	track(event.entity or event.destination)
end

script.on_event(defines.events.on_built_entity, on_built, silo_filter)
script.on_event(defines.events.on_robot_built_entity, on_built, silo_filter)
script.on_event(defines.events.script_raised_built, on_built, silo_filter)
script.on_event(defines.events.script_raised_revive, on_built, silo_filter)
script.on_event(defines.events.on_entity_cloned, on_built, silo_filter)
script.on_event(defines.events.on_space_platform_built_entity, on_built, silo_filter)
script.on_event(defines.events.script_raised_teleported, function(event)
	local silo = event.entity
	if not (silo and silo.valid and silo.type == "rocket-silo") then return end
	if event.old_surface_index ~= silo.surface.index then forget(silo.unit_number) end
	track(silo)
end)
script.on_event(defines.events.on_surface_renamed, function(event)
	-- The sandbox owner's rename handler may follow ours in mod order.
	schedule({tick = event.tick + 1, action = "refresh_surface", surface = game.get_surface(event.surface_index)})
end)
script.on_event(defines.events.on_surface_deleted, function(event)
	local prefix = tostring(event.surface_index) .. ":"
	for key in pairs(storage.sites) do
		if string.sub(key, 1, #prefix) == prefix then storage.sites[key] = nil end
	end
end)

script.on_event(defines.events.on_object_destroyed, function(event)
	if event.type ~= defines.target_type.entity then return end
	local record = storage.silos[event.useful_id]
	if record and record.registration == event.registration_number then forget(event.useful_id) end
end)

-- force.rockets_launched grows when the cargo pod has left the surface, after on_rocket_launched.
script.on_event(defines.events.on_cargo_pod_finished_ascending, function(event)
	local pod = event.cargo_pod
	if event.launched_by_rocket and pod and pod.valid then
		-- The counter is engine-owned; read it after the ascent callback finishes.
		schedule({tick = event.tick + 1, action = "refresh_launch_count", force = pod.force})
	end
end)

local function on_research(event)
	local technology = event.research
	if string.sub(technology.name, 1, #REVISION) == REVISION then
		refresh(technology.force)
	end
end
script.on_event(defines.events.on_research_finished, on_research)
script.on_event(defines.events.on_research_reversed, on_research)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
	if event.setting == "re-success-messages" then return end
	if string.sub(event.setting, 1, 3) == "re-" then
		update_labels()
		if event.setting == "re-label-alt-mode" then return end
		for _, force in pairs(game.forces) do
			update_panels(force)
		end
	end
end)

script.on_event(defines.events.on_gui_opened, function(event)
	local entity = event.entity
	if entity and entity.valid and entity.type == "rocket-silo" then
		build_panel(game.get_player(event.player_index), entity)
	end
end)

script.on_event(defines.events.on_gui_closed, function(event)
	if event.gui_type == defines.gui_type.entity then
		local player = game.get_player(event.player_index)
		if player and player.gui.relative[GUI] then
			player.gui.relative[GUI].destroy()
		end
	end
end)

script.on_event(defines.events.on_forces_merging, function(event)
	-- A real merger transfers pending launches; a direct force change does not.
	local function transfer(jobs)
		for _, job in ipairs(jobs or {}) do
			if job.action == "fail" and job.force == event.source then job.force = event.destination end
		end
	end
	transfer(storage.pending)
	transfer(running_jobs)
	-- Inventory custody survives the loss of the source LuaForce. No automatic
	-- spill, recollection or reassignment via a subsequently reused index.
	for _, held in ipairs(storage.re2_modules or {}) do
		if held.force == event.source then held.force = event.destination end
	end
end)
script.on_event(defines.events.on_forces_merged, function(event)
	storage.forces[event.source_index] = nil
	refresh(event.destination)
end)

script.on_event(defines.events.on_force_reset, function(event)
	refresh(event.force)
end)

---------------------------------------------------------------------------------------------------
-- Lifecycle

local function scan()
	local pass = label_pass()
	for _, surface in pairs(game.surfaces) do
		for _, silo in pairs(surface.find_entities_filtered({type = "rocket-silo"})) do
			track(silo, pass)
		end
	end
	update_labels()
	storage.silo_lifecycle_bound = true
end

script.on_init(function()
	init_storage()
	scan()
end)

script.on_configuration_changed(function()
	init_storage()
	quality_steps = nil
	scan()
	register_tick()
end)

script.on_load(function()
	-- No game-state writes on load. Bind pre-existing label records once on tick.
	bind_saved_labels = not storage.silo_lifecycle_bound
	register_tick()
end)

---------------------------------------------------------------------------------------------------
-- Remote interface

remote.add_interface("RocketExplosions2", {
	transfer_stage_protection = transfer_stage_protection,
	-- A native clone may have copied the temporary false flag. The mover
	-- needs the underlying flag even if the last deadline expires in transit.
	stage_protection_restore = function(entity)
		if not (entity and entity.valid and storage.silo_protections) then return nil end
		local record = storage.silo_protections[entity.unit_number]
		if record and record.entity == entity then return record.restore end
	end,
	-- Table of the success chance parts for a rocket silo (see reliability()).
	get_reliability = function(silo)
		if silo and silo.valid and silo.type == "rocket-silo" and not exempt(silo) then
			return reliability(silo)
		end
	end,
	-- For scenarios and tests: the next launch order of the force succeeds ("success") or fails with
	-- the given outcome ("nuclear", "blast", "accident").
	set_next_outcome = function(force_name, outcome)
		local force = game.forces[force_name]
		if force and (outcome == "success" or outcome == "nuclear" or outcome == "blast" or outcome == "accident") then
			force_data(force).forced = outcome
		end
	end,
})
