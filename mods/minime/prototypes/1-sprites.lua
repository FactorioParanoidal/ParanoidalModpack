if not minime.character_selector then return end
local schemes = {plexpt_1 = "btn1.png", plexpt_2 = "btn2.png"}
local alternate = schemes[minime.get_startup_setting("minime_icon-scheme")]
local function sprite(key, filename, size, flag)
  return {
    type = "sprite",
    name = minime.sprite_names[key],
    filename = minime.IMG_PATH..(alternate or filename),
    priority = "extra-high-no-scale",
    flags = {flag or "icon"},
    size = alternate and 128 or size,
  }
end

local sprites = {
  sprite("button", "gui-toggle-button-dark-64.png", 64, "gui-icon"),
  sprite("shortcut", "gui-toggle-shortcut-dark-32.png", 32),
  sprite("shortcut_small", "gui-toggle-shortcut-dark-24.png", 24),
  sprite("shortcut_disabled", "gui-toggle-shortcut-light-32.png", 32),
  sprite("shortcut_small_disabled", "gui-toggle-shortcut-light-24.png", 24),
}
data:extend(sprites)
if minime.is_debug then
  for _, entry in ipairs(sprites) do minime.created_msg(entry) end
end
