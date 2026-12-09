local default_masks = require("collision-mask-defaults")
local BioInd = require('common')('Bio_Industries_2')

--[[

Big thanks to OwnlyMe and his "Robot Tree Farm" code!
https://mods.factorio.com/mod/robot_tree_farm
License:  CC BY-SA 4.0

]]

-- Don't create prototypes for trees in this table!
local ignore_trees = BioInd.get_tree_ignore_list()
BioInd.show("Ignoring these trees", ignore_trees)

local COLLISION_BOX = {{-0.1, -0.1}, {0.1, 0.1}}
local TREE_LEVELS = 4
local extend = {}
local wooden, branch, leaf

for i = 1, TREE_LEVELS do
  wooden = table.deepcopy(data.raw["optimized-particle"]["wooden-particle"])
  wooden.name = "bio-" .. wooden.name .. "-" .. i
  for _, pic in pairs(wooden.pictures) do
    pic.scale = (pic.scale or 1)/TREE_LEVELS*i
  end
  for _, pic in pairs(wooden.shadows) do
    pic.scale = (pic.scale or 1)/TREE_LEVELS*i
  end

  branch = table.deepcopy(data.raw["optimized-particle"]["branch-particle"])
  branch.name = "bio-" .. branch.name .. "-" .. i
  for _, pic in pairs(branch.pictures) do
    pic.scale = (pic.scale or 1)/TREE_LEVELS*i
  end
  for _, pic in pairs(branch.shadows) do
    pic.scale = (pic.scale or 1)/TREE_LEVELS*i
  end

  leaf = table.deepcopy(data.raw["optimized-particle"]["leaf-particle"])
  leaf.name = "bio-" .. leaf.name .. "-" .. i
  for _, pic in pairs(leaf.pictures) do
    pic.scale = (pic.scale or 1)/TREE_LEVELS*math.max(2, i)
  end
  for _, pic in pairs(leaf.shadows) do
    pic.scale = (pic.scale or 1)/TREE_LEVELS*math.max(2, i)
  end

  data:extend({wooden, branch, leaf})
end


