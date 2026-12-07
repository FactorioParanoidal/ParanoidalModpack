-- Pack artwork when present, vanilla smoke when this fork runs on its own.
-- No dependency on zzzparanoidal: moving Rampant after it changes unrelated prototypes.
local pack = mods["zzzparanoidal"] ~= nil

return function(scale)
    return {
        filename = pack and "__zzzparanoidal__/graphics/entity/cloud/cloud-45-frames.png"
            or "__base__/graphics/entity/smoke/smoke.png",
        flags = { "always-compressed" },
        priority = "low",
        width = pack and 256 or 152,
        height = pack and 256 or 120,
        frame_count = pack and 45 or 60,
        animation_speed = 0.5,
        line_length = pack and 7 or 5,
        scale = scale,
    }
end
