local button = "my-droids-button"
return {
  mod = "paranoidal-my-droids",
  button = button,
  button_setting = "gu_button_" .. button,
  root = "my-droids-window",
  layout = 2, -- saved windows can predate the current children and action tags
  input = "nan-e-toggle", -- Keep the existing Alt+N binding; it opens the common window now.
}
