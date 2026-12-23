Sick of having to put dozens of modules in your drills, assemblers, etc. by hand?

Configure ModuleInserter with a setup for machines, mark the area and watch your Pocketbots do the hard work

Click the buttons(grey squares) to set what module should go into which entity. To remove entities/modules simply right click.
To clear modules from entities only set the entity without modules.
Craft the module inserter item (it's where blueprints/deconstruction planner are), mark the area where your machines are and watch your bots.

Requests are written to entity ghosts or to item request proxies on existing machines. The planner does not move modules directly. Construction robots need access to the machine and the requested items. Alt-selection cancels module orders without removing installed modules. Reverse selection also requests removal of installed modules.

The first matching preset row wins. A slot-count condition uses the actual capacity at the machine’s quality. Normal recipe quality is a wildcard. Leave unwanted module slots blank to request removal. An alternative set is considered only when the preceding set is incompatible with the machine or recipe.

For blueprint import, select a single blueprint or a page of a book. Different layouts for otherwise indistinguishable machines cannot be expressed as separate preset rules. Import them separately. A remote query with only a prototype name uses its maximum supported slot count; pass the entity or ghost for an exact count.


(Original mod: https://mods.factorio.com/mod/ModuleInserter by Choumiko)