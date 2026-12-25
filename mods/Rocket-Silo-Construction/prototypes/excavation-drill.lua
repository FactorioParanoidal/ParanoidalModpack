-- The excavation fleet is a fixed charge, independent of the material multiplier.
local items = data.raw.item
local area = settings.startup['bobmods-mining-areadrills']
local name = mods.SeaBlock and items['thermal-extractor'] and 'thermal-extractor'
    or (not area or area.value) and items['bob-area-mining-drill-3'] and 'bob-area-mining-drill-3'
    or 'electric-mining-drill'
assert(items[name], 'Rocket-Silo-Construction: no excavation drill available')
return function() return {type = 'item', name = name, amount = 100} end
