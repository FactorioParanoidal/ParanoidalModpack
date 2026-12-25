-- Shared by the data and control stages. Level 0 is hidden; full strength keeps its saved style name.
local Styles = { steps = 64, bands = { "left", "right", "top", "bottom" } }

function Styles.name(band, level)
  local name = "visible-pollutants-edge-smog-strip-" .. band
  return level == Styles.steps and name or name .. "-alpha-" .. level
end

return Styles
