if mods["zzzparanoidal"] then return end
-- Frame width, height, count, columns; motion x, y, width, height.
local sheets = {
    ["__carbon-capture2__/graphics/entity/air-filter-machine-2.png"] = {99, 112, 8, 4, 23, 8, 55, 39},
    ["__carbon-capture2__/graphics/entity/air-filter-machine-1.png"] = {99, 112, 8, 4, 23, 8, 55, 39},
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
