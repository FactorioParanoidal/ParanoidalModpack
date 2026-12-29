-- Legendary ruins: entry point used by control.lua. Returns the event handlers; control.lua owns
-- the registration (one handler per event for the whole mod).
local C = require("legendary.config")
local K = require("legendary.kit")
local S = require("legendary.site")
local R = require("legendary.relics")
local kinds = require("legendary.kinds")
local F = require("legendary.feats")
local G = require("legendary.panel")

-- Late-bound site functions for the kinds (site.lua requires the kinds, so they cannot require it).
K.solve = S.solve
K.ruin = S.ruin
K.watch = S.watch
K.feat = F.feat
K.fact = F.site

local M = {}

M.kinds = kinds
M.panel = G
M.anchor_command = R.anchor_command
M.relic_report = require("legendary.relic-log").report
M.activate_relic = R.activate
M.on_damaged = require("legendary.relic-combat").damaged

function M.on_init()
  S.state().local_relics = true
  S.setup_force()
end

function M.on_configuration_changed()
  local L = S.state()
  C.reset_cache()
  S.setup_force()
  -- Never accept a stale item preview after a prototype change. An already
  -- accepted cargo manifest or a player's completed run is not rerolled.
  for _, site in pairs(L.sites) do
    if site.failed_build then site.failed_build, site.unavailable = nil, nil end
  end
  if L.menus then
    for id in pairs(L.menus) do G.changed({ player_index = id }) end
  end
end

function M.on_tick(event)
  S.on_tick(event)
  R.on_tick(event.tick)
  G.update(event.tick)
end

function M.on_chunk_generated(event, deleted_before) S.on_chunk_generated(event, deleted_before) end

function M.on_built(event)
  local entity = event.entity
  if not (entity and entity.valid) then return end
  local reward = R.reward_name(entity.name)
  if not reward then
    S.on_built(event)
    return
  end
  local reg = R.claim_build(entity)
  if not reg then return end
  if reward == "pd-relic-knuckle" then
    local api = remote.interfaces.HeroTurretRedux
    if api and api.replacement_source and remote.call("HeroTurretRedux", "replacement_source", entity.unit_number) then
      return -- the previous body was already admitted; promotion is not another build
    end
  end
  if not S.on_built(event) then return end
  R.on_built(entity, reg)
  R.count_built(entity)
end

-- A script clone is a new body, not another player construction. Register
-- its effects without counting a second build or announcing a telescope.
function M.on_cloned(event)
  local entity = event.destination
  if not (entity and entity.valid and R.SCRIPTED[entity.name]) then return end
  local reg = R.claim_build(entity)
  if reg and S.on_built({ entity = entity }) then R.on_built(entity, reg, true, event.source) end
end

function M.on_built_tile(event) S.on_built_tile(event) end

function M.on_mined_tile(event) S.on_mined_tile(event) end

function M.on_mined(event) S.on_mined(event) end

function M.on_marked_for_deconstruction(event) S.on_marked_for_deconstruction(event) end

function M.on_object_destroyed(event)
  R.on_object_destroyed(event)
  S.on_object_destroyed(event)
end

function M.on_player_changed_position(event)
  local L = storage.legend
  if not L or not (next(L.index) or (L.relics and next(L.relics))) then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  S.on_player_changed_position(event, player)
  if player.valid then R.on_player_changed_position(player) end
end

function M.on_pre_player_died(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  local L = storage.legend
  local home, _, inside = S.context(player)
  if home and inside then
    L.last_hall = L.last_hall or {}
    L.last_hall[player.index] = home.id
  end
  R.on_pre_player_died(player)
end

function M.on_player_respawned(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  R.on_player_respawned(player)
  local L = storage.legend
  local id = L and L.last_hall and L.last_hall[player.index]
  if not id then return end
  L.last_hall[player.index] = nil
  local home = L.sites[id]
  local surface = home and home.state ~= "lost" and K.surface(home)
  if surface then
    local gps = string.format("[gps=%d,%d,%s]", math.floor(home.x), math.floor(home.y), surface.name)
    player.print({ "pd-anchor.return", S.caption(home), gps })
  end
end

function M.on_chunk_deleted(event) S.on_chunk_deleted(event) end

function M.on_entity_died(event) R.on_died(event.entity) end

---The /legendary-spawn command was used by this player.
function M.spawned_by_command(player) F.player(player, "summoned") end

---Custom event with the facts of the legendary ruins (legendary/feats.lua).
M.feats_event = F.event

function M.on_surface_removed(surface_index) S.on_surface_removed(surface_index) end

function M.on_force_created() if storage.legend then S.setup_force() end end

function M.on_forces_merged(event)
  R.on_forces_merged(event)
  S.merge_discovery(event.source_index, event.destination)
end

function M.on_setting_changed(name)
  if name == "pd-legendary-ferocity" then S.setup_force() end
end

---Is the position inside a legendary site that must not be touched (RSO mines, etc.)?
function M.reserved(surface_index, position, margin)
  local site = S.site_at(surface_index, position, margin or 0)
  return site ~= nil and site.state ~= "lost"
end

-- Statistics for /ruins: found legendary types of a force and the total.
function M.found(found_force, eligible) return S.found_count(found_force, eligible) end
M.collection = S.collection

M.site = S
M.config = C
M.relic_names = R.names

---Names of all relic entity prototypes (event filters).
function M.relic_prototypes()
  local out = {}
  for name in pairs(prototypes.entity) do
    if R.reward_name(name) then out[#out + 1] = name end
  end
  table.sort(out)
  return out
end

return M
