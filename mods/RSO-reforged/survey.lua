-- Match the actual noise owner; require a new forecast anchor and nonempty charted field resources.
local book = require("runtime.ledger")
local M = {}
local event = script.generate_event_name()
function M.get_event() return event end
local function chunk_key(x, y) return math.floor(x / 32) .. ":" .. math.floor(y / 32) end
local function force_table(name, surface, force)
  storage[name] = storage[name] or {}
  local all = storage[name];all[surface] = all[surface] or {};all[surface][force] = all[surface][force] or {}
  return all[surface][force]
end
local function index(anchors, key, site, observation)
  site.anchors = site.anchors or {}
  local observation_key = chunk_key(observation.x, observation.y)
  site.anchors[observation_key] = observation
  anchors[observation_key] = anchors[observation_key] or {};anchors[observation_key][key] = true
end
function M.remember(surface, force, site, mark_key, info, origin)
  local i,j
  if site.owner then
    local x,y=site.owner:match("^(-?%d+):(-?%d+)$")
    i,j=tonumber(x),tonumber(y)
  end
  if not (i and j) then -- old cached centres did not include the owner
    local ci, cj = info.prefix .. "ci", info.prefix .. "cj"
    local owner = surface.calculate_tile_properties({ci, cj}, {{site.x, site.y}})
    if not (owner[ci] and owner[cj]) then return end
    i, j = math.floor(owner[ci][1] + 0.5), math.floor(owner[cj][1] + 0.5)
  end
  local key = i .. ":" .. j
  local pending = force_table("survey_pending", surface.index, force)
  local value = pending[key] or {ci = i, cj = j, x = site.x, y = site.y, radius = site.radius,
    resource = site.name, partner = site.partner}
  pending[key] = value
  if value.resource == site.name and value.partner == site.partner and not value.retired_card then
    value.card_id = book.issue(surface.index, force, key, site, origin, "survey")
  end
  index(force_table("survey_anchors", surface.index, force), key, value, {x = site.x, y = site.y, mark_key = mark_key})
  return value.card_id
end
function M.clear(surface)
  book.clear(surface)
  if storage.survey_pending then storage.survey_pending[surface] = nil end
  if storage.survey_anchors then storage.survey_anchors[surface] = nil end
end
function M.forget_forces(retired)
  book.retire(retired)
  for _, name in ipairs({"survey_pending", "survey_anchors"}) do
    local surfaces = storage[name] or {}
    for surface, forces in pairs(surfaces) do
      for index in pairs(forces) do
        if retired(index) then forces[index] = nil end
      end
      if next(forces) == nil then surfaces[surface] = nil end
    end
  end
end
local function owner_key(i, j) return math.floor(i + 0.5) .. ":" .. math.floor(j + 0.5) end

function M.core(info, name)
  if not name then return nil end
  if info.cores then return info.cores[name] end
  local legacy = "infinite-" .. name
  if info.managed[legacy] then return legacy end
end

local function belongs(info, site, name)
  return name == site.resource or name == site.partner or name == M.core(info, site.resource) or name == M.core(info, site.partner)
end

