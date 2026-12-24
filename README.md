# Ebonkit

Small utilities for Project Ebonhold. Options: `/ebonkit` (or `/ek`), also under Interface > AddOns.

## Auto-repair

- **At merchants**: repairs everything when a merchant that repairs opens (once per visit), with guild funds if you ask for it and they cover the cost.
- **With the Toolbelt** (off by default, needs the Toolbelt's Vendor): out of combat, repairs from anywhere once your most worn item drops below a percentage.

## The Whole Board

Turns the Call Board contract in when it is complete and takes it when you do not hold it. The contract is found by its title (changeable in the options).

The server only accepts this next to a Call Board, or anywhere if the character owns the Toolbelt's portable Call Board:

- With the portable board, Ebonkit watches the quest log and does it by itself.
- Without it, it happens when you open the Call Board.

A contract whose claim costs gold is never claimed automatically.

## Toolbelt hotbar

One button per Toolbelt feature the character owns, plus one per waystone shortcut you have set. Each button can be left off the bar in the options.

- Unlocked, the bar shows a frame: drag it or a button to move it.
- Vendor: click for the merchant window, Shift-click to repair, right-click for the sell rules.
- Scavenger's Eye: click for the filters, right-click to switch it on or off (it glows while on).
- Every feature has a key binding under Key Bindings > "Ebonkit - Toolbelt".

`/ebonkit bar | lock | unlock | reset` do the obvious from chat.