local tree
local stage_stumps = {} -- keyed by source corpse, then by growth stage, within this data pass
for id, prototype in pairs(data.raw.tree) do
  if prototype.variations and not ignore_trees[id] then
    for i = 1, TREE_LEVELS do
      tree = table.deepcopy(prototype)
      tree.name = "bio-tree-" .. tree.name .. "-" .. i
      if i < (TREE_LEVELS-1) then
        tree.localised_name = {"bi-misc.growing-tree"}
        tree.localised_description = {"bi-misc.growing-tree-desc"}
      else
        tree.localised_name = {"bi-misc.young-tree"}
        tree.localised_description = {"bi-misc.young-tree-desc"}
      end
      tree.max_health = math.floor(50 * i/TREE_LEVELS)
      tree.flags = {"placeable-neutral", "breaths-air"}
      tree.collision_mask = table.deepcopy(default_masks["tree"])
      tree.autoplace = nil
      tree.selection_box = {
        {-0.9/TREE_LEVELS * i, -2.2/TREE_LEVELS * i},
        {0.9/TREE_LEVELS * i, 0.6/TREE_LEVELS * i}
      }
      if BI.Settings.BI_Game_Tweaks_Small_Tree_Collisionbox then
        tree.collision_box = COLLISION_BOX
      end
      tree.minable.mining_particle = "bio-wooden-particle-" .. i
      -- The longer a tree has grown, the harder it is to mine
            tree.minable.mining_time = 0.25 * i

      -- Now the tree-level thingie starts to make sense: higher growing stages correspond
      -- to a higher probability of getting something when the tree is mined!

                                                                                                                    tree.minable.results = {
        {
          type = "item",
          name = (i < TREE_LEVELS) and "seedling" or "wood",
          independent_probability = i/TREE_LEVELS,
          amount = 1,
        }
      }
      -- minable.result will be ignored by Factorio if minable.results exists, but
      -- in data-final-fixes, we check for minable.result == "wood" before setting
      -- minable.results to yield a random number of wood. We therefore must remove
      -- tree.minable.result!
      tree.minable.result = nil

      for var_id, variation in pairs(tree.variations) do
          variation.trunk.scale = (variation.trunk.scale or 1) * i / TREE_LEVELS
          if variation.trunk.shift then
            variation.trunk.shift[1] = variation.trunk.shift[1]/TREE_LEVELS*i
            variation.trunk.shift[2] = variation.trunk.shift[2]/TREE_LEVELS*i
          end

          -- This doesn't make sense, the condition can never be true! Either more
          -- than 4 levels have been used originally, or it should be compared to just
          -- TREE_LEVELS, not TREE_LEVELS/10 (i.e. typo)
          -- EDIT: OwnlyMe's Robot Tree Farm has 20 grow stages per default (min 3, max 200),
          -- so we should use a limit of i<=2.)
                    local max = 2
          if i <= max then
            variation.trunk.layers = {{
              filename = "__Bio_Industries_2__/graphics/icons/Seedling_a.png",
              priority = "extra-high",
              width = 64,
              height = 64,
              scale = 0.5,
              frame_count = 1,
              tint= {
                                                                                r = 0.7-0.5*i/max,
                g = 0.7-0.5*i/max,
                b = 0.7-0.5*i/max,
                a = 0.7-0.5*i/max
              }
            }}
            variation.trunk.frame_count = 1
          end

          variation.leaves.scale = (variation.leaves.scale or 1) * i / TREE_LEVELS
          if variation.leaves.shift then
            variation.leaves.shift[1] = (variation.leaves.shift[1] or 0)/TREE_LEVELS*i
            variation.leaves.shift[2] = (variation.leaves.shift[2] or 0)/TREE_LEVELS*i
          end

          variation.leaf_generation.scale = (variation.leaf_generation.scale or 1) * i / TREE_LEVELS
          variation.leaf_generation.offset_deviation = {{-0.5, -0.5}, {0.5, 0.5}}
          variation.leaf_generation.initial_height = 2/TREE_LEVELS*i
          variation.leaf_generation.initial_height_deviation = 1/TREE_LEVELS*i
          variation.leaf_generation.particle_name = "bio-leaf-particle-" .. i
          variation.branch_generation.scale = (variation.branch_generation.scale or 1) * i / TREE_LEVELS
          variation.branch_generation.offset_deviation = {
            {0.5*i/TREE_LEVELS, 0.5*i/TREE_LEVELS},
            {0.5*i/TREE_LEVELS, 0.5*i/TREE_LEVELS}
          }
          variation.branch_generation.initial_height = 2/TREE_LEVELS*i
          variation.branch_generation.initial_height_deviation = 2/TREE_LEVELS*i
          variation.branch_generation.particle_name = "bio-branch-particle-" .. i
          variation.shadow.scale = (variation.shadow.scale or 1) * i / TREE_LEVELS

          if variation.shadow.shift then
            variation.shadow.shift[1] = (variation.shadow.shift[1] or 0)/TREE_LEVELS*i
            variation.shadow.shift[2] = (variation.shadow.shift[2] or 0)/TREE_LEVELS*i
          end
      end


      local source = data.raw.corpse[tree.remains_when_mined]
      if source then
        local stages = stage_stumps[source]
        if not stages then stages = {}; stage_stumps[source] = stages end
        local name = "bio-tree-" .. source.name .. "-" .. i
        tree.remains_when_mined = name
        tree.corpse = name
        table.insert(extend, tree)
        if not stages[i] then
          local stump = table.deepcopy(source)
          stump.name = name
          stump.time_before_removed = 60 * 5
          for _, variation in pairs(stump.animation) do
            variation.scale = (variation.scale or 1) * i / TREE_LEVELS
            variation.shift[1] = variation.shift[1]/TREE_LEVELS*i
            variation.shift[2] = variation.shift[2]/TREE_LEVELS*i
          end
          table.insert(extend, stump)
          stages[i] = true
        end
      end
    end
  end
end

data:extend(extend)