-- Build a temporary index for the administrative command only. Old vein rows have a
-- centre but no resource name: resolve them with the same noise used by query_cells.
function M.command_claims(surface, info, clearing)
  local index = {}
  local function watch(key, claim)
    local list = index[key] or {}; index[key] = list; list[#list + 1] = claim
  end
  local p = info.prefix
  local points, rows = {}, {}
  local function flush()
    if #points > 0 then
      local v = surface.calculate_tile_properties({p .. "ci", p .. "cj", p .. "kind", p .. "multi", p .. "partner"}, points)
      for i, site in ipairs(rows) do
        local resource = site.resource or info.resources[math.floor(v[p .. "kind"][i] + 0.5)]
        local partner = site.partner
        if not site.resource and v[p .. "multi"][i] > 0 then partner = info.resources[math.floor(v[p .. "partner"][i] + 0.5)] end
        if resource then
          watch(owner_key(v[p .. "ci"][i], v[p .. "cj"][i]), {row = site, resource = resource, partner = partner})
        end
      end
      points, rows = {}, {}
    end
  end
  for _, sites in pairs((storage.sites or {})[surface.index] or {}) do
    for _, site in ipairs(sites) do
      if site.kind == "vein" and (clearing or site.cleared) then
        rows[#rows + 1] = site; points[#points + 1] = {site.x, site.y}
        if #rows == 512 then flush() end
      end
    end
  end
  flush()
  if clearing then
    for force, pending in pairs((storage.survey_pending or {})[surface.index] or {}) do
      for key, site in pairs(pending) do
        if site.verified_resource then watch(key, {cached = site, resource = site.verified_resource, force = game.forces[force]}) end
      end
    end
  end
  return next(index) and index
end

-- Positions and receipts belong to the same chunk (centres, not overlapping collision boxes).
function M.command_observations(index, surface, info, chunk, positions, changes)
  if #positions == 0 then return end
  local ci, cj = info.prefix .. "ci", info.prefix .. "cj"
  local owners = surface.calculate_tile_properties({ci, cj}, positions)
  local empty = {}
  for i, change in ipairs(changes) do
    local watches = index[owner_key(owners[ci][i], owners[cj][i])]
    for _, w in ipairs(watches or empty) do
      local name = change.name
      if name == w.resource or (not w.cached and belongs(info, w, name)) then
        if change.removed then w.removed = true
        elseif not w.cached or (w.force and w.force.is_chunk_charted(surface, chunk)) then w.present = true end
      end
    end
  end
end

function M.finish_command(index, clearing)
  for _, watches in pairs(index or {}) do
    for _, w in ipairs(watches) do
      if clearing and w.removed and not w.present then
        if w.cached then w.cached.verified_resource = nil else w.row.cleared = true end
      elseif not clearing and w.present then w.row.cleared = nil end
    end
  end
end

local function finish(pending, anchors, key, site, surface, force)
  if not (site.confirmed_anchor and site.verified_resource) then return end
  pending[key] = nil -- consume all matching forecasts before callbacks
  local marks = storage.forecasts and storage.forecasts[surface]
  for anchor_key, observation in pairs(site.anchors) do
    local group = anchors[anchor_key]
    if group then group[key] = nil;if next(group) == nil then anchors[anchor_key] = nil end end
    local forces = marks and marks[observation.mark_key]
    local label = forces and forces[force]
    if label then
      if label.valid then label.destroy() end
      forces[force] = nil;if next(forces) == nil then marks[observation.mark_key] = nil end
    end
  end
  book.observe(surface, force, site, site.verified_resource, true)
  script.raise_event(event, {force_index = force, surface_index = surface,
    resource = site.verified_resource, field_x = site.confirmed_anchor.x, field_y = site.confirmed_anchor.y})
end
function M.chart(e, surface, info)
  local force, si = e.force.index, e.surface_index
  local by_force = storage.survey_pending and storage.survey_pending[si]
  local pending = by_force and by_force[force]
  if not (info and pending and next(pending)) then return end
  local anchors = force_table("survey_anchors", si, force)
  local function attached()
    return surface.valid and e.force.valid and storage.survey_pending[si]==by_force and by_force[force]==pending
  end
  local current_key = e.position.x .. ":" .. e.position.y
  for key in pairs(anchors[current_key] or {}) do
    local site = pending[key]
    if site then
      if site.verified_resource and (not info.managed[site.verified_resource] or not belongs(info, site, site.verified_resource)) then
        site.verified_resource = nil
      end
      site.confirmed_anchor = site.anchors[current_key]
      if not site.verified_resource then book.observe(si, force, site) end
      finish(pending, anchors, key, site, si, force)
    end
    if not attached() then return end
  end
  if next(pending) == nil then return end
  local positions, resources = {}, {}
  for _, entity in ipairs(surface.find_entities_filtered{area = e.area, type = "resource"}) do
    local p = entity.position
    if entity.amount > 0 and p.x >= e.area.left_top.x and p.x < e.area.right_bottom.x
      and p.y >= e.area.left_top.y and p.y < e.area.right_bottom.y then
      resources[#resources + 1] = entity;positions[#positions + 1] = p
    end
  end
  if #positions == 0 then return end
  local ci, cj = info.prefix .. "ci", info.prefix .. "cj"
  local owners = surface.calculate_tile_properties({ci, cj}, positions)
  if not (owners[ci] and owners[cj]) then return end
  for i, entity in ipairs(resources) do
    if not attached() then return end
    local key = owner_key(owners[ci][i], owners[cj][i])
    local site = pending[key]
    -- Only a pending owner needs a live resource check after earlier callbacks.
    local name = site and entity.valid and entity.amount > 0 and entity.name
    if name and info.managed[name] and belongs(info, site, name) then
      if not site.confirmed_anchor and site.verified_resource ~= name then book.observe(si, force, site, name) end
      site.verified_resource = name
      if site.confirmed_anchor then
        finish(pending, anchors, key, site, si, force)
        if next(pending) == nil then return end
      end
    end
  end
end
return M
