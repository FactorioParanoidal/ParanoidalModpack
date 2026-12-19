-- Localised search: background translation of technology names and of what they unlock, matching and the
-- reason of a match. State lives in the per-player window state `s` (storage.native_players).
local G = require("graph")
local Goal = require("goal")
local M = {}

-- Unlock text format: one name per line, so a match can name the recipe or item it came from.
-- Also invalidate old unlock text when recipes change owners without a version bump.
local UNLOCK_FORMAT = 4
local BUDGET = 32 -- requests per player per call (every 15 ticks)
local SCAN = 256  -- technologies looked at per call, requests or not

-- Search text of what a technology unlocks: names of the unlocked recipes, their products and given items.
-- One translation request per technology. Every name is wrapped in {"?", name, ""}: a name without a locale
-- entry becomes empty instead of failing the whole string. A LocalisedString has at most 20 parameters, so
-- the names are grouped by 20 (two levels: up to 400 names). nil when the technology unlocks nothing.
-- Append directly to the final two-level string; after the 400th name the remaining
-- products and effects cannot change its prefix. A nil return means it is full.
local function add_name(groups, group, localised_name)
  if not group or #group > 20 then
    group = {""}
    groups[#groups + 1] = group
  end
  group[#group + 1] = {"", {"?", localised_name, ""}, "\n"}
  if #groups > 20 and #group > 20 then return nil end
  return group
end
local function unlock_string(t, recipes, items, fluids)
  local groups, seen, group = {""}, {}, nil
  for _, effect in ipairs(t.prototype.effects or {}) do
    if not effect.hidden and effect.type == "unlock-recipe" then
      recipes = recipes or prototypes.recipe
      local key = "recipe/" .. effect.recipe
      local recipe = not seen[key] and recipes[effect.recipe]
      if recipe then
        seen[key] = true
        group = add_name(groups, group, recipe.localised_name)
        if not group then return groups, recipes, items, fluids end
        for _, product in ipairs(recipe.products or {}) do
          local product_key = product.type .. "/" .. product.name
          if not seen[product_key] then
            local proto
            if product.type == "fluid" then
              fluids = fluids or prototypes.fluid
              proto = fluids[product.name]
            else
              items = items or prototypes.item
              proto = items[product.name]
            end
            if proto then
              seen[product_key] = true
              group = add_name(groups, group, proto.localised_name)
              if not group then return groups, recipes, items, fluids end
            end
          end
        end
      end
    elseif not effect.hidden and effect.type == "give-item" then
      local key = "item/" .. effect.item
      if not seen[key] then
        items = items or prototypes.item
        local item = items[effect.item]
        if item then
          seen[key] = true
          group = add_name(groups, group, item.localised_name)
          if not group then return groups, recipes, items, fluids end
        end
      end
    end
  end
  return group and groups or nil, recipes, items, fluids
end

function M.unlock_string(t)
  local ls = unlock_string(t)
  return ls
end

-- Changing locale discards everything. A new graph keeps the name dictionary,
-- but invalidates unlock ownership and all outstanding request IDs.
function M.reset(s, keep_names)
  if not keep_names then s.translations = {} end
  s.pending, s.unlock_pending = {}, nil
  s.request_index, s.unlock_index = 1, 1
  s.unlock_texts, s.unlock_raw = {}, {}
  s.retry, s.translation_failures = {}, 0
  s.unlock_format = UNLOCK_FORMAT
end

local function bind(s, g)
  if s.unlock_format ~= UNLOCK_FORMAT then
    for n,text in pairs(s.translations or {}) do s.translations[n] = G.lower(text) end
    s.translations = s.translations or {}
    M.reset(s, true)
  elseif s.names_serial ~= g.serial then M.reset(s, true) end
  s.names_serial = g.serial
end

local function failed(s, job)
  if job.retried then s.translation_failures = s.translation_failures + 1
  else job.retried = true; s.retry[#s.retry+1] = job end
end

-- One native batch per player and step, with a separate cap on scanning names
-- that produce no request. A transient failure gets one retry, never a busy loop.
function M.step(p, s)
  local force = p.force
  local g = Goal.graph(force)
  bind(s, g)
  local names = g.names
  if s.unlock_index > #names and #s.retry == 0 then return g, false end
  local technologies, recipes, items, fluids = force.technologies
  local strings, jobs = {}, {}
  for i = 1, SCAN do
    if #strings == BUDGET then break end
    local name, unlock, job
    if s.request_index <= #names then
      name = names[s.request_index]; s.request_index = s.request_index + 1
    elseif s.unlock_index <= #names then
      name = names[s.unlock_index]; s.unlock_index = s.unlock_index + 1; unlock = true
    elseif #s.retry > 0 then
      job = table.remove(s.retry); name, unlock = job.name, job.unlock
    else break end
    local ls
    if unlock then
      ls, recipes, items, fluids = unlock_string(technologies[name], recipes, items, fluids)
    elseif not s.translations[name] then ls = technologies[name].localised_name end
    if ls then
      strings[#strings+1] = ls
      jobs[#jobs+1] = job or {name=name, unlock=unlock}
    end
  end
  if #strings > 0 then
    local ids = p.request_translations(strings)
    for i,job in ipairs(jobs) do
      local id = ids[i]
      if id then s.pending[id] = job else failed(s, job) end
    end
  end
  return g, s.unlock_index <= #names or #s.retry > 0
end

function M.percent(p, s, stepped_graph)
  local g = stepped_graph or Goal.graph(p.force)
  bind(s, g)
  local total = #g.names
  if total == 0 then return 100 end
  local requested = math.min(s.request_index - 1, total) + math.min(s.unlock_index - 1, total)
  local waiting = table_size(s.pending) + #s.retry
  if requested >= 2 * total and waiting == 0 then return 100, s.translation_failures end
  return math.min(99, math.floor(math.max(0, requested - waiting) * 100 / (2 * total)))
end

-- Does `n` match the lower-cased query? Returns false, true (by its name) or the unlocked name it matched.
function M.match(s, n, query)
  if string.find(G.lower(n), query, 1, true) then return true end
  local name = s.translations and s.translations[n]
  if name and string.find(name, query, 1, true) then return true end
  local text = s.unlock_texts and s.unlock_texts[n]
  if not text then return false end
  local at = string.find(text, query, 1, true)
  if not at then return false end
  -- The line around the match; lower-casing keeps byte lengths, so the same range of the raw text has the case.
  local from = at
  while from > 1 and string.sub(text, from - 1, from - 1) ~= "\n" do from = from - 1 end
  local to = string.find(text, "\n", at, true)
  to = to and to - 1 or #text
  local raw = s.unlock_raw and s.unlock_raw[n]
  local line = raw and #raw == #text and string.sub(raw, from, to) or string.sub(text, from, to)
  return line ~= "" and line or true
end

-- The UI displays the native technology name. Only unlock matches need the
-- raw translation to display the original case of the matched line.
function M.translated(s, e, skip_match)
  if s.unlock_format ~= UNLOCK_FORMAT then return end
  local job = s.pending[e.id]
  if not job then return end
  s.pending[e.id] = nil
  if not e.translated then failed(s, job); return nil, #s.retry > 0 end
  local text = G.lower(e.result)
  if job.unlock then
    s.unlock_texts[job.name], s.unlock_raw[job.name] = text, e.result
  else s.translations[job.name] = text end
  if not skip_match then return text end
end

return M
