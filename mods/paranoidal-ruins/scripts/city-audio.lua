-- One-shots, never a sound loop or a queue. The discovery radius can be
-- wider than the screen: these are close-up impressions for local listeners.
local mix = require("sound.city")
local M = {}

local function play(player, clip, gap)
  if player.controller_type ~= defines.controllers.character then return end
  local next_tick = storage.city_audio_until
  if gap and next_tick and (next_tick[player.index] or 0) > game.tick then return end
  local volume = player.mod_settings["pd-ruins-city-volume"].value
  if volume == 0 then return end
  local path = "pd-ruins-city-" .. clip
  if not helpers.is_valid_sound_path(path) then return end
  if not next_tick then next_tick = {}; storage.city_audio_until = next_tick end
  next_tick[player.index] = game.tick + (gap or 180)
  player.play_sound{path = path, volume_modifier = volume / 100}
end

-- Suppress the chat beeps accompanying the same gesture, not notifications
-- from the old collection or other mods. No change to message visibility.
function M.notice(site, color)
  return {color = color, sound = mix.halls[site.kind] and defines.print_sound.never or nil}
end

function M.discover(site, force, margin)
  local clip = mix.streets[site.name] and site.name or mix.halls[site.kind] and "pendulum"
  if not clip then return false end
  local reach = site.half + margin
  for _, player in pairs(force.connected_players) do
    local c = player.character
    if c and c.valid and c.surface_index == site.surface then
      local pos = c.position
      if math.abs(pos.x - site.x) <= reach and math.abs(pos.y - site.y) <= reach then
        play(player, clip, 300)
      end
    end
  end
  return true
end

function M.detail(player, clip) play(player, clip, 90) end

-- A mural takes precedence over a previous gesture. Only players in this
-- room hear it; the expedition ledger and the street projection stay silent.
function M.finale(site, K)
  if not mix.halls[site.kind] then return false end
  for _, p in ipairs(K.players(site)) do play(p.player, site.kind) end
  return true
end

return M
