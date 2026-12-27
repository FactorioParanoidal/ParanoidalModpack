-- Private observations, not the world generator's cache. Evicting a card must never
-- consume a survey, a reward, an administrative claim or a physical deposit.
local M = {}
local RECENT, PINNED = 32, 12

function M.get(si, fi, create)
  local all = storage.rso_books
  local forces = all and all[si]
  local book = forces and forces[fi]
  if not book and create then
    all = all or {}; storage.rso_books = all
    forces = forces or {}; all[si] = forces
    book = {surface=si, force=fi, rows={}, ids={}, owners={}, revision=0, plan={ids={}, stops={}}}
    forces[fi] = book
  end
  return book
end

function M.changed(book)
  book.revision = book.revision + 1
end

local function count_pins(book)
  local n = 0
  for _, row in pairs(book.rows) do if row.pin then n = n + 1 end end
  return n
end

function M.can_pin(book) return count_pins(book)<PINNED end

local function trim(book)
  if #book.ids - count_pins(book) <= RECENT then return end
  for i, id in ipairs(book.ids) do
    local row = book.rows[id]
    if not row.pin then
      if row.owner and book.owners[row.owner] == id then book.owners[row.owner] = nil end
      table.remove(book.ids, i)
      book.rows[id] = nil
      return
    end
  end
end

function M.pin(book, row, enabled)
  if (row.pin == true) == enabled then return true end
  if enabled then
    if count_pins(book) >= PINNED then return false end
    row.pin = true
  else
    if row.watch or row.assignment or row.reserve or row.in_plan then return false end
    row.pin = nil
    -- Move a released pin to the recent end rather than dropping it on release.
    for i, id in ipairs(book.ids) do if id == row.id then table.remove(book.ids, i); break end end
    book.ids[#book.ids+1] = row.id
    trim(book)
  end
  M.changed(book)
  return true
end

local function insert(book, row)
  storage.rso_next_card = (storage.rso_next_card or 0) + 1
  row.id, row.tick, row.seen = storage.rso_next_card, game.tick, {}
  book.rows[row.id] = row
  book.ids[#book.ids+1] = row.id
  if row.owner then book.owners[row.owner] = row.id end
  trim(book)
  M.changed(book)
  return row
end

function M.area(book, area, name)
  return insert(book, {x=(area.x1+area.x2)/2, y=(area.y1+area.y2)/2,
    area=area, name=name, source="area"})
end

function M.issue(si, fi, key, site, radar, source)
  local book = M.get(si, fi, true)
  local row = key and book.rows[book.owners[key]]
  if not row or row.stale or row.name ~= site.name or row.partner ~= site.partner then
    row = insert(book, {owner=key, x=site.x, y=site.y, name=site.name, partner=site.partner,
      radius=site.radius, liquid=site.liquid, estimate=site.estimate, grade=site.grade,
      vein=site.vein, core=site.core, guard=site.guard, form=site.form, feature=site.feature,
      source=source})
  end
  if radar then row.origin = {x=radar.x, y=radar.y, unit=radar.unit} end
  return row.id
end

-- Use the ID assigned at issuance, never an approximate GPS match. A legacy
-- pending survey has no card, but still completes through the old event path.
function M.observe(si, fi, site, name, finished)
  if not site.card_id then return end
  local book = M.get(si, fi)
  local row = book and book.rows[site.card_id]
  if not row or row.stale then return end
  -- Opening the landmark after an earlier sighting is a receipt, not a
  -- fresh sighting. Keep the date of the resource evidence in that case.
  if name and (not finished or not row.seen[name]) then row.seen[name] = game.tick end
  if site.confirmed_anchor then row.anchor = true end
  if finished then row.confirmed, row.found = game.tick, name end
  M.changed(book)
end

function M.clear(si)
  if storage.rso_books then storage.rso_books[si] = nil end
end

function M.retire(retired)
  for si, forces in pairs(storage.rso_books or {}) do
    for fi in pairs(forces) do if retired(fi) then forces[fi] = nil end end
    if not next(forces) then storage.rso_books[si] = nil end
  end
end

function M.invalidate(si, reason)
  for _, pending in pairs((storage.survey_pending or {})[si] or {}) do
    for _, site in pairs(pending) do
      -- Continue the original claim; never attach a new model's card to it.
      site.retired_card,site.card_id = true,nil
    end
  end
  for _, book in pairs((storage.rso_books or {})[si] or {}) do
    book.owners = {}
    for _, row in pairs(book.rows) do
      row.stale = reason
      -- The sampling worker retires the contour and its series separately.
    end
    M.changed(book)
  end
end

return M
