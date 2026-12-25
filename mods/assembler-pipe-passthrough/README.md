# Assembler Pipe Passthrough

This repository houses the [Assembler Pipe Passthrough](https://mods.factorio.com/mod/assembler-pipe-passthrough) mod for the game [Factorio](https://factorio.com)

## Mod Description

Replaces fluid ports on compatible assembling machines, including chemical plants and oil refineries, with pairs of pass-through ports. It does not modify mining drills or pumpjacks.

The three startup settings apply only to the corresponding vanilla machines. Modded machines are considered independently. Blacklisted machines, incompatible layouts and machines with special or already bidirectional connections are left unchanged.

Adjacent machines can pass fluid along a row when their recipes use the aligned ports. The layout is generated only for square, grid-aligned machines with enough space on each face. Inputs run north–south and outputs east–west before rotation. Fuel ports keep their own sockets. A conflicting fuel port, sparse list or special flow direction causes the entire machine to be skipped, not partially converted.

## Help Wanted
Translators needed: if you can translate the locale strings into your native language, please let me know, or submit a pull request on github.

## Major Changes

Version: 2022.02.05
Date: 2022.02.05
Changes:
- Overhauled fluidbox processing methods; should now be compatible with all mods natively.
- Removed compatibility requirements for existing integrations
- THIS WILL BREAK EXISTING SAVES

Because of the mod-breaking update in 0.17.63, the mod no longer allows for the multi-pipe setting.
Instead - all INPUT fluidboxes are on the North/South plane and all OUTPUT fluidboxes are on the East/West plane.
Oil Refineries and Chemical plants are now affected by this mod.

## Known issues

Pipe direction indicators don't point in both directions. Fluid will still flow from one assembler to the other, even though it might not look like it will.

There is some funky graphical glitch when there are lots of Bob's assemblers on screen, occasionally the pipe-cover graphics do not display properly.

There are some graphical glitches with oil refineries and chemical plants, as fluid boxes on the corners of these machines overlap their alt-mode display. If you are having trouble telling which fluid is coming out where, place a pipe next to the output.

Don't add this mod mid-game unless you are prepared to fix all broken fluid setups.
