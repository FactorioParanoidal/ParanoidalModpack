-- Shared by data and control. Power is specified in kW per undamaged normal-quality
-- generator (one kW per hit point); reserve is in joules, not joules per tick.
local model = {
    names = {'RITEG-1', 'RITEG-cyan', 'RITEG-breeder'},
    casing = 'used-up-RITEG-1', heater = 'RITEG-heater',
    threshold = '__RITEG__autodeconstruct-health-threshold',
    units = {
        ['RITEG-1'] = {energy = 40e9, health = 600, output = 1500, buffer = 25,
            technology = 'nuclear-power', fuel = 'uranium-fuel-cell', spent = 'depleted-uranium-fuel-cell', cells = 5, shells = 1},
        ['RITEG-cyan'] = {energy = 200e9, health = 6000, output = 6000, buffer = 100,
            technology = 'plutonium-nuclear-power', fuel = 'MOX-fuel-cell', spent = 'depleted-MOX-fuel-cell', cells = 10, shells = 10},
        ['RITEG-breeder'] = {energy = 40e9, health = 600, output = 6000, buffer = 100,
            technology = 'plutonium-breeding', fuel = 'breeder-fuel-cell', spent = 'used-up-breeder-fuel-cell', cells = 10, shells = 10}
    }
}
function model.recharge(name) return name .. '-from-' .. model.casing end
return model
