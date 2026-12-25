# Info
This is a 2.0 version of the [Shortcuts](https://mods.factorio.com/mod/Shortcuts) mod by [morley376](https://mods.factorio.com/user/morley376). This will be maintained as long as the original mod isn't updated. Please report any bugs and send in ideas. Some of the things in the mod go beyond my skill (yet), but I like figuring out new things.

You can download the mod on the [mod portal](https://mods.factorio.com/mod/Shortcuts-ick). There is also a [forum post](https://forums.factorio.com/viewtopic.php?f=190&t=88439) about this mod.

You can help translate this mod on [Crowdin](https://crowdin.com/project/factorio-mods-localization).


# General
* A keyboard input can be assigned to every shortcut.
* Most items given to the player by a shortcut can not be placed inside any inventory.
* Most shortcuts are only available if a specific technology has been researched.
* There are startup settings to disable individual shortcuts.
* There is a setting to disable all changes done to technology requirements for shortcuts in case there is a conflict with an overhaul mod.
* There is a map setting that can be used to prepare certain startup setting changes or uninstallation.


# Shortcuts
**Basic**
* Character lamp
* Emergency locator beacon
* Grid
* Show rail block visualization
* Toggle personal logistic requests
* Trash unrequested
* Zoom out of world
* Show minimap

**Blueprint**
* Environment deconstruction planner

**Equipment**
* Belt immunity equipment
* Nightvision
* Personal laser defense

**Artillery**
* Artillery cannon toggle

**Vehicle**
* Driver is gunner
* Spidertron Enable/disable logistics while moving
* Vehicle logistics
* Vehicle trash unrequested
* Spidertron Auto targeting with gunner
* Spidertron Auto targeting without gunner
* Train Manual mode


# KNOWN ISSUES
* Use the map setting **Prepare a startup setting change or uninstallation** in order to prevent the following issues:
	* Wear each affected suit in turn, use `uninstall` in the map setting, and save only after resolving warnings. Re-enable artillery separately: the preparation setting only targets equipment. Removing the disabled prototypes can delete equipment still in those grids.
	* Removing the mod also removes its shortcuts. The mod does not reset other research effects to refresh the toolbar.
* Custom input references in shortcut names only update when a map is loaded.
* After changing a vehicle setting in a GUI, close the GUI to refresh the occupants’ shortcuts. Train Mode Switcher can also notify passengers. The minimap shortcut uses More Minimap Autohide’s saved preference when that interface is available, not the temporary visibility while pointing at a machine.
* Equipment switching processes worn armor, not spare armor, vehicles or chests. A disabled item’s parked charge belongs to that instance; removing or destroying it is not the same as re-enabling it. If switching fails, leave the mod enabled. A recovery warning refers to `storage.shortcuts_uninstall_recovery`; it is a record for manual recovery, not an item automatically returned to an inventory.
* The grid is local to the player and is removed when changing surface. Extremely dense overlays are refused rather than partially drawn.
* The order of shortcuts will change if the mod was temporarily disabled.
