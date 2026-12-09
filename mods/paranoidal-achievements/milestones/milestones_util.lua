local flib_table = require("__flib__.table")
local schema = require("milestones.schema")
local identity = require("milestones.identity")
local COMPLETIONS_PER_PASS = 256

-- Each production graph bracket, from highest to lowest
-- Used in find_precision_bracket()
local FLOW_PRECISION_BRACKETS = {
    defines.flow_precision_index.one_thousand_hours,
    defines.flow_precision_index.two_hundred_fifty_hours,
    defines.flow_precision_index.fifty_hours,
    defines.flow_precision_index.ten_hours,
    defines.flow_precision_index.one_hour,
    defines.flow_precision_index.ten_minutes,
    defines.flow_precision_index.one_minute,
    defines.flow_precision_index.five_seconds
}

-- The length of each precision bracket, in ticks
local FLOW_PRECISION_BRACKETS_LENGTHS = {
    [defines.flow_precision_index.one_thousand_hours] =      1000*60*60*60,
    [defines.flow_precision_index.two_hundred_fifty_hours] = 250*60*60*60,
    [defines.flow_precision_index.fifty_hours] =             50*60*60*60,
    [defines.flow_precision_index.ten_hours] =               10*60*60*60,
    [defines.flow_precision_index.one_hour] =                1*60*60*60,
    [defines.flow_precision_index.ten_minutes] =             10*60*60,
    [defines.flow_precision_index.one_minute] =              1*60*60,
    [defines.flow_precision_index.five_seconds] =            5*60,
}

QUALITY_NAMES_SET = {}
local visible_quality_count = 0
for quality_name, quality_prototype in pairs(prototypes.quality) do
    QUALITY_NAMES_SET[quality_name] = true
    if not quality_prototype.hidden then
        visible_quality_count = visible_quality_count + 1
    end
end

-- Paranoidal: with a single visible quality ("normal"; the hidden "quality-unknown" never appears in
-- statistics) a plain name lookup is exact and cheaper than reading the whole counts dictionary.
local MULTIPLE_QUALITIES = visible_quality_count > 1

-- Paranoidal: where the per-cycle totals of non-quality milestones are collected.
-- Key = statistics table + direction. Iterated in a fixed order for determinism.
local STAT_KEY_BY_TYPE = {
    item = "item_in",
    item_consumption = "item_out",
    fluid = "fluid_in",
    fluid_consumption = "fluid_out",
    kill = "kill_in",
}
local STAT_KEYS = {"item_in", "item_out", "fluid_in", "fluid_out", "kill_in"}
local STATS_FIELD_BY_KEY = {
    item_in = "item_stats",
    item_out = "item_stats",
    fluid_in = "fluid_stats",
    fluid_out = "fluid_stats",
    kill_in = "kill_stats",
}
local OUTPUT_KEYS = {item_out = true, fluid_out = true}
-- Fluids have no quality: a few direct lookups are cheaper than the fluid dictionary.
local DICTIONARY_KEYS = {
    item_in = MULTIPLE_QUALITIES,
    item_out = MULTIPLE_QUALITIES,
    fluid_in = false,
    fluid_out = false,
    kill_in = MULTIPLE_QUALITIES,
}

local function completion_key(milestone)
    return string.format("%s\0%s\0%s\0%.17g", milestone.type, milestone.name,
        milestone.quality or "", milestone.quantity)
end

