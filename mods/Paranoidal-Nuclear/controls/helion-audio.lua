-- Each visitor owns only a cue cursor and a short overlap schedule. A sound
-- never advances the model or consumes shared randomness. See induction_audio.py.
local A={}
local hop=90 -- 1.50 s + 0.16 s of complementary overlap in both takes
function A.listen(p,v,s,tick)
  local function play(name,volume,position)
    p.play_sound{path='pnuc-helion-'..name,volume_modifier=volume,position=position}
  end
  if v.sound~=nil and v.sound~=s.serial then
    if s.cue=='lock' then
      v.second=nil
      if s.on then
        play('lock',.56);play('field',.42)
        v.ramp=true;v.nextSound=tick+hop
      else
        play('reset',.4);v.ramp=nil
      end
    elseif s.cue=='ignite' then
      play('ignite',.65);v.ramp=nil;v.nextSound=tick+38
    elseif s.cue=='arc' then
      local target=s.targets and s.targets[s.strike]
      play(s.serial%2==0 and 'arc' or 'arc-b',.45,target and target.valid and target.position or nil)
    elseif s.cue=='release' or s.cue=='quench' then
      v.ramp=nil;v.nextSound=tick+hop
      if s.cue=='quench' then play('quench',.63);play('alarm',.32)
      else play('release',.54) end
    end
  end
  v.sound=s.serial
  if tick<(v.nextSound or 0) then return end
  if not s.on or s.waiting then
    v.ramp=nil;v.nextSound=tick+60
  elseif v.ramp then
    -- Splitting spin-up lets a stop cancel its accelerating second half.
    v.ramp=nil;play('ramp',.42);v.nextSound=tick+hop
  else
    local bed=not s.lit and 'preheat' or s.stage=='surge' and 'surge' or s.lock>.38 and 'lock-in' or 'burn'
    local volume=not s.lit and .13 or .16+.09*s.ion+(bed=='surge' and .04 or 0)
    play(bed..(v.second and '-b' or ''),volume)
    v.second=not v.second;v.nextSound=tick+hop
  end
end
return A
