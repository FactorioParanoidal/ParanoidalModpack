-- Shared by the Warehousing item, recipe, entity and technology generators. Keep the
-- table read-only: every prototype owns its own ingredients, effects and graphics.
local legacy = settings.startup['Warehousing-sixteen-mode'].value
local catalogue = {
    families = {
        {name = 'warehouse', order = 'b', slots = legacy and 800 or 1800, storage = 2000,
            steel = 150, bricks = 40, chests = 40, circuits = 25, concrete = 40},
        {name = 'storehouse', order = 'a', slots = legacy and 150 or 450, storage = legacy and 300 or 500,
            steel = 40, bricks = 10, chests = 10, circuits = 10, concrete = 15}
    },
    -- Registration order and menu order are intentionally different for buffer/requester.
    modes = {
        {name = 'basic', tier = 0},
        {name = 'passive-provider', tier = 1, order = 'c', entity_order = 2},
        {name = 'storage', tier = 1, order = 'c', entity_order = 3, storage = true, request_slots = 1},
        {name = 'active-provider', tier = 2, order = 'c', entity_order = 1},
        {name = 'requester', tier = 2, order = 'e', entity_order = 5, trash = 20},
        {name = 'buffer', tier = 2, order = 'd', entity_order = 4, trash = 20}
    }
}
for _, family in ipairs(catalogue.families) do catalogue[family.name] = family end
catalogue.logistic_entities = {}
for _, mode in ipairs(catalogue.modes) do
    if mode.entity_order then catalogue.logistic_entities[mode.entity_order] = mode end
end
return catalogue
