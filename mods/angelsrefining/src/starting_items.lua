-- This class keeps track of the starting items required by angels.

-- Create class ---------------------------------------------------------------
local starting_items = {}

-------------------------------------------------------------------------------
-- Initiation of the class
-------------------------------------------------------------------------------

-------------------------------------------------------------------------------
-- Behavioural functions
-------------------------------------------------------------------------------
function starting_items:increment_freeplay_starting_item(item_name, incremental_amount)
  -- note that incremental_amount can be negative to reduce the amount.
  local api = remote.interfaces.freeplay
  if api and api.get_created_items and api.set_created_items then
    local items_to_insert = remote.call("freeplay", "get_created_items")
    if type(items_to_insert) ~= "table" then return end
    local current = items_to_insert[item_name]
    if current ~= nil and type(current) ~= "number" then return end
    local new_amount = (current or 0) + incremental_amount
    items_to_insert[item_name] = new_amount > 0 and new_amount or 0 -- cap it at 0
    remote.call("freeplay", "set_created_items", items_to_insert)
  end
end

function starting_items:configure_starting_items()
  -- configuration settings
  local technology_overhaul = script.active_mods["angelsindustries"] and settings.startup["angels-enable-tech"].value
    or false
  local components_overhaul = technology_overhaul
    or (script.active_mods["angelsindustries"] and settings.startup["angels-enable-components"].value)
    or false

  self:increment_freeplay_starting_item("angels-burner-ore-crusher", 1)

  if script.active_mods["bobclasses"] then -- fix character classes starting point
    if components_overhaul then
      self:increment_freeplay_starting_item("iron-plate", 2)
    end
  end
end

-------------------------------------------------------------------------------
-- Event handlers
-------------------------------------------------------------------------------
function starting_items:on_init()
  self:configure_starting_items()
end

-- Return class ---------------------------------------------------------------
return starting_items
