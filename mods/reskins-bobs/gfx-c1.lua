-- Paranoidal handles these sheets in the late pack pass instead.
local split = require("__reskins-library__.internal.split-sheets")
-- Horizontal engines and centrifuges have already split during data.
local vertical = "__reskins-bobs__/graphics/entity/power/steam-engine/steam-engine-V-baked.png"
local sheets = require("__reskins-bobs__/machine-sheets")
split({ [vertical] = sheets[vertical] })
