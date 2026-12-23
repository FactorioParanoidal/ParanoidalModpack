-- IDs are public (blueprints, menu overrides and slot filters). Keep the original
-- recipe registration order, including the independent active/storage order keys.
local variants = {
    {id = 'mini-steel-chest', base = 'steel-chest', kind = 'container', order = 'a', tech = {'steel-processing'}},
    {mode = 'passive-provider', order = 'b', early = true},
    {mode = 'storage', order = 'd', early = true},
    {mode = 'active-provider', order = 'c'},
    {mode = 'buffer', order = 'e'},
    {mode = 'requester', order = 'f'}
}
for _, variant in ipairs(variants) do
    if variant.mode then
        variant.id = 'mini-logistic-chest-' .. variant.mode
        variant.base = variant.mode .. '-chest'
        variant.kind = 'logistic-container'
        variant.tech = variant.early and {'construction-robotics', 'logistic-robotics'} or {'logistic-system'}
    end
    variant.icon = '__osha_mini_containers__/graphics/icons/' .. variant.id .. '.png'
end
return variants
