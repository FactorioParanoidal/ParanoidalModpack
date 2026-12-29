-- Only loaded by the optional Shiny integration. The pack's later Reskins pass owns its final look.
local graphics = "__angelsextended-remelting-fixed__/graphics/"
local function sheet(filename)
    return {
        filename = graphics .. "entity/alloy-mixer/" .. filename .. ".png",
        width = 224, height = 256, line_length = 6, frame_count = 36,
        shift = {0, -0.5}, animation_speed = 0.5,
    }
end

for tier, mixer in ipairs(require("prototypes.mixer-tiers")) do
    local name = mixer.name
    local machine = data.raw["assembling-machine"][name]
    if machine then
        local icons = {
            {icon = graphics .. "icons/alloy-mixer-gfx-" .. tier .. ".png", icon_size = 64},
            {icon = "__ShinyAngelGFX__/graphics/icons/num-" .. tier .. ".png"},
        }
        data.raw.item[name].icons = table.deepcopy(icons)
        machine.icons = icons
        machine.graphics_set = {animation = {layers = {sheet("alloy-mixer"), sheet("alloy-mixer-gfx-" .. tier)}}}
        -- Keep the constructor's three inputs and one output. Only the covers belong to this skin.
        if pipecoverspictures2 then
            for _, box in ipairs(machine.fluid_boxes) do box.pipe_covers = pipecoverspictures2() end
        end
    end
end
