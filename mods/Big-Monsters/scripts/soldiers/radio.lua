local packets = require('frequency')
local radio = {}

local function play(op, sound)
  if storage.play_sound_alert and op.force.valid then
    op.force.play_sound{path='bm-frequency-' .. sound}
  end
end

function radio.call(op, phrase, reply)
  if not storage.play_sound_alert or op.silent then return end
  op.tx = {phrase=phrase, reply=reply, index=0, due=game.tick+30}
  play(op,'call-' .. op.sign)
end

function radio.cut(op)
  if op.silent then return end
  op.silent, op.tx = true, nil
  play(op,'cut')
end

-- The player API cannot cancel a sample already playing. Do not start the
-- next half-second of a message after losing the operator or the relay.
function radio.tick(op, tick)
  local tx = op.tx
  if not tx or tick < tx.due then return end
  if not storage.play_sound_alert then op.tx = nil; return end
  if op.radio and not op.radio.valid or op.relay and not op.relay.valid then radio.cut(op); return end
  tx.index, tx.due = tx.index+1, tick+30
  if tx.index <= packets[tx.phrase] then
    play(op,tx.phrase .. '-' .. tx.index)
  elseif tx.reply then
    play(op,'release')
    tx.phrase, tx.index, tx.reply = tx.reply, 0, nil
  else
    play(op,'release')
    op.tx = nil
  end
end

function radio.notice(op, key, pos, ...)
  if not storage.show_alerts then return end
  local text = {'bm-frequency.' .. key, ...}
  local label = op.identified and {'bm-frequency.call-' .. op.sign} or '???'
  local line = {'','[img=entity/radar] ',label,'  ',text}
  if pos then
    line[#line+1] = string.format(' [gps=%d,%d,%s]',math.floor(pos.x),math.floor(pos.y),op.surface.name)
  end
  op.force.print(line,{color={r=1,g=0.76,b=0.38}})
  local sandbox = remote.interfaces['blueprint-sandboxes']
  if sandbox and sandbox.relay_base_alert then
    remote.call('blueprint-sandboxes','relay_base_alert',op.force.index,line,
      pos and op.surface.index, pos, true, nil)
  end
end

local function mark(op, field, p, icon, text)
  local tag = op[field]
  if tag and tag.valid then
    if tag.text ~= text then tag.text = text end
  else
    -- chart() is asynchronous. Retry the tag only while the operation owns it.
    op[field] = op.force.add_chart_tag(op.surface,{position=p,text=text,icon={type='item',name=icon}})
  end
end

function radio.clear(op)
  for _, field in ipairs({'origin_tag','target_tag'}) do
    local tag = op[field]
    if tag and tag.valid then tag.destroy() end
    op[field] = nil
  end
end

function radio.reveal(op)
  local p = op.site
  if storage.show_alerts then op.force.chart(op.surface,{{p.x-12,p.y-12},{p.x+12,p.y+12}}) end
  if storage.show_cameras then CreateCameraForForce(op.force,p,op.surface,nil,nil,35,0.42) end
end

function radio.markers(op, tick)
  if not storage.show_alerts then radio.clear(op); return end
  mark(op,'origin_tag',op.site,'radar',op.silent and '×' or 'CH–0' .. op.sign)
  if not op.identified then return end
  local remaining = math.max(0,math.ceil((op.attack_at-tick)/60))
  local text = remaining > 0 and string.format('%d:%02d',math.floor(remaining/60),remaining%60) or '!'
  if op.phase == 'extraction' then text = '↗' end
  mark(op,'target_tag',op.destination,'firearm-magazine',text)
end

return radio
