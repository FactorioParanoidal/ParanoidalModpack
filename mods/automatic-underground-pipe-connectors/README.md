# Automatic Underground Pipe Connectors

A mod for the game Factorio, automatically adding pipes (or pipe ghosts) when
an underground pipe is placed in such a way that the pipe placement is (almost)
always appropriate. This happens when the pipe would connect to another
underground pipe, or to a building or other entity with an open fluid port.

The automatic connector is for the player's force. A planned endpoint or a planned machine port requests a ghost. With two built endpoints the mod looks for pipe items in the main inventory: normal quality first, then the underground pipe's quality, then another available quality. A real connector takes its quality and health from the chosen stock; free editor builds and ghosts use the underground's quality. Missing materials result in a plan rather than a free pipe.

Cover layers are selected separately from the pipe. An incompatible or foreign tile plan is left alone. Stock is debited after creation and before build notifications. The remote interface `automatic-underground-pipe-connectors` still uses `{[underground_name] = {item = item_name, entity = pipe_name}}` for get/set/add; removal takes a list of underground names.

![Factorio screenshot showing an underground pipe being placed and some configurations of placed pipes and underground pipes](thumbnail.png)

## Supporters

Thank you to [Locane](https://mods.factorio.com/user/Locane) for financially
supporting the development of this mod!