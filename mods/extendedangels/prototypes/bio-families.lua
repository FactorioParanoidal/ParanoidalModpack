-- IDs only: data copies the original donor, updates charges the preceding
-- tier, and final fixes must still check which first-tier item actually exists.
local bio = { families = {} }
local function family(stem, options)
  local names = options or {}
  names.donor = names.donor or 1
  names[1] = names.numbered and stem .. "-1" or stem
  for tier = 2, names.last or 3 do names[tier] = stem .. "-" .. tier end
  bio.families[#bio.families + 1] = names
  return names
end

-- Donor numbering and original recipe-order cleanup use this order. The
-- building recipes and Industries corrections each have their own order.
bio.algae = family("angels-algae-farm", { donor = 4, last = 5 })
bio.arboretum = family("angels-bio-arboretum", { numbered = true })
bio.temperate_generator = family("angels-bio-generator-temperate", { numbered = true })
bio.swamp_generator = family("angels-bio-generator-swamp", { numbered = true })
bio.desert_generator = family("angels-bio-generator-desert", { numbered = true })
bio.press = family("angels-bio-press", { first_order = "d[bio-press]-a[mk1]" })
bio.processor = family("angels-bio-processor")
bio.butchery = family("angels-bio-butchery", { type = "furnace" })
bio.composter = family("angels-composter", { type = "furnace" })
bio.crop = family("angels-crop-farm")
bio.temperate = family("angels-temperate-farm")
bio.swamp = family("angels-swamp-farm")
bio.desert = family("angels-desert-farm")
bio.hatchery = family("angels-bio-hatchery", { type = "furnace" })
bio.nutrient = family("angels-nutrient-extractor", { first_order = "d[nutrient-extractor]-a[mk1]" })
bio.fish = family("angels-bio-refugium-fish")
bio.puffer = family("angels-bio-refugium-puffer")
bio.biter = family("angels-bio-refugium-biter")
bio.seed = family("angels-seed-extractor")
return bio