-- sort_index identifies the originating configured row, also for its generated thresholds.
-- An open editor retains that row index until its settings revision changes. Imports and preset
-- replacements have no row handles: consume equal goals in definition order, same group first.
local function old_chains(own, rows, origins)
    local chains = {}
    for _, list in ipairs({own.complete_milestones, own.incomplete_milestones}) do
        for _, record in ipairs(list) do
            local index = record.sort_index
            local chain = chains[index] or {by_quantity={}, records={}}
            chains[index] = chain
            if (record.sequence or 0) == 0 then chain.root = record end
            chain.records[#chain.records+1] = record
            chain.by_quantity[record.quantity] = record
        end
    end
    local matches, used = {}, {}
    if origins then
        for i, index in pairs(origins) do
            local chain = chains[index]
            if chain and chain.root and not used[chain] and completion_key(chain.root) == completion_key(rows[i]) then
                used[chain], matches[i] = true, chain
            end
        end
        return matches
    end
    local order = {}
    for index, chain in pairs(chains) do if chain.root then order[#order+1] = index end end
    table.sort(order)
    for pass = 1, 2 do
        local buckets = {}
        local function key(row, group)
            return completion_key(row) .. (pass == 1 and ("\0" .. group) or "")
        end
        for _, index in ipairs(order) do
            local chain = chains[index]
            if not used[chain] then
                local signature = key(chain.root, chain.root.group or "Other")
                local bucket = buckets[signature] or {first=1}
                buckets[signature] = bucket
                bucket[#bucket+1] = chain
            end
        end
        local group = "Other"
        for i, row in ipairs(rows) do
            if row.type == "group" then group = row.name
            elseif row.type ~= "alias" and not matches[i] then
                local bucket = buckets[key(row, group)]
                local chain = bucket and bucket[bucket.first]
                if chain then
                    used[chain], matches[i] = true, chain
                    bucket.first = bucket.first + 1
                end
            end
        end
    end
    return matches
end

function merge_new_milestones(force_name, rows, origins)
    local own = storage.forces[force_name]
    identity.ensure(own)
    local matches = old_chains(own, rows, origins)
    local complete, incomplete, groups = {}, {}, {}
    local group = "Other"
    local function add(record, old)
        if old then
            record.id, record.completion_tick, record.lower_bound_tick = old.id, old.completion_tick, old.lower_bound_tick
        end
        local list = record.completion_tick ~= nil and complete or incomplete
        list[#list+1] = record
        groups[group][#groups[group]+1] = record
    end
    for i, row in ipairs(rows) do
        if row.type == "group" then group = row.name
        elseif row.type ~= "alias" then
            groups[group] = groups[group] or {}
            local root = flib_table.deep_copy(row)
            root.sort_index, root.sequence, root.group = i, 0, group
            local chain, seen = matches[i], {}
            local record = root
            while record do
                local old = chain and chain.by_quantity[record.quantity]
                add(record, old)
                seen[record.quantity] = true
                if record.completion_tick ~= nil and record.next then
                    record = create_next_milestone(force_name, record)
                else
                    record = nil
                end
            end
            -- Resetting an earlier goal does not erase later, already witnessed thresholds.
            if chain and chain.root.next == root.next then
                for _, old in ipairs(chain.records) do
                    if not seen[old.quantity] then
                        local copy = flib_table.deep_copy(root)
                        copy.quantity, copy.sequence, copy.hidden = old.quantity, old.sequence, nil
                        add(copy, old)
                        seen[old.quantity] = true
                    end
                end
            end
        end
    end
    own.complete_milestones, own.incomplete_milestones, own.milestones_by_group = complete, incomplete, groups
    own.list_revision = (own.list_revision or 0) + 1
    identity.ensure(own)
    reset_milestones_tracker()
end

function initialize_alias_table()
    -- First make a dict of milestone names to attach a type to aliases later
    local milestone_type_by_name = {}
    for _, loaded_milestone in pairs(storage.loaded_milestones) do
        if loaded_milestone.type ~= "group" and loaded_milestone.type ~= "alias" then
            milestone_type_by_name[loaded_milestone.name] = loaded_milestone.type
        end
    end
    storage.production_aliases = {}
    for _, loaded_milestone in pairs(storage.loaded_milestones) do
        if loaded_milestone.type == "alias" and (
            prototypes.item[loaded_milestone.name] ~= nil or
            prototypes.fluid[loaded_milestone.name] ~= nil or
            prototypes.entity[loaded_milestone.name] ~= nil
        ) then
            local alias_type = milestone_type_by_name[loaded_milestone.equals]
            if alias_type and alias_type ~= "technology" then
                local alias_milestone = {type=alias_type, name=loaded_milestone.name, quantity=loaded_milestone.quantity, quality=loaded_milestone.quality}
                -- Paranoidal: upstream had `{} or existing`, which kept only the last alias of each milestone.
                if is_valid_milestone(alias_milestone) then
                    storage.production_aliases[loaded_milestone.equals] = storage.production_aliases[loaded_milestone.equals] or {}
                    table.insert(storage.production_aliases[loaded_milestone.equals], alias_milestone)
                end
            end
        end
    end
end

function mark_milestone_reached(force_name, storage_force, milestone, tick, milestone_index, lower_bound_tick)
    if milestone.next then
        local successor = create_next_milestone(force_name, milestone, true)
        if successor then
            table.insert(storage_force.incomplete_milestones, successor)
            table.insert(storage_force.milestones_by_group[successor.group], successor)
        end
    end
    milestone.completion_tick = tick
    if lower_bound_tick then milestone.lower_bound_tick = lower_bound_tick end
    table.insert(storage_force.complete_milestones, milestone)
    table.remove(storage_force.incomplete_milestones, milestone_index)
    sort_milestones(storage_force.milestones_by_group[milestone.group])
end

function mark_milestone_unreached(storage_force, milestone, milestone_index)
    milestone.completion_tick = nil
    milestone.lower_bound_tick = nil
    table.insert(storage_force.incomplete_milestones, milestone)
    table.remove(storage_force.complete_milestones, milestone_index)
    sort_milestones(storage_force.milestones_by_group[milestone.group])
    reset_milestones_tracker()
end

function parse_next_formula(next_formula)
    return schema.parse_next(next_formula)
end

function create_next_milestone(force_name, milestone, only_missing)
    local quantity = schema.next_quantity(milestone.quantity, milestone.next)
    if not quantity or milestone.type == "technology" and quantity % 1 ~= 0 then
        local force = game.forces[force_name]
        if force then force.print({"", {"milestones.message_invalid_next"}, tostring(milestone.next)}) end
        return nil
    end
    if only_missing then
        local own = storage.forces[force_name]
        for _, list in ipairs({own.complete_milestones, own.incomplete_milestones}) do
            for _, existing in ipairs(list) do
                if existing.type == milestone.type and existing.name == milestone.name
                    and existing.quality == milestone.quality and existing.quantity == quantity then return nil end
            end
        end
    end
    local new_milestone = flib_table.deep_copy(milestone)
    new_milestone.quantity = quantity
    new_milestone.lower_bound_tick = nil
    new_milestone.completion_tick = nil
    new_milestone.sequence = (milestone.sequence or 0) + 1
    new_milestone.hidden = nil
    new_milestone.id = nil
    identity.assign(storage.forces[force_name], new_milestone)
    return new_milestone
end

function floor_to_nearest_minute(tick)
    return (tick - (tick % (60*60)))
end

function ceil_to_nearest_minute(tick)
    local modulo = tick % (60*60)
    if modulo == 0 then return tick end
    return tick - modulo + 60*60
end

local function is_consumption_type(milestone_type)
    if milestone_type == "item_consumption" or milestone_type == "fluid_consumption" then
        return true
    else
        return false
    end
end

local function get_category_type(milestone)
    if is_consumption_type(milestone.type) then
        return "output"
    else
        return "input"
    end
end

-- These sum_* methods need to be performant, so we sacrifice DRY a bit to avoid checking the same conditions many times

-- item_id could be a String or a ItemIDAndQualityIDPair
local function sum_counts(flow_statistics_table, item_id, flow_stats_method_name)
    local total_count = 0
    for _, flow_statistics in pairs(flow_statistics_table) do
        if flow_statistics.valid then
            total_count = total_count + flow_statistics[flow_stats_method_name](item_id)
        end
    end
    return total_count
end

local function sum_counts_merged_qualities(flow_statistics_table, item_name, flow_stats_method_name)
    local total_count = 0
    for _, flow_statistics in pairs(flow_statistics_table) do
        if flow_statistics.valid then
            for quality_name, _  in pairs(QUALITY_NAMES_SET) do
                total_count = total_count + flow_statistics[flow_stats_method_name]({name=item_name, quality=quality_name})
            end
        end
    end
    return total_count
end

local function get_stats_method_name(milestone)
    return is_consumption_type(milestone.type) and "get_output_count" or "get_input_count"
end

-- Sums get_input/output_count for an array of LuaFlowStatistics, merging qualities if needed.
-- Paranoidal: the periodic tracker uses per-cycle totals instead; this direct path remains for
-- milestones with an explicit quality and for callers without totals.
local function get_total_count(flow_statistics_table, milestone)
    local flow_stats_method_name = get_stats_method_name(milestone)
    if milestone.type == "item" or milestone.type == "item_consumption" or milestone.type == "kill" then -- These are the Item or Kill LuaFlowStatistics, they always take a quality.
        if milestone.quality then -- Specific quality
            return sum_counts(flow_statistics_table, {name=milestone.name, quality=milestone.quality}, flow_stats_method_name)
        elseif not MULTIPLE_QUALITIES then -- Only "normal" can appear in the statistics
            return sum_counts(flow_statistics_table, milestone.name, flow_stats_method_name)
        else
            return sum_counts_merged_qualities(flow_statistics_table, milestone.name, flow_stats_method_name)
        end
    else -- Fluid LuaFlowStatistics, no qualities here.
        return sum_counts(flow_statistics_table, milestone.name, flow_stats_method_name)
    end
end

local function get_flow_statistics_table(milestone, storage_force)
    if milestone.type == "item" or milestone.type == "item_consumption" then
        return storage_force.item_stats
    elseif milestone.type == "fluid" or milestone.type == "fluid_consumption" then
        return storage_force.fluid_stats
    elseif milestone.type == "kill" then
        return storage_force.kill_stats
    end
    error("Недопустимый тип этапа: " .. milestone.type)
end

-- Paranoidal: the (LuaFlowStatistics, id) pairs with a non-zero total for this milestone, and that total.
-- Item and kill statistics are split by quality. Skipping qualities that were never produced keeps the
-- backfill sample loops (up to 300 samples) from multiplying by every quality prototype.
-- Kills are now also searched per quality (upstream searched kill samples for "normal" only).
local function get_flow_sources(flow_statistics_table, milestone)
    local method_name = get_stats_method_name(milestone)
    local per_quality = milestone.type == "item" or milestone.type == "item_consumption" or milestone.type == "kill"
    local sources = {}
    local total_count = 0
    local function add_source(flow_statistics, id)
        local count = flow_statistics[method_name](id)
        if count > 0 then
            sources[#sources + 1] = {flow_statistics, id}
            total_count = total_count + count
        end
    end
    for _, flow_statistics in pairs(flow_statistics_table) do
        if flow_statistics.valid then
            if not per_quality then
                add_source(flow_statistics, milestone.name)
            elseif milestone.quality then
                add_source(flow_statistics, {name=milestone.name, quality=milestone.quality})
            elseif not MULTIPLE_QUALITIES then
                add_source(flow_statistics, milestone.name)
            else
                for quality_name, _ in pairs(QUALITY_NAMES_SET) do
                    add_source(flow_statistics, quality_name == "normal" and milestone.name or {name=milestone.name, quality=quality_name})
                end
            end
        end
    end
    return sources, total_count
end

local function sum_flow_counts(sources, category_type, precision_index, sample_index)
    local total_count = 0
    for _, source in pairs(sources) do
        total_count = total_count + source[1].get_flow_count({
            name=source[2],
            category=category_type,
            precision_index=precision_index,
            sample_index=sample_index,
            count=true,
        }) * (source[3] or 1)
    end
    return total_count
end

-- Returns the bracket to search and, when it was already read, its count (reused by the sample search).
local function find_precision_bracket(milestone, sources, total_count)
    local category_type = get_category_type(milestone)
    local previous_bracket = "ALL"
    local previous_count = nil
    for _, bracket in pairs(FLOW_PRECISION_BRACKETS) do

        -- The first bracket that does NOT match the total count indicates the upper bound first production time.
        -- e.g: if total_count = 4, and 4 were created in the last 1000 hours, 4 were created in the last 250 hours, and 2 were created in the last 50 hours,
        -- then the first creation was between 50 and 250 hours ago, and we should search the 250 hours precision bracket.

        local bracket_count = nil
        if FLOW_PRECISION_BRACKETS_LENGTHS[bracket] <= game.tick then -- Skip bracket if the game is not long enough
            bracket_count = sum_flow_counts(sources, category_type, bracket, nil)
            if bracket_count <= total_count - milestone.quantity then
                return previous_bracket, previous_count
            end
        end
        previous_bracket = bracket
        previous_count = bracket_count
    end
    -- If we haven't found any count drop after going through all brackets
    -- then the item was produced during most recent bracket, which is within the last 5 seconds (improbable but could happen).
    return previous_bracket, previous_count
end

local function find_sample_in_precision_bracket(milestone, bracket, sources, total_count, bracket_count)
    local category_type = get_category_type(milestone)
    bracket_count = bracket_count or sum_flow_counts(sources, category_type, bracket, nil)
    local count_before_bracket = total_count - bracket_count
    local count_this_bracket = 0
    for i = 300,1,-1 do -- Start from oldest
        local sample_count = sum_flow_counts(sources, category_type, bracket, i)
        count_this_bracket = count_this_bracket + sample_count
        if count_this_bracket + count_before_bracket >= milestone.quantity then
            return i
        end
    end
    -- We should almost never reach this point because we already determined this is the bracket where the milestone was reached.
    -- It can happen when a mod creates items on tick 0 (i.e. before the game starts).
    log("Couldn't find sample! milestone: " ..serpent.line(milestone).. ", bracket: " ..bracket..
    ", count_before_bracket: " ..count_before_bracket.. ", count_this_bracket: " ..count_this_bracket)
    return 0
end

local function get_tick_bounds_from_sample(bracket, sample_index)
    local sample_precision_in_ticks = FLOW_PRECISION_BRACKETS_LENGTHS[bracket] / 300
    local upper_bound_ticks_ago = sample_precision_in_ticks * sample_index
    local lower_bound_ticks_ago = sample_precision_in_ticks * (sample_index - 1)
    return upper_bound_ticks_ago, lower_bound_ticks_ago
end

-- Converts from "X ticks ago" to "X ticks since start of the game"
local function get_realtime_tick_bounds(lower_bound_ticks_ago, upper_bound_ticks_ago, bracket)
    local lower_bound_ticks, upper_bound_ticks = game.tick - lower_bound_ticks_ago, game.tick - upper_bound_ticks_ago
    log("lower_bound_ticks: " ..lower_bound_ticks.. " - upper_bound_ticks: " ..upper_bound_ticks)

    -- Samples are bound to absolute game time. e.g. sample #3 for defines.flow_precision_index.one_minute corresponds to ticks 25 to 36.
    -- Floor to the real bounds of the sample.
    if bracket ~= "ALL" then
        local sample_precision_in_ticks = FLOW_PRECISION_BRACKETS_LENGTHS[bracket] / 300
        local sample_offset = lower_bound_ticks % sample_precision_in_ticks
        lower_bound_ticks = lower_bound_ticks - sample_offset + 1
        upper_bound_ticks = upper_bound_ticks - sample_offset
        log("sample_offset: " ..sample_offset)
        log("lower_bound_ticks: " ..lower_bound_ticks.. " - upper_bound_ticks: " ..upper_bound_ticks)
    end

    return lower_bound_ticks, upper_bound_ticks
end

local function find_production_tick_bounds(milestone, flow_statistics_table, storage_force)
    local sources, total_count = get_flow_sources(flow_statistics_table, milestone)
    for _, alias in ipairs(storage_force and storage.production_aliases[milestone.name] or {}) do
        local alias_sources, alias_count = get_flow_sources(get_flow_statistics_table(alias, storage_force), alias)
        for _, source in ipairs(alias_sources) do
            source[3] = alias.quantity
            sources[#sources + 1] = source
        end
        total_count = total_count + alias_count * alias.quantity
    end
    local precision_bracket, bracket_count = find_precision_bracket(milestone, sources, total_count)
    log("bracket to search: " ..precision_bracket)

    local lower_bound_ticks_ago, upper_bound_ticks_ago
    if precision_bracket == "ALL" then
        -- Completion time is over 1000 hours ago, there are no samples to go through
        -- All we know is it's between tick 0 and 1000 hours ago
        lower_bound_ticks_ago, upper_bound_ticks_ago = game.tick, FLOW_PRECISION_BRACKETS_LENGTHS[defines.flow_precision_index.one_thousand_hours]
    else
        local sample_index = find_sample_in_precision_bracket(milestone, precision_bracket, sources, total_count, bracket_count)
        if sample_index == 0 then
            return game.tick, game.tick -- Created this exact tick, usually on tick 0 before the start of the game
        end
        lower_bound_ticks_ago, upper_bound_ticks_ago = get_tick_bounds_from_sample(precision_bracket, sample_index)
    end

    local lower_bound_real_time, upper_bound_real_time = get_realtime_tick_bounds(lower_bound_ticks_ago, upper_bound_ticks_ago, precision_bracket)
    return math.max(0, lower_bound_real_time), math.min(game.tick, upper_bound_real_time)
end

function find_completion_tick_bounds(milestone, item_stats, fluid_stats, kill_stats, storage_force)
    if milestone.type == "technology" then
        return 0, game.tick -- No way to know past research time
    elseif milestone.type == "item" or milestone.type == "item_consumption" then
        return find_production_tick_bounds(milestone, item_stats, storage_force)
    elseif milestone.type == "fluid" or milestone.type == "fluid_consumption" then
        return find_production_tick_bounds(milestone, fluid_stats, storage_force)
    elseif milestone.type == "kill" then
        return find_production_tick_bounds(milestone, kill_stats, storage_force)
    end
end

function sort_milestones(milestones)
    table.sort(milestones, function(a,b)
        if a.completion_tick and not b.completion_tick then return true end -- a comes first
        if not a.completion_tick and b.completion_tick then return false end -- b comes first
        if a.completion_tick == b.completion_tick then
            if a.sort_index ~= b.sort_index then return a.sort_index < b.sort_index end
            if (a.sequence or 0) ~= (b.sequence or 0) then return (a.sequence or 0) < (b.sequence or 0) end
            return (a.id or 0) < (b.id or 0)
        end
        return a.completion_tick < b.completion_tick
    end)
end

function filter_hidden_milestones(milestones, show_incomplete)
    local visible_milestones = {}
    for _, milestone in pairs(milestones) do
        if milestone.completion_tick ~= nil or (show_incomplete and not milestone.hidden) then
            table.insert(visible_milestones, milestone)
        end
    end
    return visible_milestones
end

-- Paranoidal: per-cycle totals for milestones without a quality condition.
-- needed[key][name] = true for every incomplete non-technology milestone and its aliases.
-- Returns nil when no flow statistics have to be read for this force.
function collect_needed_names(storage_force)
    local needed = nil
    local function add(milestone_type, name)
        local key = STAT_KEY_BY_TYPE[milestone_type]
        if not key then return end
        needed = needed or {}
        local names = needed[key]
        if not names then
            names = {}
            needed[key] = names
        end
        names[name] = true
    end
    local aliases_by_name = storage.production_aliases or {}
    for _, milestone in pairs(storage_force.incomplete_milestones) do
        if milestone.type ~= "technology" then
            if milestone.quality == nil then
                add(milestone.type, milestone.name)
            end
            local aliases = aliases_by_name[milestone.name]
            if aliases then
                for _, alias in pairs(aliases) do
                    if alias.quality == nil then
                        add(alias.type, alias.name)
                    end
                end
            end
        end
    end
    return needed
end

-- One unit of tracker work: one LuaFlowStatistics (one surface) for one key of one force.
function add_flow_statistics_tasks(tasks, force_name, storage_force, needed)
    for _, key in ipairs(STAT_KEYS) do
        if needed[key] then
            for _, flow_statistics in pairs(storage_force[STATS_FIELD_BY_KEY[key]]) do
                tasks[#tasks + 1] = {force_name = force_name, key = key, flow_statistics = flow_statistics}
            end
        end
    end
end

-- Adds the counts of `names` from one LuaFlowStatistics into `sums`.
-- input_counts/output_counts already merge all qualities of a name (checked in Factorio 2.0.77),
-- so with many qualities one dictionary read replaces names x qualities API calls.
function accumulate_flow_totals(sums, flow_statistics, key, names)
    if not flow_statistics.valid then return end
    local is_output = OUTPUT_KEYS[key]
    if DICTIONARY_KEYS[key] then
        local counts = is_output and flow_statistics.output_counts or flow_statistics.input_counts
        for name in pairs(names) do
            local count = counts[name]
            if count then
                sums[name] = (sums[name] or 0) + count
            end
        end
    else
        local method_name = is_output and "get_output_count" or "get_input_count"
        for name in pairs(names) do
            sums[name] = (sums[name] or 0) + flow_statistics[method_name](name)
        end
    end
end

-- Synchronous version for one-off operations (backfill, settings changes).
function compute_flow_totals(storage_force)
    local totals = {}
    local needed = collect_needed_names(storage_force)
    if not needed then return totals end
    for _, key in ipairs(STAT_KEYS) do
        local names = needed[key]
        if names then
            local sums = {}
            totals[key] = sums
            for _, flow_statistics in pairs(storage_force[STATS_FIELD_BY_KEY[key]]) do
                accumulate_flow_totals(sums, flow_statistics, key, names)
            end
        end
    end
    return totals
end

local function get_milestone_count(milestone, storage_force, totals)
    if totals and milestone.quality == nil then
        local sums = totals[STAT_KEY_BY_TYPE[milestone.type]]
        return sums and sums[milestone.name] or 0
    end
    return get_total_count(get_flow_statistics_table(milestone, storage_force), milestone)
end

function backfill_completion_times(force)
    log("Backfilling completion times for " .. force.name)
    local backfilled_anything = false
    local technologies = force.technologies
    local storage_force = storage.forces[force.name]
    if not storage_force then return false end
    identity.ensure(storage_force)
    storage_force.backfill_pending = nil
    -- Paranoidal: one dictionary read per statistics object instead of names x qualities x surfaces calls.
    local totals = compute_flow_totals(storage_force)

    local i, completed = 1, 0
    while i <= #storage_force.incomplete_milestones do
        if completed >= COMPLETIONS_PER_PASS then
            storage_force.backfill_pending = true
            break
        end
        local milestone = storage_force.incomplete_milestones[i]
        if is_valid_milestone(milestone) and is_milestone_reached(milestone, storage_force, technologies, totals) then
            local lower_bound, upper_bound = find_completion_tick_bounds(milestone, storage_force.item_stats, storage_force.fluid_stats, storage_force.kill_stats, storage_force)
            log("Tick bounds for " ..milestone.name.. " : " ..lower_bound.. " - " ..upper_bound)
            mark_milestone_reached(force.name, storage_force, milestone, upper_bound, i, lower_bound)
            backfilled_anything = true
            completed = completed + 1
        else
            i = i + 1
        end
    end
    sort_milestones(storage_force.complete_milestones)
    for _group_name, group_milestones in pairs(storage_force.milestones_by_group) do
        sort_milestones(group_milestones)
    end
    return backfilled_anything
end

-- `totals` (optional) comes from the tracker cycle or compute_flow_totals(); without it the
-- statistics are read directly.
function is_production_milestone_reached(milestone, storage_force, totals)
    local milestone_count = get_milestone_count(milestone, storage_force, totals)

    -- Aliases
    local aliases = storage.production_aliases[milestone.name]
    if aliases then
        for _, alias in pairs(aliases) do
            milestone_count = milestone_count + get_milestone_count(alias, storage_force, totals) * alias.quantity
        end
    end

    return milestone_count >= milestone.quantity
end

function is_tech_milestone_reached(milestone, technology)
    if milestone.type == "technology" and technology ~= nil and
       technology.name == milestone.name and
       -- An unresearched repeating technology exposes the next researchable level.
       -- Subtract first so a legacy fractional threshold cannot complete one level early.
       ((technology.researched and technology.level >= milestone.quantity)
        or (technology.level - 1 >= milestone.quantity and technology.level > technology.prototype.level)) then
        return true
    end
    return false
end

function is_milestone_reached(milestone, storage_force, technologies, totals) -- totals is optional
    if milestone.type == "technology" then
        local technology = technologies[milestone.name]
        return is_tech_milestone_reached(milestone, technology)
    else
        return is_production_milestone_reached(milestone, storage_force, totals)
    end
end

function remove_invalid_milestones_all_forces()
    for _force_name, storage_force in pairs(storage.forces) do
        remove_invalid_milestones_for_force(storage_force)
    end
end

function remove_invalid_milestones_for_force(storage_force)
    remove_invalid_milestones(storage_force.complete_milestones)
    remove_invalid_milestones(storage_force.incomplete_milestones)
    for _group_name, milestones_by_group in pairs(storage_force.milestones_by_group) do
        remove_invalid_milestones(milestones_by_group, true)
    end
end

function remove_invalid_milestones(milestones, silent)
    local i = 1
    while i <= #milestones do
        local milestone = milestones[i]
        if is_valid_milestone(milestone) then
            i = i + 1
        else
            table.remove(milestones, i)
            if not silent then
                table.insert(storage.delayed_chat_messages, {"milestones.message_invalid_item", milestone.name})
            end
        end
    end
end

function get_milestone_prototype(milestone)
    if milestone.type == "item" or milestone.type == "item_consumption" then
        return prototypes.item[milestone.name]
    elseif milestone.type == "fluid" or milestone.type == "fluid_consumption" then
        return prototypes.fluid[milestone.name]
    elseif milestone.type == "technology" then
        return prototypes.technology[milestone.name]
    elseif milestone.type == "kill" then
        return prototypes.entity[milestone.name]
    end
end

function remove_invalid_aliases()
    for milestone_name, alias_list in pairs(storage.production_aliases) do
        -- Reverse iterating to delete in-place
        for i=#alias_list,1,-1 do
            if not is_valid_milestone(alias_list[i]) then
                table.remove(alias_list, i)
            end
        end
        if next(alias_list) == nil then
            storage.production_aliases[milestone_name] = nil
        end
    end
end

function is_valid_milestone(milestone)
    if type(milestone) ~= "table" or type(milestone.name) ~= "string"
        or not schema.finite(milestone.quantity) or milestone.quantity <= 0 then return false end
    if milestone.quality and milestone.type ~= "item" and milestone.type ~= "item_consumption"
        and milestone.type ~= "kill" then return false end
    local prototype = get_milestone_prototype(milestone)
    if prototype == nil then
        return false
    end
    if milestone.quality and prototypes.quality[milestone.quality] == nil then
        return false
    end
    return true
end

function sprite_prefix(milestone)
    if milestone.type == "item" or milestone.type == "item_consumption" then
        return "item"
    elseif milestone.type == "fluid" or milestone.type == "fluid_consumption" then
        return "fluid"
    elseif milestone.type == "kill" then
        return "entity"
    elseif milestone.type == "technology" then
        return "technology"
    else
        error("Неизвестный тип этапа: " .. milestone.type)
    end
end
