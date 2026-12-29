-- Frame width, height, count, columns; motion x, y, width, height.
local sheets = {
    ["__Bio_Industries_2__/graphics/entities/bio_cokery/cokery_anim.png"] = {256, 256, 16, 8, 49, 26, 148, 158},
    ["__Yuoki__/engines/graphics/entity/cage/cage_v14.png"] = {192, 192, 36, 9, 37, 62, 98, 78},
    ["__Yuoki__/engines/graphics/entity/can-s.png"] = {128, 128, 16, 4, 24, 29, 68, 97},
    ["__Yuoki__/engines/graphics/entity/emotor-m_ns.png"] = {256, 256, 4, 2, 69, 93, 10, 22},
    ["__Yuoki__/engines/graphics/entity/energy2/ah-a.png"] = {130, 128, 24, 12, 6, 1, 65, 77},
    ["__Yuoki__/engines/graphics/entity/energy2/gms_sheet.png"] = {256, 256, 16, 4, 16, 29, 130, 213},
    ["__Yuoki__/engines/graphics/entity/energy2/sfe-nord.png"] = {112, 128, 12, 12, 5, 0, 91, 118},
    ["__Yuoki__/engines/graphics/entity/energy2/turbine_n.png"] = {256, 256, 16, 4, 149, 146, 24, 16},
    ["__Yuoki__/engines/graphics/entity/farm-sheet-ns.png"] = {192, 192, 16, 4, 4, 5, 156, 134},
    ["__Yuoki__/engines/graphics/entity/mfheater_ns.png"] = {512, 512, 4, 4, 192, 191, 14, 36},
    ["__Yuoki__/engines/graphics/entity/pool_sn_sheet.png"] = {384, 384, 9, 3, 54, 109, 222, 169},
    ["__Yuoki__/engines/graphics/entity/refrig_v2_sheet.png"] = {256, 256, 25, 5, 22, 33, 159, 136},
    ["__Yuoki__/engines/graphics/entity/science_gen.png"] = {128, 128, 16, 16, 40, 4, 24, 103},
    ["__Yuoki__/engines/graphics/entity/turbine_70_sheet.png"] = {288, 288, 6, 6, 43, 19, 138, 177},
    ["__Yuoki__/graphics/entity/composer_sheet.png"] = {320, 320, 25, 5, 42, 62, 174, 224},
    ["__Yuoki__/graphics/entity/energy-t2/beg-vac.png"] = {160, 120, 18, 9, 21, 22, 117, 57},
    ["__Yuoki__/graphics/entity/energy-t2/heg-va.png"] = {224, 146, 18, 9, 37, 32, 163, 83},
    ["__Yuoki__/graphics/entity/energy-t2/meg_219_ew_sheet.png"] = {192, 192, 16, 4, 53, 14, 58, 100},
    ["__Yuoki__/graphics/entity/energy-t2/meg_219_ns_sheet.png"] = {192, 192, 16, 4, 41, 53, 81, 82},
    ["__Yuoki__/graphics/entity/energy-t2/seg-va-s.png"] = {112, 96, 18, 18, 12, 30, 61, 32},
    ["__Yuoki__/graphics/entity/energy-t2/ss800v_sheet.png"] = {256, 256, 16, 4, 50, 44, 95, 151},
    ["__Yuoki__/graphics/entity/fuel_mixer_sheet.png"] = {256, 256, 16, 4, 45, 12, 101, 155},
    ["__Yuoki__/graphics/entity/maintance_sheet.png"] = {128, 128, 16, 4, 7, 8, 84, 119},
    ["__Yuoki__/graphics/entity/mc_digger_sheet.png"] = {256, 256, 16, 4, 25, 53, 171, 147},
    ["__Yuoki__/graphics/entity/npress_sheet.png"] = {256, 256, 36, 6, 27, 60, 104, 120},
    ["__Yuoki__/graphics/entity/rens_av.png"] = {96, 128, 18, 18, 14, 28, 69, 37},
    ["__Yuoki__/graphics/entity/std_digger_sheet.png"] = {256, 256, 16, 4, 24, 56, 173, 122},
    ["__Yuoki__/graphics/entity/thanks-sheet.png"] = {192, 192, 12, 6, 45, 24, 99, 106},
    ["__Yuoki__/graphics/entity/washer_mc_ns_sheet.png"] = {256, 256, 16, 4, 81, 69, 95, 104},
    ["__Yuoki__/graphics/entity/water_mixer_sheet.png"] = {256, 256, 16, 4, 41, 29, 112, 215},
    ["__aai-industry__/graphics/entity/burner-assembling-machine/burner-assembling-machine.png"] = {214, 226, 32, 8, 41, 1, 89, 123},
    ["__carbon-capture2__/graphics/entity/air-filter-machine-1.png"] = {99, 112, 8, 4, 23, 8, 55, 39},
    ["__carbon-capture2__/graphics/entity/air-filter-machine-2.png"] = {99, 112, 8, 4, 23, 8, 55, 39},
    ["__paranoidal-clowns__/graphics/entity/sluicer.png"] = {160, 160, 30, 6, 39, 67, 50, 35},
    -- This sheet is specific to the pack; standalone Reskins uses another casting animation.
    ["__reskins-angels__/graphics/entity/smelting/casting-machine/casting-machine-animation-baked.png"] = {206, 244, 49, 7, 34, 1, 150, 177},
    ["__zzzparanoidal-start-bnl__/graphics/entity/crash-site-assembling-machine/hr-crash-site-assembling-machine-1-repaired.png"] = {282, 182, 20, 5, 140, 0, 134, 75},
    ["__zzzparanoidal__/graphics/entity/dew-point-aggregator/dpa.png"] = {207, 199, 8, 4, 33, 5, 121, 89},
    ["__zzzparanoidal__/graphics/train/electric/av2_sheet.png"] = {256, 256, 36, 6, 28, 42, 138, 169},
}
local angel = require("__angelsrefininggraphics__/machine-sheets")
local miles = require("__MilesBobsExpansion2__/machine-sheets")
for _, group in ipairs({angel.bioprocessing, angel.thermal, miles}) do
    for filename, spec in pairs(group) do sheets[filename] = spec end
end
return sheets
