-- Bob deposits and Angel cores have different IDs. Only the Angel caller
-- can confirm which cores it registered, and which parent each one uses.
local gems = require("__bobores__/prototypes/gem-catalog")
local function roll(source, product, probability)
  if not source or (probability ~= nil and probability <= 0) then return false end
  if not bobmods.lib.item.exists("item", product) then return false end
  local accepted, obtainable = bobmods.lib.resource.add_result(source, {
    type = "item", name = product, amount = 1, independent_probability = probability,
  })
  return accepted and obtainable
end

return function(cores, yield_probability, registered)
  local ores, resource = bobmods.ores, bobmods.lib.resource
  local options = ores.settings
  local function host(parent, core)
    local name = cores and core or parent
    if cores and registered and not registered(core, parent) then return end
    local deposit = data.raw.resource[name]
    if deposit and deposit.minable then return name end
  end
  local gem = host(ores.gems.name, "infinite-gem-ore")
  if ores.gems.enabled and gem then
    if options.UnsortedGemOre then
      roll(gem, ores.gems.name, yield_probability)
    else
      -- Replace the unsorted result only as a group. Its yield multiplier
      -- applies to these six rolls, not to the unrelated host bonuses below.
      resource.add_results(gem, gems.products(gems.mining, yield_probability), ores.gems.name)
    end
  end
  if options.GemsFromOtherOres and options.GemProbability > 0 then
    for _, spec in ipairs(gems.byproducts) do
      local name = host(spec.source, spec.core)
      if name then resource.add_results(name, gems.products(spec.gems, options.GemProbability)) end
    end
  end
  local lead = host(ores.lead.name, "infinite-lead-ore")
  local from_lead = options.LeadGivesNickel and roll(lead, ores.nickel.name, options.LeadNickelRatio)
  if not options.NickelGivesCobalt then return false end
  local nickel = ores.nickel.enabled and host(ores.nickel.name, "infinite-nickel-ore")
  local source, chance
  if nickel and data.raw.resource[nickel].autoplace then
    source, chance = nickel, options.NickelCobaltRatio
  elseif from_lead then
    -- Keep this independent of the nickel drop on an individual operation.
    source, chance = lead, options.LeadNickelRatio * options.NickelCobaltRatio
  elseif nickel then
    source, chance = nickel, options.NickelCobaltRatio
  end
  -- Scenario-only deposits can keep their extra products, but must not
  -- advertise a new ore supply to the default Plates processing chain.
  return roll(source, ores.cobalt.name, chance) and data.raw.resource[source].autoplace ~= nil
end
