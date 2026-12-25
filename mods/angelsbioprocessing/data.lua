--INITIALIZE
angelsmods = angelsmods or {}
angelsmods.bioprocessing = angelsmods.bioprocessing or {}
angelsmods.bioprocessing.number_tint = { r = 0.2, g = 1, b = 0.2, a = 1 }

--TRIGGER CHECKS
angelsmods.trigger = angelsmods.trigger or {}
--BIO TOKEN
angelsmods.trigger.lab_ignore_token = angelsmods.trigger.lab_ignore_token or {}
angelsmods.trigger.lab_ignore_token["bob-lab-alien"] = true
--ARTIFACTS
angelsmods.trigger.artifacts = angelsmods.trigger.artifacts or {}
local option = settings.startup["bobmods-enemies-enableartifacts"]
local enable_all = mods.bobenemies and option and option.value
local trigger = angelsmods.trigger
trigger.bio_pastes = trigger.bio_pastes or {}
trigger.bio_pastes.cellulose = true -- required for the petri dish
-- External mods may request a single colour even without Bob's Enemies.
for _, family in ipairs(require("prototypes.artifact-families")) do
  if enable_all then trigger.artifacts[family.color] = true end
  if trigger.artifacts[family.color] then trigger.bio_pastes[family.metal] = true end
end

--BIO ALTERNATIVES FOR PETRO
angelsmods.trigger.bio_rubber = angelsmods.trigger.bio_rubber or angelsmods.trigger.rubber or false
angelsmods.trigger.bio_resin = angelsmods.trigger.bio_resin or angelsmods.trigger.resin or false
angelsmods.trigger.bio_plastic = angelsmods.trigger.bio_plastic
  or (angelsmods.trigger.plastic and (angelsmods.trigger.bio_resin or angelsmods.trigger.bio_rubber))
  or false

-- A separate integration can request the paper chain without Bob Electronics.
angelsmods.trigger.paper = angelsmods.trigger.paper or mods.bobelectronics ~= nil
if angelsmods.trigger.paper then
  angelsmods.trigger.water_red_waste = true
  angelsmods.trigger.early_chemical_furnace = true
end

-- set triggers for other angel mods
require("prototypes.bio-processing-triggers")

--LOAD FUNCTIONS
require("prototypes.bio-processing-functions")

--LOAD PROTOTYPES
require("prototypes.bio-processing-category")

require("prototypes.buildings.algae-farm")
require("prototypes.buildings.crop-farm")
require("prototypes.buildings.composter")
require("prototypes.buildings.seed-extractor")
require("prototypes.buildings.bio-press")
require("prototypes.buildings.bio-processor")
require("prototypes.buildings.nutrient-extractor")
require("prototypes.buildings.arboretum")
require("prototypes.buildings.refugium")
require("prototypes.buildings.hatchery")
require("prototypes.buildings.butchery")
require("prototypes.buildings.gardens")
require("prototypes.buildings.trees")
require("prototypes.buildings.bio-tile")
require("prototypes.buildings.puffer-nest")
require("prototypes.buildings.alien-fish")

require("prototypes.items.bio-processing-algae")
require("prototypes.items.bio-processing-wood-paper")
require("prototypes.items.bio-processing-alien")
require("prototypes.items.bio-processing-alien-crystal")
require("prototypes.items.bio-processing-artifacts")
require("prototypes.items.bio-processing-paste")
require("prototypes.items.crop-farming-vegetables")
require("prototypes.items.crop-farming-processing")
require("prototypes.items.bio-refugium")
require("prototypes.items.bio-refugium-fish")
require("prototypes.items.bio-refugium-puffer")
require("prototypes.items.bio-refugium-biter")
require("prototypes.items.bio-module")

require("prototypes.recipes.bio-processing-algae")
require("prototypes.recipes.bio-processing-wood")
require("prototypes.recipes.bio-processing-paper")
require("prototypes.recipes.bio-processing-alien")
require("prototypes.recipes.bio-processing-alien-crystal")
require("prototypes.recipes.bio-processing-artifacts")
require("prototypes.recipes.bio-processing-entity")
require("prototypes.recipes.bio-processing-paste")
require("prototypes.recipes.crop-farming-gardens")
require("prototypes.recipes.crop-farming-vegetables")
require("prototypes.recipes.crop-farming-processing-vegetables")
require("prototypes.recipes.crop-farming-processing-nutrients")
require("prototypes.recipes.crop-farming-processing-vegetable-oil")
require("prototypes.recipes.crop-farming-processing-fermentation")
require("prototypes.recipes.bio-refugium-fish")
require("prototypes.recipes.bio-refugium-puffer")
require("prototypes.recipes.bio-refugium-biter")
require("prototypes.recipes.bio-module")

require("prototypes.technology.bio-processing-algae")
require("prototypes.technology.bio-processing-wood-paper")
require("prototypes.technology.bio-processing-alien")
require("prototypes.technology.crop-farming")
require("prototypes.technology.bio-refugium")
require("prototypes.technology.bio-module")
