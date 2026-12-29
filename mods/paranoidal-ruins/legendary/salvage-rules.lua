-- Each contract copies its scoring terms as plain data. The tier comes from
-- kinds.lua, never from a second list of trials. No score for a practice run.
-- Primary shelf, related shelf, maximum merit positions, test, threshold.
local R = {
  labyrinth   = { "gear",       "defence",    2, "pacifist" },
  minesweeper = { "defence",    "mining",     3, "clear" },
  pyramid     = { "power",      "science",    3, "aligned", favourite="solar-panel" },
  searchlight = { "science",    "defence",    3, "alarms", 0 },
  dune        = { "mining",     "metal",      2, "quiet", favourite="electric-mining-drill" },
  gates       = { "logistics",  "rail",       2, "returns", 0 },
  crypt       = { "science",    "modules",    2, "errors", 0 },
  mirrors     = { "power",      "automation", 2, "single_turn" },
  frozen      = { "automation", "logistics",  3, "retakes", 0 },
  bazaar      = { "logistics",  "factory",    3, "tribute" },
  forge       = { "metal",      "factory",    2, "misses", 0, favourite="angels-blast-furnace" },

  colosseum   = { "arsenal",    "gear",       5, "waves", {3,5,7,9,10} },
  hive        = { "arsenal",    "chemistry",  3, "brood" },
  director    = { "automation", "factory",    0, favourite="roboport" },
  reactor     = { "power",      "fluid",      4, "reserve", 180, favourite="accumulator" },
  oilfield    = { "fluid",      "chemistry",  0, favourite="pumpjack" },
  quarantine  = { "chemistry",  "science",    3, "clean" },
  hammer      = { "defence",    "arsenal",    0, favourite="gun-turret" },
  mothership  = { "gear",       "automation", 3, "saved" },
  observatory = { "science",    "defence",    4, "telescope", 80, favourite="radar" },
  yggdrasil   = { "green",      "chemistry",  4, "burn", 0 },
  cemetery    = { "mining",     "gear",       3, "intact" },

  orrery      = { "science",    "power",      2, "misses", 0 },
  loom        = { "factory",    "logistics",  2, "moves", 6 },
  fold        = { "logistics",  "automation", 3, "moves", 9 },
  abyss       = { "fluid",      "science",    2, "count", 12 },
  flock       = { "green",      "logistics",  2, "seconds", 300 },
  stormwire   = { "power",      "automation", 3, "swaps", 6 },
  breath      = { "chemistry",  "fluid",      3, "misses", 0 },
  terminus    = { "rail",       "logistics",  4, "misses", 0, favourite="rail" },
  sunwell     = { "power",      "modules",    3, "misses", 2, favourite="solar-panel" },
  titan       = { "defence",    "metal",      4, "seconds", 300 },
}

-- Keep observed conditions distinct from mere completion. Some outcomes must
-- be sampled before the encounter destroys its evidence (e.g. the clutches).
local function achieved(site, test, limit)
  local d = site.data
  if test == "pacifist" then
    local bull = site.ents and site.ents.minotaur
    return bull and bull.valid
  elseif test == "clear" then return d.boom and not next(d.boom)
  elseif test == "quiet" then
    if not d.thumpers then return false end
    for _, t in ipairs(d.thumpers) do if t.used then return false end end
    return true
  elseif test == "single_turn" then return d.turns and d.turns > 0 and not d.repeat_turn
  elseif test == "tribute" then return d.stalls and not d.robbed
  elseif test == "brood" then return d.brood_cut
  elseif test == "clean" then return d.samples == 3 and not d.saturated
  elseif test == "reserve" then return d.deadline and site.clock and d.deadline - site.clock >= limit * 60
  elseif test == "telescope" then
    local scope = site.ents and site.ents.telescope
    return scope and scope.valid and math.ceil(100 * scope.health / scope.max_health) >= limit
  elseif test == "intact" then return d.memorial and d.memorial.count == 4 and d.wrath == 0
  elseif test == "seconds" then return site.clock and site.clock <= limit * 60 end
  return d[test] and d[test] <= limit
end

-- The arena HUD and payment read the same thresholds, including the last wave.
function R.waves(finds, wave)
  local n = 0
  for _, threshold in ipairs(finds.limit) do if wave >= threshold then n = n + 1 end end
  return math.min(n, #finds.bonus)
end

function R.earned(site, finds)
  local test, cap = finds.test, #finds.bonus
  if cap == 0 or not test then return 0 end
  if test == "waves" then return R.waves(finds, site.data.wave or 0) end
  if test == "aligned" or test == "saved" then return math.min(cap, site.data[test] or 0) end
  return achieved(site, test, finds.limit) and cap or 0
end

return R
