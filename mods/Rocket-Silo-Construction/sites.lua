-- Shared names only. Do not retain data.raw, game or startup settings here.
local main = {
    suffix = '', final = 'rocket-silo', class = 'rocket-silo', technology = 'rocket-silo',
    kit = 'rsc-excavation-site', recipe = 'rsc-excavation-site', icon = 'rocket_silo_construction',
}
local cargo = {
    suffix = '-serlp', final = 'se-rocket-launch-pad', class = 'container', technology = 'se-rocket-launch-pad',
    kit = 'rsc-excavation-site-serlp', recipe = 'rsc-serlp-excavation-site', icon = 'se-rocket-launch-pad',
    setting = 'rsc-st-enable-se-cargo-silo',
}
local probe = {
    suffix = '-sesprs', final = 'se-space-probe-rocket-silo', class = 'rocket-silo', technology = 'se-space-probe',
    kit = 'rsc-excavation-site-sesprs', recipe = 'rsc-sesprs-excavation-site', icon = 'se-space-probe-rocket-silo',
    setting = 'rsc-st-enable-se-probe-silo',
}
-- Nuclear loads after RSC and owns its prototypes and unlock. Its existing
-- item and recipe now supply stage one, not a second, directly placeable host.
local helion = {
    suffix = '-helion', final = 'pnuc-helion', class = 'reactor', technology = 'angels-fusion-power-1',
    kit = 'pnuc-helion', recipe = 'pnuc-helion',
}
local M = {main = main, cargo = cargo, probe = probe, helion = helion, all = {main, cargo, probe, helion}}
local machines, finals = {}, {}
for _, variant in ipairs(M.all) do
    finals[variant.final] = variant
    variant.machines, variant.recipes = {}, {}
    for stage = 1, 6 do
        local name = 'rsc-silo-stage' .. stage .. variant.suffix
        local custom = (variant == probe or variant == helion) and stage >= 5
        variant.machines[stage] = name
        variant.recipes[stage] = 'rsc-construction-stage' .. stage .. (custom and variant.suffix or '')
        machines[name] = {variant = variant, stage = stage}
    end
end

function M.lookup(name)
    local machine = machines[name]
    if machine then return machine.variant, machine.stage end
end

-- A third-party final building passed by create_site uses the standard stages.
function M.for_final(name)
    return finals[name] or main
end

function M.excavation(stage)
    return stage == 1 or stage == 3
end

return M
