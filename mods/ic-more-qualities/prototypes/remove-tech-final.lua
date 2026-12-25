-- The shared pass in data-final-fixes removes unlock-quality effects without
-- mutating arrays owned by other technologies. A legacy tier with no unlocks
-- left at entry can already be empty or contain just an evolution note.
-- Hide it rather than deleting an ID that a prerequisite or save can reference.
for _, name in ipairs({"legendary-quality", "epic-quality"}) do
  local technology = data.raw.technology[name]
  if technology then
    local useful = false
    for _, effect in ipairs(technology.effects or {}) do
      if effect.type ~= "nothing" and effect.type ~= "unlock-quality" then
        useful = true
        break
      end
    end
    if not useful then
      technology.hidden = true
      technology.enabled = false
    end
  end
end
