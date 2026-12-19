-- Load bank window: mode, power, whether it pays off now.
local S = require("shared")
local state = require("scripts.state")
local engine = require("scripts.engine")
local U = require("scripts.util")
local G = require("scripts.gui")

local W = {}
local NAME = "ppd_loadbank"

function W.close(player)
  local f = player.gui.screen[NAME]
  if f and f.valid then f.destroy() end
  state.player(player.index).lb = nil
end

function W.open(player, lb)
  if not (player and lb and lb.e.valid and lb.e.force == player.force) then return end
  W.close(player)
  local refs = {}
  local frame = player.gui.screen.add({ type = "frame", name = NAME, direction = "vertical" })
  frame.auto_center = true
  G.titlebar(frame, { "entity-name.ppd-load-bank" }, "lb-close")
  local body = frame.add({ type = "flow", direction = "horizontal" })
  body.style.horizontal_spacing = 12
  local left = body.add({ type = "frame", style = "inside_shallow_frame", direction = "vertical" })
  left.style.width = 170
  local pf = left.add({ type = "frame", style = "deep_frame_in_shallow_frame" })
  pf.style.margin = 8
  local preview = pf.add({ type = "entity-preview" })
  preview.style.width = 146
  preview.style.height = 120
  preview.entity = lb.e
  G.add(left, { type = "flow", style_mods = { padding = { 0, 8, 8, 8 }, vertical_align = "center", horizontal_spacing = 6 }, children = {
    { type = "sprite", ref = "st_sprite", sprite = "utility/status_working" },
    { type = "label", ref = "st_label" } } }, refs)
  local right = body.add({ type = "frame", style = "inside_shallow_frame", direction = "vertical" })
  right.style.width = 470
  G.add(right, { type = "frame", style = "subheader_frame", style_mods = { horizontally_stretchable = true }, children = {
    { type = "label", style = "subheader_caption_label", ref = "dname" } } }, refs)
  local c = G.add(right, { type = "flow", direction = "vertical", style_mods = { padding = 12, vertical_spacing = 8 } })
  G.add(c, { type = "flow", style_mods = { vertical_align = "center", horizontal_spacing = 0 }, children = {
    { type = "label", caption = { "ppd-gui.lb-mode" }, style_mods = { width = 110 } },
    { type = "button", caption = { "ppd-gui.lb-manual" }, ref = "m1", tags = { ppd = "lb-mode", mode = 1 } },
    { type = "button", caption = { "ppd-gui.lb-signal" }, ref = "m2", tags = { ppd = "lb-mode", mode = 2 }, tooltip = { "ppd-gui.lb-signal-tip" } },
    { type = "button", caption = { "ppd-gui.lb-auto" }, ref = "m3", tags = { ppd = "lb-mode", mode = 3 }, tooltip = { "ppd-gui.lb-auto-tip" } },
  } }, refs)
  G.add(c, { type = "flow", style_mods = { vertical_align = "center", horizontal_spacing = 8 }, children = {
    { type = "label", caption = { "ppd-gui.lb-power" }, style_mods = { width = 110 } },
    { type = "slider", ref = "slider", minimum_value = 0, maximum_value = 100, value = 0, value_step = 1,
      tags = { ppd = "lb-slider" }, style_mods = { width = 230 } },
    { type = "label", ref = "cur", style_mods = { font = "default-semibold", minimal_width = 80, horizontal_align = "right" } },
  } }, refs)
  G.add(c, { type = "label", ref = "note", caption = { "ppd-gui.lb-note" },
    style_mods = { font = "default-small", font_color = { 0.7, 0.7, 0.7 }, single_line = false, maximal_width = 440 } }, refs)
  G.add(c, { type = "table", column_count = 2, style_mods = { horizontal_spacing = 16 }, children = {
    { type = "label", caption = { "ppd-gui.lb-without" } }, { type = "label", ref = "r_without", style_mods = { font = "default-semibold" } },
    { type = "label", caption = { "ppd-gui.lb-with" } }, { type = "label", ref = "r_with", style_mods = { font = "default-semibold" } },
  } }, refs)
  local box = c.add({ type = "frame", style = "deep_frame_in_shallow_frame", direction = "vertical" })
  box.style.padding = 8
  box.style.horizontally_stretchable = true
  refs.verdict = box.add({ type = "flow", direction = "vertical" })
  state.player(player.index).lb = { unit = lb.unit, refs = refs }
  player.opened = frame
  W.refresh(player)
end

