if not settings.startup["bobmods-power-steam"].value then return end

local pipes = require("prototypes.heat-series")
local steam = require("prototypes.steam-series")
local base = data.raw.boiler[steam.exchangers[1]]
local health = {400, 500, 500, 600}
local power = {"7.2MW", "10.8MW", "14.4MW", "18MW"}
base.fast_replaceable_group = "boiler"
base.energy_source = table.deepcopy(base.energy_source)
base.max_health, base.energy_consumption = health[1], power[1]
base.target_temperature = steam.temperatures[2]
base.energy_source.min_working_temperature = base.target_temperature
-- Width, height and pixel shift of the extra pipe under the upper structure.
local geometry = {
  north = {269, 221, -1.25, 5.25}, east = {211, 301, -1.75, 1.25},
  south = {260, 201, 4, 10.75}, west = {196, 273, 1.5, 7.75},
}
local function decorate(entity, tier)
  local directory = "__bobpower__/graphics/heat-pipe-" .. tier .. "/heatex-"
  local covers = entity.energy_source.pipe_covers
  for _, direction in ipairs({"north", "east", "south", "west"}) do
    local cover = covers and covers[direction]
    if cover and cover.filename then cover.filename = directory .. "endings.png" end
    local picture = entity.pictures and entity.pictures[direction]
    local structure = picture and picture.structure
    if structure and structure.layers and structure.layers[1] then
      -- Some skins reuse a direction table. Own the direction before adding
      -- its layer, not just the array shared by the four orientations.
      picture = table.deepcopy(picture)
      entity.pictures[direction] = picture
      local size = geometry[direction]
      table.insert(picture.structure.layers, 2, {
        filename = directory .. direction .. "-pipe.png", width = size[1], height = size[2],
        priority = "extra-high", scale = 0.5, shift = util.by_pixel(size[3], size[4]),
      })
    end
  end
end

-- A tier II exchanger uses tier II heat pipes but produces grade III steam.
steam.machines(base, steam.exchangers, 1, function(entity, tier)
  entity.icon = "__base__/graphics/icons/heat-boiler.png"
  entity.localised_description = {"entity-description.heat-exchanger"}
  entity.max_health, entity.energy_consumption = health[tier], power[tier]
  entity.energy_source.max_temperature = pipes[tier].max
  entity.energy_source.min_working_temperature = entity.target_temperature
  decorate(entity, tier)
end)
