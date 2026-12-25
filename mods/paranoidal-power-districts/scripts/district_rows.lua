-- The district table keeps a widget per cell, not a second copy of the
-- simulation. A re-sort changes the contents and target unit, not the rows.
local S = require("shared")
local state = require("scripts.state")
local engine = require("scripts.engine")
local advisor = require("scripts.advisor")
local G = require("scripts.gui")
local U = require("scripts.util")
local M = {}

local function row(t)
  local r = {cells = {}}
  local function cell(spec, width)
    local e = t.add(spec)
    if width then e.style.width = width end
    r.cells[#r.cells + 1] = e
    return e
  end
  local name = cell({type = "flow", direction = "horizontal"}, 170)
  name.style.vertical_align = "center"
  r.chip = name.add({type = "sprite", sprite = "ppd-color-1"})
  r.chip.style.size = 14
  r.chip.style.stretch_image_to_widget_size = true
  r.name = name.add({type = "label"})
  r.name.style.maximal_width = 150
  r.tiers = cell({type = "label"}, 120)
  local load = cell({type = "flow", direction = "horizontal"}, 160)
  load.style.vertical_align = "center"
  r.bar = load.add({type = "progressbar", value = 0})
  r.bar.style.width = 110
  r.percent = load.add({type = "label"})
  r.power = cell({type = "label"}, 90)
  r.bonus = cell({type = "label"}, 70)
  r.priority = cell({type = "label"}, 120)
  r.share = cell({type = "label"}, 120)
  r.status = cell({type = "label"}, 160)
  r.show = cell({type = "sprite-button", style = "tool_button", sprite = "utility/center", tooltip = {"ppd-dsp.show"}})
  return r
end

local function update(r, ds, share, automation, cache)
  local lead = storage.tr[ds.lead]
  local st = engine.STATUS[ds.status] or engine.STATUS.idle
  r.chip.sprite = "ppd-color-" .. (lead.color or 1)
  r.name.caption = engine.name_of(lead)
  local labels = {}
  for _, unit in ipairs(ds.units) do
    local m = storage.tr[unit]
    if m == lead or engine.belongs(m, ds, cache) then
      labels[#labels + 1] = "Т-" .. S.TIERS[m.tier].key .. ((m.reserve and automation) and "*" or "")
    end
  end
  local label = table.concat(labels, " + ")
  r.tiers.caption, r.tiers.tooltip = label, label
  r.bar.value = U.clamp((ds.r or 0) / S.LIMIT, 0, 1)
  G.bar_color(r.bar, st.color)
  r.percent.caption = U.pct(ds.r or 0)
  r.power.caption = U.tpower(ds.L or 0)
  local positive = (ds.bonus or 0) > 0
  r.bonus.caption = positive and U.signed_pct(ds.bonus) or {"ppd-gui.none"}
  r.bonus.style.font_color = positive and {0.56, 0.89, 0.42} or {1, 1, 1}
  r.priority.caption = {"ppd-prio." .. (lead.prio or 2)}
  r.share.caption = share and U.pct(share) or "—"
  r.status.caption = {"ppd-status." .. ds.status}
  r.status.style.font_color = st.color
  if r.unit ~= ds.lead then
    r.show.tags = {ppd = "dsp-show", unit = ds.lead}
    r.unit = ds.lead
  end
end

local function key(ds, col, lead, share)
  if col == "name" then return lead.name or "" end
  if col == "tr" then return ds.N or 0 end
  if col == "power" then return ds.L or 0 end
  if col == "bonus" then return ds.bonus or 0 end
  if col == "prio" then return lead.prio or 2 end
  if col == "hour" then return share or -1 end
  if col == "status" then return (engine.STATUS[ds.status] or engine.STATUS.idle).code end
  return ds.r or 0
end

function M.refresh(player, refs, cols, list)
  local pd = state.player(player.index)
  local automation = state.force(player.force.index).has_auto
  local keys, shares = {}, {}
  for _, ds in ipairs(list) do
    local lead = storage.tr[ds.lead]
    local share = advisor.zone_share(lead.h60, ds.lo, ds.hi)
    shares[ds.did] = share
    keys[ds.did] = key(ds, pd.sort, lead, share)
  end
  table.sort(list, function(a, b)
    local x, y = keys[a.did], keys[b.did]
    if x == y then return a.did < b.did end
    if pd.sort_desc then return x > y end
    return x < y
  end)
  local t = refs.rows
  if not refs.view then
    t.clear()
    refs.view, refs.header = {}, {}
    for i, col in ipairs(cols) do
      local b = t.add({type = "button", style = "list_box_item", tags = {ppd = "dsp-sort", col = col[1]}, tooltip = {"ppd-dsp.sort-tip"}})
      b.style.width, b.style.font = col[2], "default-bold"
      refs.header[i] = b
    end
    t.add({type = "empty-widget"})
  end
  for i, col in ipairs(cols) do
    local caption = {"ppd-dsp.col-" .. col[1]}
    if pd.sort == col[1] then caption = {"", caption, pd.sort_desc and " ▼" or " ▲"} end
    refs.header[i].caption = caption
  end
  if refs.empty and #list > 0 then refs.empty.destroy(); refs.empty = nil end
  local rows = refs.view
  for i = #rows, #list + 1, -1 do
    for _, e in ipairs(rows[i].cells) do e.destroy() end
    rows[i] = nil
  end
  local items, cache = {}, {}
  for i, ds in ipairs(list) do
    rows[i] = rows[i] or row(t)
    update(rows[i], ds, shares[ds.did], automation, cache)
    if #items < 30 then
      for _, a in ipairs(advisor.district(ds)) do
        items[#items + 1] = a
        if #items == 30 then break end
      end
    end
  end
  if #list == 0 and not refs.empty then refs.empty = t.add({type = "label", caption = {"ppd-dsp.no-districts"}}) end
  if #items == 0 then items[1] = {level = "ok", msg = {"ppd-dsp.advisor-empty"}} end
  G.lines(refs.advice, items, 1000)
end
return M
