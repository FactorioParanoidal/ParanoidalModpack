-- A party belongs to the active counter or the cold archive, never both.
-- Jobs pay for one nominal work tick at a time from a dedicated input-only buffer.
local shared = require "scripts.shared"
local reading = require "scripts.amount"
local telemetry = require "scripts.telemetry"
local M = {technology="pds-memory-archive", speed="pds-memory-archive-speed-1", auto="pds-memory-archive-auto",
	power_name="pds-archive-workpower", busy_signal="pds-archive-busy"}
local chest = defines.inventory.chest
local retry_delay = 300 -- game ticks, checked on the normal unit visit
local floor, min, max = math.floor, math.min, math.max
local handler

function M.researched(force)
	local tech = force.technologies[M.technology]
	return tech ~= nil and tech.researched
end

function M.level(force)
	local speed = force.technologies[M.speed]
	return speed and max(0, speed.level - 1) or 0
end

function M.duration(reference, level, operation)
	local ticks = (reference * 60 / 1e6) * (operation == "pack" and 1800 or 900) * 2^(-level / 2)
	return max(1, math.ceil(ticks))
end

function M.date(tick)
	local minutes = floor(tick / 3600)
	return {"pds-archive.date", string.format("%02d", floor(minutes / 1440)),
		string.format("%02d", floor(minutes / 60) % 24), string.format("%02d", minutes % 60)}
end

function M.auto_unlocked(force)
	local tech = force.technologies[M.auto]
	return tech ~= nil and tech.researched and M.researched(force)
end

-- Parse decimal groups as digits, not floating-point multiplication: protect
-- exact stock accounting even at the highest supported threshold.
local scale_digits = {3, 6, 9, 12}
function M.threshold(text, scale)
	local shift = scale_digits[scale]
	if not shift or #text > 32 then return end
	local whole, fraction = text:match("^%s*(%d+)[.,](%d+)%s*$")
	if not whole then whole, fraction = text:match("^%s*(%d+)%s*$"), "" end
	if not whole then return end
	whole, fraction = whole:gsub("^0+", ""), fraction:gsub("0+$", "")
	local count = reading.integer(whole, fraction, shift)
	if not count or count == 0 then return end
	local value = whole ~= "" and whole or "0"
	if fraction ~= "" then value = value .. "." .. fraction end
	return count, value
end

local function configure_auto(unit, config)
	-- A second operator can choose a different scale with the same item count,
	-- or re-arm while a draft is open. Do not equate that to an unchanged form.
	config.revision=((unit.archive_auto and unit.archive_auto.revision) or 0)+1
	unit.archive_auto = config
	local job = unit.archive_job
	if job and job.operation == "unpack" then
		-- Even applying the same threshold is new intent. Keep it with this
		-- job across loads; cancellation still wins over earlier settings.
		job.rearm_auto = config.enabled and config.threshold ~= nil or nil
	end
end

function M.set_auto_enabled(unit, enabled)
	local c = unit.archive_auto
	if (c and c.enabled or false) == enabled then return end
	configure_auto(unit, {enabled=enabled, threshold=c and c.threshold, value=c and c.value, scale=c and c.scale})
end

function M.set_auto_threshold(unit, text, scale)
	local c = unit.archive_auto
	if not (c and c.enabled) then return false end
	local threshold, value = M.threshold(text, scale)
	if not threshold then return false end
	configure_auto(unit, {enabled=true, threshold=threshold, value=value, scale=scale})
	return true
end

