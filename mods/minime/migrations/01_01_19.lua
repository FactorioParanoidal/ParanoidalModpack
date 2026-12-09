minime.entered_file()

-- Rebuild the preview layout without sweeping the world. Old saves could adopt both
-- surfaces by name and characters by position; leave any unproven objects in place.
for character in pairs(storage.minime_preview_rooms or {}) do
  minime_surfaces.preview_rooms.clear(character)
end
storage.rebuild_preview_characters = true

-- The old dummy_dungeon name did not record its creator either.
minime.entered_file("leave")