function W.refresh(player)
  local pd = state.player(player.index)
  local t = pd.lb
  if not t then return end
  local lb = storage.lb[t.unit]
  local r = t.refs
  if not (lb and lb.e.valid and lb.e.force == player.force and r.slider.valid) then
    W.close(player)
    return
  end
  for i = 1, 3 do
    r["m" .. i].toggled = (lb.mode == i)
    r["m" .. i].style.font = (lb.mode == i) and "default-bold" or "default"
  end
  r.slider.enabled = (lb.mode == 1)
  if lb.mode == 1 then r.slider.slider_value = math.floor(lb.w / 1e5 + 0.5) end
  r.cur.caption = U.power(lb.mode == 1 and lb.w or lb.cur or 0)
  local ds = lb.did and storage.dist[lb.did]
  local lead = ds and storage.tr[ds.lead]
  if not (lead and lead.e.valid and lead.e.force == player.force and lb.eei and lb.eei.valid
      and ds.out_net and engine.bank_network(lb.eei) == ds.out_net) then ds, lead = nil, nil end
  local working = (lb.cur or 0) > 0 and lb.eei and lb.eei.valid and lb.eei.energy > 0
  r.st_sprite.sprite = working and "utility/status_working" or "utility/status_yellow"
  r.st_label.caption = working and { "ppd-gui.lb-working" } or { "ppd-gui.lb-idle" }
  if not (ds and lead and ds.N and ds.N > 0) then
    r.dname.caption = { "ppd-gui.lb-no-district" }
    r.r_without.caption = "—"
    r.r_with.caption = "—"
    G.lines(r.verdict, { { level = "warn", msg = { "ppd-gui.lb-pointless" } } }, 420)
    return
  end
  local tier = S.TIERS[lead.tier]
  r.dname.caption = { "ppd-gui.lb-district", engine.name_of(lead), { "", "Т-", tier.key } }
  r.r_with.caption = U.pct(ds.r)
  local bank = ds.bank_rate
  local load = ds.Lnow
  local sample = ds.bank_sample
  local ready = bank and load and bank <= load and sample and sample.tick == ds.t
    and sample.net and sample.net.valid and sample.rev == storage.rebuilds and sample.lead == lead.unit
    and lb.eei.electric_network and lb.eei.electric_network.parent_network == sample.net
  local base = ready and load - bank
  r.r_without.caption = base and U.pct(base / ds.N) or "—"
  local msg, level
  if not ds.zone or (ds.bonus or 0) <= 0 then
    msg, level = {"ppd-gui.lb-no-bonus"}, "warn"
  elseif not ready or not lead.b or lead.b <= 0 or ds.rnow < ds.lo or ds.rnow > ds.hi or ds.off or ds.loop or ds.conv then
    msg, level = {"ppd-gui.lb-no-sample"}, "warn"
  elseif bank == 0 then
    msg, level = {"ppd-gui.lb-off"}, "warn"
  else
    -- One transformer, no transit. Explicit steady-load model, not an observed
    -- counterfactual. The bank demand is the metered sum for this output network.
    local B = lead.b
    local before_b = base >= ds.lo * ds.N and base <= ds.hi * ds.N and B or 0
    local with = load / (1 + B) + lead.idle
    local without = base / (1 + before_b) + lead.idle
    local good = with < without
    msg = {good and "ppd-gui.lb-good" or "ppd-gui.lb-bad", U.tpower(with), U.tpower(without)}
    level = good and "ok" or "warn"
  end
  G.lines(r.verdict, {{level = level, msg = msg}}, 420)
end

function W.on_click(player, el, tags)
  local a = tags.ppd
  if a == "lb-close" then
    W.close(player)
    return true
  end
  local t = state.player(player.index).lb
  local lb = t and storage.lb[t.unit]
  if not (lb and lb.e.valid and lb.e.force == player.force) then return false end
  if a == "lb-mode" and (tags.mode == 1 or tags.mode == 2 or tags.mode == 3) then
    lb.mode = tags.mode
    W.refresh(player)
    return true
  end
  return false
end

function W.on_value(player, el, tags)
  if tags.ppd ~= "lb-slider" then return false end
  local t = state.player(player.index).lb
  local lb = t and storage.lb[t.unit]
  if not (lb and lb.e.valid and lb.e.force == player.force and lb.mode == 1) then return false end
  lb.w = el.slider_value * 1e5
  t.refs.cur.caption = U.power(lb.w)
  return true
end

return W
