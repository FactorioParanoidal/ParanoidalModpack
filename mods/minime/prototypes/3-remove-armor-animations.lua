if not minime.get_startup_setting("minime_remove-armor-animations") then return end
minime.ignore_chars = minime.ignore_chars or minime.get_ignore_characters()

for name, char in pairs(data.raw.character) do
  if char.animations and not (minime.ignore_chars[name] or char.minime_ignore_me) then
    -- Keep armor-independent levels in their original order. Never leave a
    -- sparse array or remove the only available animation from a modded skin.
    local basic = {}
    for _, level in ipairs(char.animations) do
      if not level.armors then basic[#basic + 1] = level end
    end
    if #basic > 0 and #basic < #char.animations then char.animations = basic end
  end
end