function M.available(unit, operation, sample)
	if unit.archive_job then return nil, "already-working" end
	local entity = unit.entity
	if entity.to_be_deconstructed() or entity.to_be_upgraded() then return nil, "marked" end
	local a = unit.archive
	if a and (a.item ~= unit.item or a.quality ~= unit.quality) then return nil, "archive-mismatch" end
	if operation == "pack" then
		if not M.researched(entity.force) then return nil, "unavailable" end
		if not unit.item then return nil, "empty" end
		if unit.output_only then return nil, "refused" end
	elseif operation ~= "unpack" or not a then return nil, "unavailable" end
	local inv = unit.inventory
	if not (inv and inv.valid and #inv == shared.buffer_slots) then return nil, "buffer-size" end
	-- Only a GUI refresh may reuse this physical snapshot for both actions.
	-- Starting always reads the live buffer and checks its exact identity.
	local physical = sample and sample.archive_physical
	if physical == nil then
		local contents = inv.get_contents()
		local first = contents[1]
		physical = first and first.count or 0
		if contents[2] or first and (first.name ~= unit.item or first.quality ~= unit.quality) then physical = false end
		if physical and physical > 0 and not unit.output_only and shared.unsafe_item(inv, sample) then
			physical = false
		end
		if sample then sample.archive_physical = physical end
	end
	if physical == false then return nil, "unexpected-stock" end
	-- An old cold party can become output-only after a prototype change.
	-- Do not close a native stack carrying data into a numeric counter.
	if unit.output_only and physical > 0 then return nil, "withdraw-native" end
	if unit.count > shared.max_item_count - (a and a.count or 0) or physical > shared.item_room(unit) then
		return nil, "limit"
	end
	local amount = unit.count + physical
	if operation == "pack" and not (amount > 0) then return nil, "empty" end
	return true, nil, amount, physical
end

local function job_cost(unit, operation, amount)
	local a = unit.archive
	local reference, merged_reference
	if operation == "pack" then
		reference = shared.nominal_power_usage(unit, amount)
		if a then
			local before = shared.nominal_power_usage(unit, a.count)
			local after = shared.nominal_power_usage(unit, a.count + amount)
			merged_reference = a.reference + (after - before)
		end
	else reference = a.reference end
	local level = M.level(unit.entity.force)
	return {reference=reference, merged_reference=merged_reference, ticks=M.duration(reference, level, operation)}
end

local function id(x)
	return type(x) == "string" and x or x and x.name
end

local function snapshot_buffer(entity, inv)
	local state = {minable=entity.minable_flag, override=entity.get_inventory_size_override(chest), filters={}}
	state.bar = inv.supports_bar() and inv.get_bar() or nil
	if inv.supports_filters() and inv.is_filtered() then
		-- A locked buffer usually has 300 identical filters. Store one immutable
		-- description for the run, preserving every index, hole and comparator.
		local last
		for i = 1, #inv do
			local f = inv.get_filter(i)
			if type(f) == "string" then state.filters[i] = f
			elseif f then
				local name, quality = id(f.name), id(f.quality)
				if not last or last.name ~= name or last.quality ~= quality or last.comparator ~= f.comparator then
					last = {name=name, quality=quality, comparator=f.comparator}
				end
				state.filters[i] = last
			end
		end
	end
	return state
end

local function restore_layout(inv, state)
	if state.bar and inv.supports_bar() then inv.set_bar(min(#inv + 1, state.bar)) end
	if not inv.supports_filters() then return true end
	local clear = inv.is_filtered()
	if not clear and not next(state.filters) then return true end
	local previous, valid, refused
	for i = 1, #inv do
		local f = state.filters[i]
		if f and f ~= previous then
			previous = f
			if type(f) == "string" then valid = prototypes.item[f] ~= nil
			else valid = (not f.name or prototypes.item[f.name]) and (not f.quality or prototypes.quality[f.quality]) end
		end
		if not valid then f = nil end
		if f or clear then
			local applied = inv.set_filter(i, f)
			if applied == false then refused = refused or i end
		end
	end
	if refused then return false, "filter refused at slot " .. refused end
	return true
end

local function restore_buffer(unit, state, finishing)
	local entity = unit.entity
	local override = state.override
	if (override or entity.prototype.get_inventory_size(chest,entity.quality)) ~= shared.buffer_slots then override = shared.buffer_slots end
	local old = entity.get_inventory(chest)
	local overflow = old and old.valid and #old > shared.buffer_slots and not old.is_empty() and game.create_inventory(#old) or nil
	local inv
	if finishing and not overflow then
		local ok, err = pcall(entity.set_inventory_size_override, chest, override)
		inv = entity.get_inventory(chest)
		if not (inv and inv.valid and #inv == shared.buffer_slots) then
			return false, ok and "wrong buffer size" or tostring(err)
		end
	else
		entity.set_inventory_size_override(chest, override, overflow)
		inv = entity.get_inventory(chest)
	end
	if overflow then
		for i=1,#overflow do if overflow[i].valid_for_read then shared.spill_stack(entity,overflow[i]) end end
		shared.preserve_overflow(entity,overflow)
	end
	unit.inventory = inv
	if not finishing then return restore_layout(inv, state) end
	-- A successful resize alone is not a successful reopen. If a native
	-- filter or bar write failed, keep both the stock and payment decision.
	local ok, applied, reason = pcall(restore_layout, inv, state)
	if ok and applied then return true end
	if inv.valid and inv.is_empty() then
		pcall(entity.set_inventory_size_override, chest, 0)
		unit.inventory = entity.get_inventory(chest)
	end
	return false, tostring(ok and reason or applied)
end

function M.migrate_filters(unit, old_item, old_quality)
	local job = unit.archive_job
	if not job or (old_item == unit.item and old_quality == unit.quality) then return end
	local replacement
	for i, filter in pairs(job.buffer.filters) do
		if filter == old_item or type(filter) == "table" and filter.name == old_item and
			(filter.quality or "normal") == (old_quality or "normal") then
			local comparator = type(filter) == "table" and filter.comparator or nil
			if not replacement or replacement.comparator ~= comparator then
				replacement = {name=unit.item, quality=unit.quality, comparator=comparator}
			end
			job.buffer.filters[i] = replacement
		end
	end
end

-- Use the native resize with overflow, not a bar: a barred inventory still has
-- native slots. Never resize a mixed/refused buffer into an item counter.
local function close_buffer(unit, physical)
	local entity, inv = unit.entity, unit.inventory
	local state = snapshot_buffer(entity, inv)
	local overflow = physical > 0 and game.create_inventory(#inv) or nil
	local ok = pcall(entity.set_inventory_size_override, chest, 0, overflow)
	local closed = entity.get_inventory(chest)
	local moved, foreign = 0, false
	if overflow then
		moved = shared.move_storable(overflow, unit.item, unit.quality, physical)
		foreign = not overflow.is_empty()
		shared.preserve_overflow(entity,overflow)
	end
	-- Engine hands removed stacks to us even if a partial resize ever fails.
	unit.count = unit.count + moved
	if not ok or not (closed and closed.valid) or #closed ~= 0 or moved ~= physical or foreign then
		-- Leave an unchanged buffer alone. Otherwise restore with all removed
		-- stock already credited, even when the intermediate handle was lost.
		if not (closed and closed.valid) or #closed ~= shared.buffer_slots or closed ~= inv or
			moved ~= 0 or entity.get_inventory_size_override(chest) ~= state.override then
			restore_buffer(unit, state)
		else unit.inventory = closed end
		return nil
	end
	unit.inventory = closed
	return state
end

local function set_source(unit, job, cap)
	local source = job.source
	if not (source and source.valid) then
		local entity = unit.entity
		source = entity.surface.create_entity {name=M.power_name, position=entity.position, force=entity.force}
		if not source then return false end
		source.destructible = false
		source.electric_interface_mode = defines.electric_interface_mode.secondary_input
		source.power_usage = 0
		source.energy = 0
		job.source = source
	end
	if source.electric_buffer_size ~= cap then source.electric_buffer_size = cap end
	return true
end

-- All long jobs use the same 240 sine samples. Keep only that one bounded
-- half-wave in Lua locals. Short jobs use the exact same formula directly.
local long_cycle = 480
local sine = {}

-- Complete cycles contain mirrored equal-duration samples; odd tail uses 100%.
-- Modulo arithmetic and a job-local seed vary the waves without drawing from map RNG.
function M.work_energy(job, index)
	local span = job.cycle
	local cycle, slot = floor(index / span), index % span
	if (cycle + 1) * span > job.ticks then return job.reference end
	local seed = (job.seed + cycle * 101) % 8191
	seed = (seed * seed * 17 + seed * 75 + 391) % 8191
	local amplitude = 0.35 + 0.60 * seed / 8190
	local half = span / 2
	local sign = ((slot < half) == (seed % 2 == 0)) and 1 or -1
	local phase = slot % half
	local sample = span == long_cycle and sine[phase]
	if not sample then
		sample = math.sin(math.pi * (phase + 0.5) / half)
		if span == long_cycle then sine[phase] = sample end
	end
	return job.reference * (1 + sign * amplitude * sample)
end

function M.sync()
	local jobs = storage.pds_archive_jobs
	script.on_nth_tick(1, jobs and next(jobs) and handler or nil)
end

local function stop_work(unit)
	local job = unit.archive_job
	if not job then return end
	if job.source and job.source.valid then job.source.destroy() end
	storage.pds_archive_jobs[unit.entity.unit_number] = nil
	unit.archive_job = nil
end

local function finish(unit, completed)
	local job = unit.archive_job
	if not job then return false end
	local guard = unit.archive_guard
	local restored, reason = restore_buffer(unit, job.buffer, true)
	if not restored then
		-- Hold the original stock and the terminal decision together. No
		-- further debit, unfreeze or second cancellation during recovery.
		if not job.reopen then
			job.reopen = {completed=completed}
			if job.source and job.source.valid then job.source.destroy() end
			job.source, job.supply, job.received, job.report_need = nil, 0, 0, 0
			if completed then job.progress = 1 end
			unit.archive_epoch = (unit.archive_epoch or 0) + 1
			log("Memory unit "..unit.entity.unit_number..": retrying archive buffer reopen: "..reason)
		end
		job.reopen.at = game.tick + retry_delay
		return false
	end
	if completed then
		if job.operation == "pack" then
			local a, now = unit.archive, game.ticks_played
			-- Old in-flight jobs have neither a cold party nor a merged reference.
			unit.archive = {count=unit.count + (a and a.count or 0), item=unit.item, quality=unit.quality,
				created=a and a.created or now, appended=a and now or nil, reference=job.merged_reference or job.reference}
			unit.count = 0
		else
			unit.count = unit.count + unit.archive.count
			unit.archive = nil
		end
	end
	local c = unit.archive_auto
	if c then
		local hold = not completed and "cancelled" or job.operation == "unpack" and not job.rearm_auto and "unpacked"
		c.held, c.retry = c.enabled and c.threshold and hold or nil, nil
	end
	stop_work(unit)
	if not unit.archive then
		unit.entity.minable_flag = guard.minable
		unit.archive_guard = nil
	end
	unit.power_stacks = nil
	unit.archive_epoch = (unit.archive_epoch or 0) + 1
	telemetry.rebase(unit)
	M.refresh(unit)
	return true
end

function M.start(unit, operation)
	local available, reason, amount, physical = M.available(unit, operation)
	if not available then return nil, reason end
	local job = job_cost(unit, operation, amount)
	local entity, number = unit.entity, unit.entity.unit_number
	job.operation, job.index, job.paid = operation, 0, 0
	job.seed = ((number % 8191) * 17 + game.tick % 8191) % 8191
	job.cycle = max(2, min(long_cycle, 2 * floor(job.ticks / 24)))
	job.progress, job.supply = 0, 0
	job.need = M.work_energy(job, 0)
	if not set_source(unit, job, job.need) then return nil, "no-source" end
	job.buffer = close_buffer(unit, physical)
	if not job.buffer then
		job.source.destroy()
		return nil, "isolation"
	end
	unit.archive_guard = unit.archive_guard or {minable=job.buffer.minable}
	entity.minable_flag = false
	unit.archive_job = job
	unit.power_stacks = nil
	unit.archive_epoch = (unit.archive_epoch or 0) + 1
	telemetry.rebase(unit)
	shared.clear_warning(unit)
	storage.pds_archive_jobs = storage.pds_archive_jobs or {}
	local was_empty = not next(storage.pds_archive_jobs)
	storage.pds_archive_jobs[number] = true
	if was_empty then M.sync() end
	M.refresh(unit)
	return true
end

-- A real stock observation can rearm without power or after a manual transfer.
-- Drawing a window and the frozen stock of an in-progress job are not observations.
function M.observe_auto(unit, total)
	local c = unit.archive_auto
	if c and (c.held or c.retry) and c.enabled and c.threshold and not unit.archive_job and total < c.threshold then
		c.held, c.retry = nil, nil
	end
end

-- Called only by the normal unit visit after the ordinary power check.
function M.try_auto(unit, total, physical)
	local c = unit.archive_auto
	if not (c and c.enabled and c.threshold) or unit.archive_job then return false end
	if total < c.threshold then M.observe_auto(unit, total); return false end
	if c.held or (c.retry and game.tick < c.retry.at) or not M.auto_unlocked(unit.entity.force) then return false end
	-- The exchange already counted the matching native stock. It may rule
	-- out an impossible pack, never authorise one: start still checks live slots.
	if physical and physical > shared.item_room(unit) then c.retry = nil; return false end
	local ok, why = M.start(unit,"pack")
	if why == "isolation" or why == "no-source" then
		-- A failed start is not a request to wait for a new stock cycle.
		-- Bound native attempts and leave ordinary storage running meanwhile.
		c.retry = {reason=why, at=game.tick + retry_delay}
	else c.retry = nil end
	return ok
end

-- The status describes the same gates, without starting work or clearing pauses.
function M.auto_status(unit, sample)
	local c, job = unit.archive_auto, unit.archive_job
	if job then
		if job.reopen then return "auto-busy" end
		if job.operation == "unpack" and not job.rearm_auto and unit.count + unit.archive.count >= c.threshold then
			return "auto-unpack-hold", "auto-unpack-tip"
		end
		return "auto-busy"
	end
	if c.held then
		local key = c.held == "cancelled" and "auto-cancelled" or c.held == "unpacked" and "auto-unpacked" or "auto-held"
		return key, "auto-hold-tip" -- old boolean holds keep their unknown cause
	end
	if sample.total < c.threshold then return "auto-below" end
	local ok, why = M.available(unit,"pack",sample)
	if not ok then return why end
	if not shared.has_charge(sample.energy, unit.power or sample.buffer) then return "auto-power" end
	if c.retry then
		return c.retry.reason == "no-source" and "auto-retry-source" or "auto-retry-isolation", "auto-retry-tip"
	end
	return "auto-ready"
end

function M.cancel(unit)
	if unit.archive_job and unit.archive_job.reopen then return false end
	local ok = finish(unit, false)
	if ok and not next(storage.pds_archive_jobs) then M.sync() end
	return ok
end

-- Configuration removal of a stored prototype follows the ordinary lost-item
-- path. Reopen the chest before the caller rebuilds the lock and reports loss.
function M.discard_removed(unit)
	if unit.archive_job then
		restore_buffer(unit, unit.archive_job.buffer)
		stop_work(unit)
	end
	if unit.archive_guard then unit.entity.minable_flag = unit.archive_guard.minable end
	unit.archive, unit.archive_guard = nil, nil
end

function M.forget(number, unit)
	local job = unit.archive_job
	if job and job.source and job.source.valid then job.source.destroy() end
	local jobs = storage.pds_archive_jobs
	if jobs and jobs[number] then
		jobs[number] = nil
		if not next(jobs) then M.sync() end
	end
end

function M.clone_buffer(source, clone)
	if not source.archive_guard then return end
	if source.archive_job then restore_buffer(clone, source.archive_job.buffer) end
	clone.entity.minable_flag = source.archive_guard.minable
end

local function pay(unit, job)
	if job.reopen then
		if game.tick >= job.reopen.at then finish(unit, job.reopen.completed) end
		return
	end
	if job.index >= job.ticks then finish(unit, true); return end
	local remaining = job.need - job.paid
	if job.report_need ~= job.need then job.report_need = job.need end
	local payment = set_source(unit, job, remaining) and min(remaining, job.source.energy) or 0
	if payment <= 0 then
		if job.received ~= 0 or job.supply ~= 0 then job.received, job.supply = 0, 0 end
		return
	end
	local source = job.source
	source.energy = 0
	job.received, job.supply = payment, min(1, payment / job.need)
	job.paid = job.paid + payment
	-- Electric energy buffers can round by a few ulps. Authorise at most one
	-- step per real tick, and only after virtually the entire step was paid.
	if payment > 0 and job.need - job.paid <= job.need * 1e-8 then
		job.index = job.index + 1
		if job.index == job.ticks then finish(unit, true); return end
		job.need, job.paid = M.work_energy(job, job.index), 0
	end
	job.progress = (job.index + job.paid / job.need) / job.ticks
	-- Publish the next capacity before the native electrical update; do not
	-- charge the old quota and discard excess on a falling wave.
	local next_cap = job.need - job.paid
	-- set_source just verified or installed 'remaining' on this same source.
	if remaining ~= next_cap then source.electric_buffer_size = next_cap end
end

handler = function()
	local jobs = storage.pds_archive_jobs
	for number in pairs(jobs) do
		local unit = storage.units[number]
		if unit and unit.entity.valid and unit.archive_job then pay(unit, unit.archive_job)
		elseif unit then M.forget(number, unit)
		else jobs[number] = nil end
	end
	if not next(jobs) then M.sync() end
end

return M
