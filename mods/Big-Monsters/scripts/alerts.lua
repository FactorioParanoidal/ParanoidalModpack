local alerts = {}
local music = script.active_mods['mferrari-mod-sounds']
local sounds = music and {'mferrari_tense_music_1m', 'mferrari_tense_music_2m', 'mferrari_tense_music_3m'}
  or {'mf_sound_alarm_1', 'mf_sound_alarm_2', 'mf_sound_siren'}

-- Only pass a location for alerts that already disclose it. The sandbox
-- relay must not reveal the positions of unseen monsters.
local function message(force, key, surface, position)
  if not storage.show_alerts then return end
  local text = {key}
  mf_print(force, {'bm-txt-alert'}, colors.lightred, maf_icons.warning)
  mf_print(force, text, colors.lightred, maf_icons.info)
  local sandbox = remote.interfaces['blueprint-sandboxes']
  if sandbox and sandbox.relay_base_alert then
    remote.call('blueprint-sandboxes', 'relay_base_alert', force.index, text,
      surface and surface.index, position, true, storage.play_sound_alert and 'utility/alert_destroyed' or nil)
  end
end

function alerts.send(force, key, sound, surface, position)
  message(force, key, surface, position)
  if sound and storage.play_sound_alert then
    force.play_sound{path=sounds[sound], override_sound_type=music and 'ambient' or nil}
  end
end

function alerts.entity(force, key, sound, entity)
  if not (entity and entity.valid) then return end
  alerts.send(force, key, sound)
  if storage.show_cameras and entity.valid then CreateCameraForForce(force, entity, entity.surface, nil, nil, 120, 0.15) end
end

return alerts
