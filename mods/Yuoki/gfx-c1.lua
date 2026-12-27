-- Frame width, height, count, columns; motion x, y, width, height.
local sheets = {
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
}
-- Outside Paranoidal only. Preserve copied variants and still previews.
local seen = {}
local function split(t)
    if type(t) ~= "table" or seen[t] then return end
    seen[t] = true
    local spec = sheets[t.filename]
    if not spec then
        for _, child in pairs(t) do if type(child) == "table" then split(child) end end
        return
    end
    local w, h, count, columns, x, y, cw, ch = table.unpack(spec)
    local stem = t.filename:sub(1, -5) .. "-gfx-"
    if (t.frame_count or 1) == 1 then t.filename = stem .. "reference.png"; return end
    assert(t.width == w and t.height == h and t.frame_count == count and t.line_length == columns, t.filename)
    local base, motion = table.deepcopy(t), table.deepcopy(t)
    local shift, k = t.shift or {0, 0}, (t.scale or 1) / 32
    base.filename, base.frame_count, base.line_length = stem .. "static.png", 1, 1
    base.repeat_count, base.frame_sequence = (t.frame_sequence and #t.frame_sequence or count) * (t.repeat_count or 1), nil
    motion.filename, motion.width, motion.height = stem .. "animation.png", cw, ch
    motion.shift = {(shift.x or shift[1]) + (x + (cw-w)/2)*k, (shift.y or shift[2]) + (y + (ch-h)/2)*k}
    for key in pairs(t) do t[key] = nil end
    t.layers = {base, motion}
end
for _, kind in ipairs({"assembling-machine", "generator", "furnace", "sprite", "spider-unit"}) do split(data.raw[kind]) end
