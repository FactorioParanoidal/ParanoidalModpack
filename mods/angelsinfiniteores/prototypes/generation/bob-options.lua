if mods["bobores"] then
  local function add_bonus(resource_name, item_name, probability)
    if data.raw.resource[resource_name] and bobmods.lib.item.get_type(item_name) then
      bobmods.lib.resource.add_result(resource_name, {
        name = item_name,
        amount = 1,
        independent_probability = probability,
      })
    end
  end

  if (not bobmods.ores.gems.enabled) or not data.raw.resource["infinite-gem-ore"] then
    -- Do nothing
  elseif bobmods.ores.settings.UnsortedGemOre == true then
    add_bonus("infinite-gem-ore", "bob-gem-ore")
  else
    local sorted = {
      { name = "bob-diamond-ore", probability = bobmods.gems.DiamondRatio },
      { name = "bob-emerald-ore", probability = bobmods.gems.EmeraldRatio },
      { name = "bob-amethyst-ore", probability = bobmods.gems.AmethystRatio },
      { name = "bob-ruby-ore", probability = bobmods.gems.RubyRatio },
      { name = "bob-sapphire-ore", probability = bobmods.gems.SapphireRatio },
      { name = "bob-topaz-ore", probability = bobmods.gems.TopazRatio },
    }
    local can_sort = true
    for _, gem in ipairs(sorted) do
      if not bobmods.lib.item.get_type(gem.name) then can_sort = false end
    end
    if can_sort then
      for _, gem in ipairs(sorted) do add_bonus("infinite-gem-ore", gem.name, gem.probability) end
      local results = data.raw.resource["infinite-gem-ore"].minable.results
      local present = {}
      for _, result in ipairs(results) do present[result.name] = true end
      for _, gem in ipairs(sorted) do if not present[gem.name] then can_sort = false end end
      if can_sort then bobmods.lib.resource.remove_result("infinite-gem-ore", "bob-gem-ore") end
    end
  end

  if bobmods.ores.settings.GemsFromOtherOres == true then
    local probability = bobmods.ores.settings.GemProbability
    add_bonus("infinite-coal", "bob-diamond-ore", probability * bobmods.gems.DiamondRatio)
    add_bonus("infinite-quartz", "bob-emerald-ore", probability * bobmods.gems.EmeraldRatio)
    add_bonus("infinite-quartz", "bob-amethyst-ore", probability * bobmods.gems.AmethystRatio)
    add_bonus("infinite-bauxite-ore", "bob-ruby-ore", probability * bobmods.gems.RubyRatio)
    add_bonus("infinite-bauxite-ore", "bob-sapphire-ore", probability * bobmods.gems.SapphireRatio)
    add_bonus("infinite-bauxite-ore", "bob-topaz-ore", probability * bobmods.gems.TopazRatio)
    angelsmods.functions.remove_resource("infinite-gem-ore")
  end

  if bobmods.ores.settings.LeadGivesNickel == true then
    add_bonus("infinite-lead-ore", "bob-nickel-ore", bobmods.ores.settings.LeadNickelRatio)
    if bobmods.ores.nickel.enabled == false then
      angelsmods.functions.remove_resource("infinite-nickel-ore")
    end
  end

  if bobmods.ores.settings.NickelGivesCobalt == true then
    if bobmods.ores.cobalt.enabled == false then
      angelsmods.functions.remove_resource("infinite-cobalt-ore")
    end
    if bobmods.ores.nickel.enabled then
      add_bonus("infinite-nickel-ore", "bob-cobalt-ore", bobmods.ores.settings.NickelCobaltRatio)
    elseif bobmods.ores.settings.LeadGivesNickel == true then
      add_bonus("infinite-lead-ore", "bob-cobalt-ore",
        bobmods.ores.settings.LeadNickelRatio * bobmods.ores.settings.NickelCobaltRatio)
    end
  end
end
