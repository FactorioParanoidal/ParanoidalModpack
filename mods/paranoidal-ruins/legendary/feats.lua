-- Facts about the legendary ruins for other mods (paranoidal-achievements builds its achievements on
-- them). One custom event, id from remote get_on_legendary_event; raised only when something happens.
-- Data: fact, force_index, player_index (when a player did it), kind (ruin), tier ("trial"/"citadel"),
-- feat (special feat of a ruin), member (relic name), amount (how many), ferocity (map setting).
-- Facts:
--   found, solved (+ tier, ferocity), ruined, feat, summoned (/legendary-spawn), crypt-wrong, rewind,
--   relic-built, relic-died, anchor, bell, themis (+ amount), gate, refused-build, updraft, floor.
-- Sites laid out by /legendary-spawn or the remote interface (site.forced) report nothing but "summoned".
local C = require("legendary.config")
local K = require("legendary.kit")
local victory = require("legendary.victory")

local F = {}

F.event = script.generate_event_name()

local TIER = {}
for _, kind in ipairs(require("legendary.kinds").list) do TIER[kind.name] = kind.tier end

local SANDBOX = "^bpsb%-sb%-"
local function playable(force)
  return force ~= nil and force.valid and force.name ~= "enemy" and force.name ~= "neutral"
    and force.name ~= C.FORCE and force.name ~= C.RUINS_FORCE and not force.name:find(SANDBOX)
end

local function raise(data)
  script.raise_event(F.event, data)
end

---A fact of a player (the player's force is reported too).
function F.player(player, fact, data)
  if not (player and player.valid and playable(player.force)) then return end
  data = data or {}
  data.fact, data.player_index, data.force_index = fact, player.index, player.force.index
  raise(data)
end

---A fact of a force.
function F.force(force, fact, data)
  if not playable(force) then return end
  data = data or {}
  data.fact, data.force_index = fact, force.index
  raise(data)
end

-- A hall victory belongs to all entrants, including teams that already left.
-- Other facts still prefer the actor, then nearby players, then the original crew.
local function site_forces(site, player, fact)
  local out, seen = {}, {}
  -- Changing force in the room is not an entry. Use the same participants
  -- as the manifest; the fallback below also covers a delayed kill or strike.
  local teams = site.parent and site.cargo and site.cargo.teams
  if teams and not next(teams) then teams = nil end
  local function add(force)
    if playable(force) and (not teams or teams[force.index]) and not seen[force.index] then
      seen[force.index] = true
      out[#out + 1] = force
    end
  end
  if site.parent and fact == "solved" then
    for id in pairs(victory.teams(site) or {}) do add(game.forces[id]) end
    return out
  end
  if player and player.valid then
    add(player.force)
    -- An actor who switched to a non-participating force cannot earn a
    -- personal feat for another team just because it happened to be nearby.
    if site.parent and fact == "feat" then return out end
  end
  if #out == 0 then
    for _, p in ipairs(K.players(site, C.AWAKE_MARGIN)) do add(p.player.force) end
  end
  if #out == 0 then
    for force_index in pairs(teams or site.found or {}) do add(game.forces[force_index]) end
  end
  return out
end

local function site_fact(site, fact, player, data)
  if site.forced or site.training or site.replaying then return end
  -- A mid-coda force change must not transfer the operator's action, even
  -- if both forces entered. A merge, unlike a switch, remaps finish_force.
  if site.finish_force and player and player.valid and player.force.index ~= site.finish_force then
    if fact == "feat" then return end
    player = nil
  end
  for _, force in ipairs(site_forces(site, player, fact)) do
    local copy = { kind = site.kind, tier = TIER[site.kind] }
    for k, v in pairs(data or {}) do copy[k] = v end
    if player and player.valid and player.force == force then copy.player_index = player.index end
    F.force(force, fact, copy)
  end
end

---A special feat of a ruin (kinds call it as K.feat).
function F.feat(site, feat, player) site_fact(site, "feat", player, { feat = feat }) end

---A counted event of a ruin (wrong crypt code, time rollback...).
function F.site(site, fact, player) site_fact(site, fact, player, nil) end

function F.found(site, player)
  if site.forced or not (player and player.valid) then return end
  F.player(player, "found", { kind = site.kind, tier = TIER[site.kind] })
end

function F.solved(site, player)
  site_fact(site, "solved", player, { ferocity = C.setting("pd-legendary-ferocity") or "legendary" })
end

function F.ruined(site) site_fact(site, "ruined", nil, nil) end

return F
