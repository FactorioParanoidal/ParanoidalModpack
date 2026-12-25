# Factory Search

Have you ever asked yourself any of these questions?

"Where are the repair packs being made?"

"How many green circuit machines do I have?"

"Which planet did I build my iron smelters on?"

If so, then Factory Search might be the mod for you!

Similar to [BeastFinder](https://mods.factorio.com/mod/BeastFinder) and [Where is it Made?](https://mods.factorio.com/mod/WhereIsItMade). This mod was made to provide an easy-to-use and clean-looking interface that can perform cross-surface searches and immediate viewing of search results in the map view (and across planets with Space Exploration).

-----
## Doesn't 2.0 have built-in search?

Factorio 2.0 has some brilliant built-in search functionality ([Product, Tag, and Train stop search](https://factorio.com/blog/post/fff-400), [Resource search](https://factorio.com/blog/post/fff-426)). However, you might still want to use Factory Search for the other search modes that vanilla can't do, such as searching for items in storage, modules in machines, requests for an item, or signals. Factory Search is also useful for searching across all planets at once, whereas built-in search only searches your current planet.

-----
## Features

- Press `Shift + F` to open search interface (can be changed in Settings > Controls)
- Pick any combination of the following search modes
    - Ingredient: Search for machines that consume this item (either as  ingredient or fuel)
    - Product: Search for machines that produce this item or fluid. A recipe search uses its selected item quality (not a forecast of chance upgrades or individual product overrides). Fluids have no quality. Idle furnaces use their previous recipe.
    - Storage: Search for containers that contain this item or fluid
    - Logistics: Search for logistics entities that are transporting this item
    - Module: Search for machines that are using this module
    - Entity: Search for built entities of this item, including resource patches
    - Ground: Locate dropped stacks and see their item count separately from stock in storage and transit.
    - Request: Find logistic requests and item requests for specific slots. Totals are item quantities, not a count of requesters.
    - Signal: Search device settings and readings for this signal. A constant combinator matches a nonzero filter in an active section; this does not measure its net output. Pipes and tanks distinguish local contents, segment contents and the configured temperature output. Drill readings are associated with the products of the resources in the reading area.
    - Tag: Search for tags on the map that have this icon
- Factory Search will present a list of machines matching the selected search modes, grouped by name and proximity
- Search the current surface or combine eligible surfaces. Blueprint Sandboxes labs are excluded from the combined search; select only the current surface to search inside a lab.
- Each category shows up to 80 groups per page. Browse and sort completed surfaces while background search continues. Changing the sort order brings the selected group back into view without repeating the search.
- Left-click a result to open remote view. Right-click to highlight it without moving the camera. Clearing or deleting a surface removes its results and highlights, not those on other surfaces.
- `Alt + Shift + Click` on any game object (e.g. built entity, inventory item, recipe) to open the search interface with that item selected
- In multiplayer, ready searches take turns. On large maps a whole-surface search can temporarily freeze the game.
    - Background search can be enabled to search in the background instead of freezing the game (enabled by default in multiplayer)

Check out Xterminator's mod spotlight [here](https://youtu.be/_60XPAT3uas) (though this version is from 1.1 and quite old).

-----
## Future Updates?

- More streamlined item selection workflow
- Integration with [Recipe Book](https://mods.factorio.com/mod/RecipeBook) and [Quick Item Search](https://mods.factorio.com/mod/QuickItemSearch)
- Better support for PvP so that corpses and ground items aren't shown in hidden chunks
- 'Expanded' view, with inline cameras like the train overview GUI (not for many months…)

-----
## Translation

You can help by translating this mod into your language using [CrowdIn](https://crowdin.com/project/factorio-mods-localization). Any translations made will automatically be included in the next release.

-----
Thank you to:

- [raiguard](https://mods.factorio.com/user/raiguard) for [flib](https://mods.factorio.com/mod/flib) (GUI library), [Quick Item Search](https://mods.factorio.com/mod/QuickItemSearch) (provided initial framework), and [Better Alert Arrows](https://mods.factorio.com/mod/BetterAlertArrows) (arrow sprite)
- [Atria](https://mods.factorio.com/user/Atria) for [various contributions](https://github.com/tburrows13/FactorySearch/issues?q=is%3Apr%20author%3AAtria1234)
- [justarandomgeek](https://mods.factorio.com/user/justarandomgeek) for the excellent [mod debugger](https://github.com/justarandomgeek/vscode-factoriomod-debug)
- [Earendel](https://mods.factorio.com/user/Earendel) for the character corpse icon
