minime.entered_file()
------------------------------------------------------------------------------------

minime.ignore_chars = minime.ignore_chars or minime.get_ignore_characters()
minime.show("Won't check guns_inventory_size of  these characters",
            minime.ignore_chars)

------------------------------------------------------------------------------------
------------------------------------------------------------------------------------
--        Set guns_inventory_size of dummy to maximum size among characters       --
------------------------------------------------------------------------------------
------------------------------------------------------------------------------------
local chars = data.raw.character
local dummy = chars[minime.dummy_character_name]

local guns = dummy.guns_inventory_size or 3
local slots = dummy.inventory_size

minime.writeDebugNewBlock("Checking guns_inventory_size of characters!")
for name, char in pairs(chars) do
  if name ~= dummy.name and not minime.ignore_chars[name] then
    guns = math.max(guns, char.guns_inventory_size or 3)
    slots = math.max(slots, char.inventory_size or 0)
  end
end

minime.writeDebugNewBlock("Dummy must have %s gun slots!", {guns})
dummy.guns_inventory_size = guns
-- The dummy must also hold large modded base inventories before bonuses.
dummy.inventory_size = slots


------------------------------------------------------------------------------------
minime.entered_file("leave")
