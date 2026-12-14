-- Localised search: background translation of technology names and of what they unlock, matching and the
-- reason of a match. State lives in the per-player window state `s` (storage.native_players).
local G = require("graph")
local Goal = require("goal")
local M = {}

-- Unlock text format: one name per line, so a match can name the recipe or item it came from.
-- Also invalidate old unlock text when recipes change owners without a version bump.
local UNLOCK_FORMAT = 3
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
    if effect.type == "unlock-recipe" then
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
    elseif effect.type == "give-item" then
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

local function fields(s)
  if s.unlock_format == UNLOCK_FORMAT and s.translations and s.pending and s.request_index
    and s.unlock_index and s.unlock_pending and s.unlock_texts and s.unlock_raw then return end
  s.translations = s.translations or {}; s.pending = s.pending or {}; s.request_index = s.request_index or 1
  s.unlock_index = s.unlock_index or 1; s.unlock_pending = s.unlock_pending or {}
  s.unlock_texts = s.unlock_texts or {}; s.unlock_raw = s.unlock_raw or {}
  if s.unlock_format ~= UNLOCK_FORMAT then
    s.unlock_format = UNLOCK_FORMAT
    s.unlock_index = 1; s.unlock_pending = {}; s.unlock_texts = {}; s.unlock_raw = {}
  end
end

-- Forget all translations (the player's language changed).
function M.reset(s)
  s.translations = {}; s.pending = {}; s.request_index = 1
  s.unlock_index = 1; s.unlock_pending = {}; s.unlock_texts = {}; s.unlock_raw = {}
end

-- Background translation: runs for every connected player from joining the game, window open or not.
-- Technology names first, then the unlock texts. When the graph is rebuilt both walks restart and skip
-- what is already known.
function M.step(p, s)
  fields(s)
  local force = p.force
  local g = Goal.graph(force)
  local technologies
  local names = g.names
  if s.names_serial ~= g.serial then
    s.names_serial = g.serial; s.request_index = 1; s.unlock_index = 1
  end
  local budget, scan = BUDGET, SCAN
  while budget > 0 and scan > 0 do
    local n = names[s.request_index]
    if not n then break end
    s.request_index = s.request_index + 1; scan = scan - 1
    if not s.translations[n] then
      budget = budget - 1
      technologies = technologies or force.technologies
      local id = p.request_translation(technologies[n].localised_name)
      if id then s.pending[id] = n end
    end
  end
  if names[s.request_index] then return g end
  -- Reuse read-only prototype views only inside this unlock batch. Nothing escapes the step.
  local recipes, items, fluids
  while budget > 0 and scan > 0 do
    local n = names[s.unlock_index]
    if not n then break end
    s.unlock_index = s.unlock_index + 1; scan = scan - 1
    if not s.unlock_texts[n] then
      technologies = technologies or force.technologies
      local ls
      ls, recipes, items, fluids = unlock_string(technologies[n], recipes, items, fluids)
      if ls then
        budget = budget - 1
        local id = p.request_translation(ls)
        if id then s.unlock_pending[id] = n end
      end
    end
  end
  return g
end

-- Share of the translation done, 0..100; 100 only when everything is requested and answered.
function M.percent(p, s, stepped_graph)
  if not stepped_graph then fields(s) end
  local total = #(stepped_graph or Goal.graph(p.force)).names
  if total == 0 then return 100 end
  local requested = math.min(s.request_index - 1, total) + math.min(s.unlock_index - 1, total)
  local waiting = table_size(s.pending) + table_size(s.unlock_pending)
  if requested >= 2 * total and waiting == 0 then return 100 end
  return math.min(99, math.floor(math.max(0, requested - waiting) * 100 / (2 * total)))
end

-- Does `n` match the lower-cased query? Returns false, true (by its name) or the unlocked name it matched.
function M.match(s, n, query)
  if string.find(G.lower(n), query, 1, true) then return true end
  local name = s.translations and s.translations[n]
  if name and string.find(G.lower(name), query, 1, true) then return true end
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

-- Always consume the answer. Names only need folding here if the caller can schedule a refresh;
-- unlock texts also need their folded form for future searches.
function M.translated(s, e, skip_match)
  local name = s.pending and s.pending[e.id]
  if name then
    s.pending[e.id] = nil
    if e.translated then
      s.translations[name] = e.result
      if not skip_match then return G.lower(e.result) end
    end
    return nil
  end
  name = s.unlock_pending and s.unlock_pending[e.id]
  if name then
    s.unlock_pending[e.id] = nil
    if e.translated then
      -- Stored lower-cased for matching and raw for showing the matched name with its case.
      local text = G.lower(e.result)
      s.unlock_texts[name] = text; s.unlock_raw[name] = e.result
      return text
    end
  end
  return nil
end

return M
