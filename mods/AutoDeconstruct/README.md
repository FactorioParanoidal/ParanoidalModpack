# Auto Deconstruct
Mod for Factorio that marks drills that have no more resources to mine for deconstruction.

Automatically marks your mining drills for deconstruction when they run out of resources to mine, send spent miners and their modules back to base instead of leaving them idling in the field.
Optionally removes the chest that the drill is outputting to (enabled by default).
Keeps fluid transit intact by default; pipe blueprints are an optional alternative.

## Fluid drills

- **Preserve fluid transit** (default): remove disconnected drills and dead ends. Keep intermediate drills unmarked, even when no fluid is currently flowing. Recheck direct neighbours after actual removal, not when a deconstruction order hides a port. No periodic network scan or replacement ghosts are needed.
- To open a closed group, all its directly connected drills must have reached their own depletion checks and still be eligible. The live connections must agree, with at most one external connection. The search stops at pipes and other non-drill entities. Groups over 64 drills, multiple connected fluid boxes and unsupported links are left alone. This limit does not apply to peeling a row from its ends.
- **Replace with pipes**: legacy behaviour. The pipe checkbox determines whether to require a connected ghost plan or allow removal without replacement. Flow may stop until construction finishes.
- **Never** or disabling the original fluid drill permission protects all drills with fluid storage, even if empty. Changing modes does not revoke existing deconstruction orders.

https://mods.factorio.com/mod/AutoDeconstruct

## Orders and diagnostics

Depletion checks are queued per drill. An output chest or belt replaced during the wait is not the original receiver. Auxiliary cleanup is limited to the initiating force and surface; an existing order is never cancelled to mark a chest again. A player cancellation retires the pending drill job. Old belt lists with no initiating force are retired rather than guessed.

The optional belt cleanup checks both sides of splitters and waits for empty input-free sections. Its timeout still permits marked sections to contain items. Paving is selected tile by tile, not with a forced area selector. A pipe plan requires matching ordinary four-way pipes and one connected fluid box. Existing pipes or ghosts restrict the choice of type and quality. A connected layout is a plan, not a reservation of logistic stock.

Use `/ad-debug` to toggle diagnostics, `on` or `off` to set them, `print` for the drill search width, `dump` for the requesting player's state listing or `dumplog` for the log. `init` rebuilds the queue from the current settings. These commands are administrator-only in multiplayer.

## Translation

You are welcome to help with localization, please use [this Crowdin project](https://crowdin.com/project/factorio-mods-localization). You can find more details [here](https://github.com/dima74/factorio-mods-localization#how-to-translate-using-crowdin).

## Releasing
- Update `changelog.txt` with relevant information
- Bump version in `info.json`
- Run `make`
- Manually playtest by putting the resulting zip in the Factorio `mods/` folder.
- Upload to mod portal.
- Make a release on github.
