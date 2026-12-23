--UPDATE BUILDING RECIPES
require("prototypes.recipes.bio-processing-entity-angels")
--UPDATE BIO PRODUCT RECIPES
require("prototypes.overrides.bio-processing-override-artifacts")
require("prototypes.overrides.bio-processing-override-arboretum")
require("prototypes.overrides.bio-processing-override-paste")
-- UPDATE OTHER STUFF
require("prototypes.overrides.bio-processing-override-angel")

-- body
local OV = angelsmods.functions.OV
local lab_ignore = angelsmods.trigger.lab_ignore_token

--OVERRIDE FOR BASE
require("prototypes.overrides.bio-processing-override-base-game")

--REFINING

--MOVE UNLOCKS
OV.remove_unlock("angels-water-treatment", "angels-water-mineralized")
OV.add_unlock("angels-sodium-processing-2", "angels-algae-brown-burning-wash")
OV.add_prereq("angels-sodium-processing-2", "angels-bio-processing-green")

--UPDATE LABS INPUT
local function add_token(lab)
  local inputs = lab.inputs
  if not inputs or inputs["angels-token-bio"] then return end
  for _, name in ipairs(inputs) do if name == "angels-token-bio" then return end end
  -- Some labs inherit one array, including labs excluded from bio research.
  local own = {}
  for i, name in ipairs(inputs) do own[i] = name end
  own[#own + 1] = "angels-token-bio"
  lab.inputs = own
end
for name, lab in pairs(data.raw.lab) do
  if not lab_ignore[name] then add_token(lab) end
end

--CONDITIONAL
if angelsmods.trigger.smelting_products["glass"].plate then
  OV.patch_recipes({
    {
      name = "angels-petri-dish",
      ingredients = {
        { "!!" },
        { type = "item", name = data.raw.item["bob-glass"] and "bob-glass" or "angels-plate-glass", amount = 1 },
      },
    },
  })
  OV.remove_prereq("angels-bio-processing-alien-2", "plastics")
end

--ADD TILE RESTRICTION FOR ALIEN BIOMES
if data.raw.tile["frozen-snow-0"] and alien_biomes and alien_biomes.list_tiles and alien_biomes.exclude_tags and alien_biomes.all_tiles then
  local tiles = alien_biomes.list_tiles(alien_biomes.exclude_tags(alien_biomes.all_tiles(), { "frozen", "volcanic" }))
  for _, region in ipairs({"temperate", "desert", "swamp"}) do
    for _, kind in ipairs({"garden", "tree"}) do
      local tree = data.raw.tree["angels-" .. region .. "-" .. kind]
      if tree and tree.autoplace then
        local placement = {}
        for key, value in pairs(tree.autoplace) do placement[key] = value end
        placement.tile_restriction = table.deepcopy(tiles)
        tree.autoplace = placement
      end
    end
  end
end

--OTHER BOB OVERRIDES
require("prototypes.overrides.bio-processing-override-bob")
require("prototypes.overrides.bio-processing-override-bobmodules")
require("prototypes.overrides.bio-processing-override-bobgreenhouse")

--BUILDING PREREQUISITES
require("prototypes.overrides.bio-processing-override-prerequisites")

--BIO PRODUCTIVITY
require("prototypes.overrides.bio-processing-override-bio-productivity")

OV.execute()

-- RECYCLING
require("prototypes.overrides.recycling")
