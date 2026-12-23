-- Each native statistics dictionary is read once and may take several ticks
-- to consume. A large surface no longer forces eight whole-table loops in one tick.
local C = {}
local getters = {
    'get_item_production_statistics', 'get_fluid_production_statistics',
    'get_entity_build_count_statistics', 'get_kill_count_statistics',
}
local totals = {'items_in', false, 'fluids_in', false, 'built', 'mined', 'killed', 'lost'}

function C.flows(job, force, budget, ammo, packs)
    local si = job.surfaces[job.i]
    if not si then return true end
    if not game.surfaces[si] then job.reset = true; return false end
    local a, ops = job.acc, 0
    local phase = job.flow_phase or 1
    while phase <= #getters * 2 and ops < budget do
        if not job.counts then
            local stats = force[getters[math.ceil(phase / 2)]](si)
            job.counts = phase % 2 == 1 and stats.input_counts or stats.output_counts
            ops = ops + 2
        end
        local target = totals[phase] and a[totals[phase]]
        while ops < budget do
            local name, n = next(job.counts, job.last_name)
            job.last_name = name
            if not name then
                phase = phase + 1
                job.counts = nil
                break
            end
            if target and n > 0 then target[name] = (target[name] or 0) + n end
            if phase == 1 and n > 0 then
                local i = #a.cq_n + 1
                a.cq_s[i], a.cq_n[i], a.cq_c[i] = si, name, n
            elseif phase == 2 then
                a.items_out = a.items_out + n
                if ammo[name] then a.ammo_used = a.ammo_used + n end
                if packs[name] and n > 0 then a.pack_out[#a.pack_out + 1] = {si, name, n} end
            elseif phase == 3 then a.fluids_made = a.fluids_made + n
            elseif phase == 4 then a.fluids_used = a.fluids_used + n end
            ops = ops + 1
        end
    end
    if phase <= #getters * 2 then job.flow_phase = phase; return false end
    job.flow_phase, job.i = nil, job.i + 1
    return job.i > #job.surfaces
end

-- A team can consume a donated or imported science pack that it did not
-- produce. Derive the probe list from *output* counts on that same surface.
function C.consumption(job, force, budget, order)
    local a, ops, last_surface, stats = job.acc, 0
    while ops < budget do
        local entry = a.pack_out[job.i]
        if not entry then a.pack_out = nil; return true end
        local si, name, left = entry[1], entry[2], entry[3]
        if si ~= last_surface then
            if not game.surfaces[si] then job.reset = true; return false end
            stats, last_surface = force.get_item_production_statistics(si), si
            ops = ops + 1
        end
        for i = 0, #order do
            local q = i == 0 and 'normal' or order[i]
            local n = stats.get_output_count{name = name, quality = q}
            ops = ops + 1
            if n > 0 then
                a.rq[#a.rq + 1] = {si, name, q}
                left = left - n
                if left <= 0 then break end
            end
        end
        job.i = job.i + 1
    end
    return false
end

-- Read train and network lists once, but yield between records. Objects can
-- disappear or change owners before their turn. Never count them twice.
function C.logistics(job, force, budget)
    local a, ops = job.acc, 0
    if not a.robots then
        a.robots = {logistic = 0, logistic_free = 0, construction = 0, construction_free = 0, networks = 0}
        job.logistics = force.logistic_networks or {}
    end
    local r = a.robots
    while job.logistics and ops < budget do
        if not job.netlist then
            job.netkey, job.netlist = next(job.logistics, job.netkey)
            if not job.netlist then job.logistics = nil; break end
            job.netpos = 1
        end
        local net = job.netlist[job.netpos]
        if net then
            if net.valid and net.force == force then
                r.networks = r.networks + 1
                r.logistic = r.logistic + net.all_logistic_robots
                r.logistic_free = r.logistic_free + net.available_logistic_robots
                r.construction = r.construction + net.all_construction_robots
                r.construction_free = r.construction_free + net.available_construction_robots
            end
            job.netpos = job.netpos + 1
            ops = ops + 6
        else job.netlist = nil end
    end
    if job.logistics then return false end
    if not a.trains then
        job.trainlist = game.train_manager.get_trains{force = force}
        a.trains = {trains = 0, locomotives = 0, wagons = 0}
    end
    local t = a.trains
    while ops < budget do
        local train = job.trainlist[job.i]
        if not train then
            job.trainlist = nil
            t.stops = #game.train_manager.get_train_stops{force = force}
            return true
        end
        local front = train.valid and train.front_stock
        if front and front.valid and front.force == force then
            local l = train.locomotives
            local n = #l.front_movers + #l.back_movers
            t.trains = t.trains + 1
            t.locomotives = t.locomotives + n
            t.wagons = t.wagons + #train.carriages - n
        end
        ops = ops + 6
        job.i = job.i + 1
    end
    return false
end

return C
