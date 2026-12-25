-- Nuclear tests (Paranoidal 9.0.0, variant A): a detonation in a test site counts for its force;
-- a technology with a "scripted" trigger listed in prototypes/nukes/nuclear-tests.lua is researched once
-- all its detonations are counted and its prerequisites are researched (checked again whenever a
-- research finishes). storage.nuclearTests[force index][detonation item name] = count.
local tests = require("__paranoidal-true-nukes__.prototypes.nukes.nuclear-tests")

local function counts(force)
  storage.nuclearTests = storage.nuclearTests or {}
  storage.nuclearTests[force.index] = storage.nuclearTests[force.index] or {}
  return storage.nuclearTests[force.index]
end

local function merge_counts(history, source_index, destination_index)
  local source = history and history[source_index]
  if not source then return end
  local destination = history[destination_index] or {}
  for detonation, n in pairs(source) do
    destination[detonation] = (destination[detonation] or 0) + n
  end
  history[destination_index], history[source_index] = destination, nil
end

local function reevaluate(force)
  local done = counts(force)
  for tech_name, detonations in pairs(tests) do
    if not force.valid then return end -- scripted research raises synchronous events
    local tech = force.technologies[tech_name]
    local trigger = tech and tech.prototype.research_trigger
    if tech and tech.enabled and not tech.researched and trigger and trigger.type == "scripted" then
      local ready = true
      for _, d in pairs(detonations) do
        if (done[d] or 0) < 1 then ready = false break end
      end
      if ready then
        for _, pre in pairs(tech.prerequisites) do
          if not pre.researched then ready = false break end
        end
      end
      if ready then force.script_trigger_research(tech_name) end
    end
  end
end

local function testDetonation(force, detonation_name, lab)
  local done = counts(force)
  done[detonation_name] = (done[detonation_name] or 0) + 1
  -- No isolation shares research, not achievement credit. Record the subset before
  -- firing any research events. Older totals have no location and stay intact.
  if lab then
    storage.nuclearLabTests = storage.nuclearLabTests or {}
    local excluded = storage.nuclearLabTests[force.index] or {}
    storage.nuclearLabTests[force.index] = excluded
    excluded[detonation_name] = (excluded[detonation_name] or 0) + 1
  end
  reevaluate(force)
end

local function count(force_index, detonation_name)
  local f = storage.nuclearTests and storage.nuclearTests[force_index]
  return f and f[detonation_name] or 0
end

local function achievement_count(force_index, detonation_name)
  local excluded = storage.nuclearLabTests and storage.nuclearLabTests[force_index]
  return count(force_index, detonation_name) - (excluded and excluded[detonation_name] or 0)
end

script.on_event(defines.events.on_research_finished, function(event)
  reevaluate(event.research.force)
end)

script.on_event(defines.events.on_forces_merging, function(event)
  local index = event.source.index
  -- Damage ownership is independent of test-site history. Directly fired
  -- charges can have pending work even when their force has no test record.
  local function transfer(record)
    if record and record.force == event.source then record.force = event.destination end
  end
  for _, wave in pairs(storage.blastWaves or {}) do transfer(wave) end
  for _, heat in pairs(storage.thermalBlasts or {}) do transfer(heat) end
  for _, job in pairs(storage.detonationJobs or {}) do transfer(job) end
  for _, job in pairs(storage.chunkJobs or {}) do transfer(job.data) end
  for _, lazy in pairs(storage.optimisedNukes or {}) do transfer(lazy) end
  merge_counts(storage.nuclearTests, index, event.destination.index)
  merge_counts(storage.nuclearLabTests, index, event.destination.index)
end)

script.on_event(defines.events.on_forces_merged, function(event)
  -- The game retains the destination's technology state. Check its prerequisites, not the source's.
  reevaluate(event.destination)
end)

return {testDetonation = testDetonation, reevaluate = reevaluate, count = count, achievement_count = achievement_count}
