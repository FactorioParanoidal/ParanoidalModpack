require('init')
require('control_init')

require('scripts.event_handlers.merge_chest')
require('scripts.event_handlers.rotate_blueprint')
require('scripts.event_handlers.split_chest')
require('scripts.event_handlers.top_button')

commands.add_command('wide-chests-recover', {'wide-chest-recovery.help'}, require('scripts.contents').recover)

-- Keep custody of undelivered stacks with the successor force, not a recycled
-- force index. A merger does not authorize another spill or deletion attempt.
script.on_event(defines.events.on_forces_merging, function(event)
    for _, held in ipairs(storage.wide_chest_recovery or {}) do
        if held.force == event.source then held.force = event.destination end
    end
end)
