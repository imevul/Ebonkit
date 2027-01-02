# Ebonkit

Small utilities for Project Ebonhold. Options: `/ebonkit` (or `/ek`), also under Interface > AddOns.

## Install

Download the latest `Ebonkit-x.y.z.zip` from [Releases](https://github.com/imevul/Ebonkit/releases/latest) and unpack it into `Interface/AddOns` of the game folder. The zip holds several folders, `Ebonkit` and one `Ebonkit_...` for each module: all of them go next to each other, so that `Interface/AddOns/Ebonkit/Ebonkit.toc` and `Interface/AddOns/Ebonkit_Repair/Ebonkit_Repair.toc` exist. A release is made by itself whenever a new version is pushed.

## Modules

Each feature is a module, an addon of its own that Ebonkit loads at login:

| Module | Folder | What it does |
|---|---|---|
| Repair | `Ebonkit_Repair` | auto-repair |
| Callboard | `Ebonkit_Callboard` | Call Board contracts taken and turned in |
| Toolbelt | `Ebonkit_Toolbelt` | the Toolbelt hotbar and its key bindings |
| Scores | `Ebonkit_Scores` | gear score, player score, Torment estimate, the Torment of other players |
| Advisor | `Ebonkit_Advisor` | the offering advisor, every character's unbanked Soul Ashes and Shards, the prestige warning |
| Soul Ashes | `Ebonkit_Ashes` | the Soul Ash achievement list |
| Frostveil Gifts | `Ebonkit_Frostveil` | the Frostveil tracker, arrow, pins and notices; off since the event ended |

The options (`/ebonkit`, under Interface > AddOns) have a page for each module with settings, and a last page, **Modules** (`/ebonkit modules`), with a switch for each and a button that reloads the interface. A module that is switched off is not loaded at all: its code does not run, its page and its commands are gone, and a key bound to it says the module is off. The switches are kept for the account and take effect at the next reload.

The modules are load-on-demand addons, so the game's own AddOns list shows them as such and does not load them by itself: Ebonkit does. One that is switched off there for a character stays off for that character until its switch on the Modules page is ticked again.

## Auto-repair

- **At merchants**: repairs everything when a merchant that repairs opens (once per visit), with guild funds if you ask for it and they cover the cost.
- **With the Toolbelt** (off by default, needs the Toolbelt's Vendor): out of combat, repairs from anywhere once your most worn item drops below a percentage.

## Call Board contracts

Takes and turns in four contracts of the Call Board for you. The options have a table with a row for each and two boxes, auto-take (taken when the board offers it and you do not hold it) and auto-turn-in (claimed when it is complete):

- **The Whole Board** (claim other contracts): both on by default.
- **Everything, Given Up** (prestige), **One More Door** (Dungeon Finder runs), **A Life, Lived Through** (level 80 in one run): off until you tick them.

Four more switches cover every contract; all but the last are off until you tick them:

- **Take what is for here**: takes every contract the board offers for where you are. Outside, that is the zone of the contract's camp; in a dungeon or raid, the contracts that name it, its Torment contracts included when the Torment of the run is high enough. Left alone: a contract that would pay nothing at your level, one you abandoned, a dungeon's contracts while you only stand at its door, and the Torment contracts for "any" dungeon or raid boss.
- **Abandon them when you leave**: abandons a contract Ebonkit took for a place once you are somewhere else, in another zone or out of the dungeon or raid. Only untouched ones: a contract with progress on an objective, or a complete one, is kept, and so is every contract you took yourself. Nothing is abandoned while you are dead, so releasing your spirit in a dungeon costs nothing. It is taken again when you come back. What was taken for a place is remembered per character, across reloads.
- **Turn in every contract**: claims every contract as soon as it is complete, whatever the table says. A profession contract hands over its items.
- **In combat too** (on by default): contracts are taken and turned in during a fight as well. Switched off, everything waits for the end of the fight. Nothing is done while you are dead.

The Whole Board only counts the claims made while it is held. So it goes first: it is turned in the moment it is complete and taken again before the next contract is claimed, also after a claim you made by hand. With "turn in every contract" on, it is taken again even when its own boxes are off.

The contracts of the table are found by their title. The server only accepts all this next to a Call Board, or anywhere if the character owns the Toolbelt's portable Call Board:

- With the portable board, Ebonkit follows the quest log and the zone: a contract the log shows complete is claimed at once from the board it already has, and the board is asked for when you change zone (not more than once a minute) or when it cannot say.
- Without it, it happens when you open the Call Board.

One request is sent at a time, half a second apart at the least; the board the server sends after each brings the next. A contract whose claim costs gold is never claimed automatically. `/ebonkit status` prints what the module saw, and what it takes for "here". The dungeon names are read from the contracts' English text.

## Toolbelt hotbar

One button per Toolbelt feature the character owns, plus one per waystone shortcut you have set. Each button can be left off the bar in the options.

- Unlocked, the bar shows a frame: drag it or a button to move it.
- Vendor: click for the merchant window, Shift-click to repair, right-click for the sell rules.
- Scavenger's Eye: click for the filters, right-click to switch it on or off (it glows while on).
- Every feature has a key binding under Key Bindings > "Ebonkit - Toolbelt".

`/ebonkit bar | lock | unlock | reset` do the obvious from chat.

## Gear score, player score, Torment

Three numbers, on the character sheet (a line over the item level, shortened to fit: hover for the details) and with `/ebonkit score`:

- **Gear score**: what the worn items are worth to this character, in points of a primary attribute. It uses the rates the server gives its own stat echoes (2 spell power, 3 attack power or 8 armor for a point; a rating point is worth 1.6), and counts Versatility and Mastery. Stats the character cannot use count less. Gems count by their quality, an affix by its rank (once per affix); enchants are not counted.
- **Build score**: what the echoes held are worth, in the same points. With Resonance 1.2 or later loaded, every echo is scored for this character. Without it, each echo counts at the budget of its rarity.
- **Player score**: the two added up.

Item tooltips get a gear score line, with the gain or loss against the piece worn in that slot.

The **Torment** shown is an estimate, not a rule of the server. It compares the gear with what a level 80 character needs to start raiding (item level 213 in every slot), whatever the character's level, and the build with a typical build of its class (one pick per level, each the best of three echoes offered). A character at 100% on both stands at the door of Torment I, the one a first raid boss opens; from there the result is set against the server's own monster health and damage figures. Gear weighs more than the build: a tenth more gear is worth about one more Torment at the low end. Both yardsticks were set on a single character (a cloth caster), so other classes may read a step off. The skill tree, the class trees and Prestige are not counted, so the options have a correction (Torment levels added or taken off) to line it up with what you actually clear.

### Other players

For somebody else only the gear can be read (by inspecting), not the echoes. What the server does show is the Torment a player is on: it opens that player's chat lines ("[Torment X] ..."). Ebonkit remembers the highest one each player was seen with and adds it to the player's tooltip ("Seen on Torment X", with how long ago, and the last one seen when it is lower). `/ebonkit seen <name>`, or with a player targeted, prints it. It is only known for players who spoke while you were online, players on Normal carry no tag, and a player not seen for 60 days is forgotten.

## Frostveil Gifts

**The Frostveil event is over**: it ran from 24 December 2026, 18:00, to 2 January 2027, 00:00 (CET). Since version 1.14 this module is off for a new account, and it was switched off once for an account that had it on (a chat line says so). What you found is kept: switch the module on again on the Modules page (`/ebonkit modules`) to look at it. The rest of this section describes it as it was during the event.

During the Frostveil event the server says in chat when you open a Frostveil Gift ("Gifts found: 14 / 605") or a Frostveil Present. Ebonkit writes down where you stood each time, and `/ebonkit frostveil` (the minimap button, or a key under Key Bindings) opens a window with those places by zone: each gift with its subzone, map coordinates and time, and the places presents were opened at with what came out of them. The header has the server's count of gifts found, the presents opened and the Frostveil Fortune bonus. The window stays open until you close it (its close button, the minimap button or the command): Escape and a change of zone leave it, and it opens again after a reload or login.

Neither the client nor the server says where the remaining gifts are. The only way to know of one is another player: Ebonkit users can pass their gift places to each other, and a place you were given that is not near one of your own gifts shows as **not taken**. The buttons All / Taken / Not taken filter the list. Opening a gift you were told of moves it to the taken ones; right-click a place to forget it.

- **Share** (the box and button in the window, or `/ebonkit share <name>`, or your target when the box is empty) sends everything you know to one player. They are asked before anything is taken.
- **Group** sends it to your party or raid. With "Share in a group" on (the default), each gift you open is told to your group at once, and your party gets the whole list when somebody joins it.
- **Share with everyone** (on by default, the options switch it off) joins a hidden chat channel shared by every Ebonkit that has it on: finds are told there as they happen, and when you log in one of the others sends you a list. Anybody can write to a chat channel, so a place from there can be wrong.

A gift has no id the client can see, so two places count as the same gift when they are within about 12 yards (or 0.4 on the zone map when world coordinates are missing). A place is where the player stood, not the gift's exact spot. Gifts you found before Ebonkit was watching show as a number without a place, and such a gift can still appear as "not taken" when somebody shares it. The list is kept for the account. Nothing is sent to the server's own interface.

The marker's place on screen: the client's projection has the direction of a point right but not the size of the view (on a very wide screen its points were about 1.8 times too far from the middle). Ebonkit measures the view the projection uses and scales it to the view the game draws, from the screen's shape and the Camera FoV setting. `/ebonkit arrow check` shows the numbers; `/ebonkit arrow scale 0.55` (or two numbers, sideways and up-down) sets the factors by hand, `off` leaves the client's numbers alone, `auto` goes back to measuring.

### Presents

Presents are boxes in the world like gifts, opened once each; they raise Frostveil Fortune but do not count towards the 605. The server gives no count for them, and the place written down is where you stood, so Ebonkit keeps them by spot: openings within 40 yards are one spot with a number. Spots are shared like gifts (in whole lists, and a few seconds after you opened the last present of a heap). A spot where somebody opened more presents than you shows as "2 opened of 4" or "none opened of 4" and counts as not taken; the arrow points to those too. Click such a spot to mark it as done, right-click to forget what others told of it.

### Search, mark as taken, sharing that repairs itself

- The search box narrows the list to places whose zone, subzone or player name has what you type. Escape clears it.
- Click a gift that is not taken to mark it as taken (for gifts you opened before Ebonkit kept track); click a marked one to put it back. On the arrow: shift-right-click.
- A list that arrives short is asked for again once, by itself. A find is told twice on the channel, and every quarter of an hour Ebonkit asks the channel whether somebody knows more places than you do.
- `/ebonkit frostveil status` shows what the sharing sent and received this session.

### Finds from Frostveil Finder

[Frostveil Finder](https://github.com/myAgentic/Moophistos-Addons) is another addon for the same gifts. Its players tell their finds in the chat channel "Frostveil2" (since its version 1.4; "Frostveil" before). Ebonkit joins that channel and keeps those gifts and presents; with the server interface's map borders they get world coordinates, so the arrow works for them. Its coded lines are hidden from chat, what people type there is not. Ebonkit only listens: it sends nothing in that addon's form. `/ebonkit finder` or the options switch it off and leave the channel.

One player's word is not enough for these places, because that addon's players also pass on places somebody typed or marked by hand. A place is kept, and shows in the list, on the map and to the arrow once **two different players** told of it: each opened the box (a find, or the confirmation that addon sends when a second player opens it), or passes it on as opened by two. An Ebonkit player telling of the same place shows it at once. A place that waits is dropped when the player who told of it takes it back, or two players report that nothing is there. `/ebonkit frostveil status` says how many wait. Places of that addon show as "not taken - Finder: Name and Name", are never passed on by Ebonkit, and entries in the corner of a map, which its old versions made by mistake, are dropped. `/ebonkit finder clear` forgets everything that came from it.

Ebonkit hears what is said while you are online. The lists that two Frostveil Finders exchange in whispers at login, and the places that come with its download, are not read.

### The arrow

An arrow floats on screen and points to the nearest gift you have not taken, with its name and distance. It follows the camera: up means straight ahead of the camera, left means to its left, whatever the tilt and wherever the arrow sits on screen. It turns green once the gift is in view, and a gift in view also gets a small marker on the spot. Within 20 yards it says "about here". It appears only when such a gift is known on the continent you are on (inside an instance: in that instance). Drag it to move it, right-click it to pass over a gift until your next login. `/ebonkit arrow` or the options switch it off, `/ebonkit arrow reset` puts it back in place. It needs the position and screen functions of the Project Ebonhold client; without the screen one it turns with your character instead.

### Pins on the world map

Every gift and every heap of presents you have not opened gets a pin on the world map of its zone. Places close together share one pin. Click a pin and the arrow keeps to that place until it is taken; shift-click marks it as taken; ctrl-click discards everything under the pin. A discarded place (also one forgotten with a right-click in the list) is not taken again when somebody tells of it; `/ebonkit frostveil unignore` lifts that. Places that came through Frostveil Finder are drawn fainter, and get no pin before two players told of them. A pin is where the finder stood, so the box is about there.

With Frostveil Finder installed as well, its map pins for gifts and presents are hidden while Ebonkit's are on, so nothing is pinned twice (its pins for world bosses and its minimap icons are left alone: Ebonkit has none). That addon knows more places than Ebonkit hears of, so you may prefer its pins. `/ebonkit pins` or the options switch Ebonkit's pins off, and the other addon's come back.

### Notice of a find nearby

When somebody finds a gift or opens presents in the zone you are in, at a place new to you, a small notice shows on screen for nine seconds instead of the chat line, with the place and the distance. Click it and the arrow points there; right-click puts it away; drag it to move it. Finds in other zones stay a chat line. A find that came through Frostveil Finder gets no notice while that addon runs, because it shows its own. `/ebonkit toast` switches the notice, `/ebonkit toast sound` its sound; `toast test` shows one, `toast reset` puts it back in place.

### Look

The tracker window, the notice and the pins are flat: a dark panel with a thin border and plain buttons, drawn with colours only (`Flat.lua`). Ebonkit's other windows still have the stock look.

## Minimap button

What each click on it does is chosen on the first page of the options, from a list for each of six clicks: click, Shift-click, Right-click, Ctrl-click, Alt-click and Middle-click (Shift, Ctrl and Alt count with the left button). At first a click opens the Soul Ash achievements, a Shift-click shows or hides the offering advisor and a Right-click opens the options. A click can also open one of the Toolbelt's features (bank, mailbox, auction house, Call Board...), show or hide the Toolbelt hotbar, switch the Call Board's contracts for where you are on or off (taking them and abandoning them on leaving, together), print the unbanked ashes of every character or the score report, open the Frostveil tracker, or do nothing. Something of a module that is switched off only says so; the button's tooltip lists what is set, and for a click that switches something whether it is on or off.

Drag it around the minimap. It moves along the minimap's outline: a circle, or a square when the minimap is one. **Minimap shape** in the options is Automatic at first, which asks the addon that shapes the minimap (ElvUI and most others answer through `GetMinimapShape`, also for a minimap that is round in some corners only); set it to Square or Round when that guess is wrong. `/ebonkit minimap` or the options hide the button.

## Update notice

An addon cannot reach a website, so Ebonkit learns of updates from other players: every Ebonkit joins a chat channel, hidden from the chat windows, and says its version there a few seconds after login and every half hour. When somebody has a newer one you get a single chat line per session. `/ebonkit updates` or the options switch it off, and Ebonkit then stays out of the channel.

The channel and the line are the ones the Frostveil module shared its finds with ("EbonkitFrostveil", a question with a version at its end), so versions up to 1.13 still hear of a newer one. While that module is on and shares with everyone, it says the version with its own questions.

## Soul Ash achievements

`/ebonkit ashes` (or a key binding) lists the achievements that raise the Soul Ash multiplier for good: what each gives, how far it is, and the total earned. Sort by closest, biggest or category. Click a line to open the achievement, Shift-click to link it. On a fresh realm the old realm's Legacy achievements are left out.

## Offering advisor

A small movable panel for the run in progress:

- the run's Soul Ashes and Shards, and the contract bonus (the Reaper's Gaze);
- what an offering at a Spirit Healer would bank now, and what a death would lose;
- the price of the next resurrection, the offerings left this week;
- the contract held, with its progress and time left;
- one line of advice (finish the contract first, the bonus is at its cap, no offering left...).

It only reads what the server already sent to its own interface. It never offers, takes a contract or accepts death. `/ebonkit offering` shows or hides it.

### Every character, and the prestige warning

A prestige clears the Soul Ashes and Shards of every character of the account, also those a run has not banked yet. The client only knows the run of the character logged in, so Ebonkit writes it down for each character as you play it:

- `/ebonkit alts` lists what each character of the realm had not banked when last seen (`/ebonkit alts forget <name>` drops a deleted one); the advisor's tooltip names the other characters with something left;
- when the prestige dialog opens, a notice under it names the characters that still hold unbanked Soul Ashes or Shards, and says so when the contract *Everything, Given Up* is not in your quest log (it asks for the Call Board once, to tell "on offer" from "done for today"). The switch is on the Advisor page of the options;
- after a prestige the other characters are set to zero. It is known by the account's prestige count going up, so one done while Ebonkit was off is caught at the next login.

The figures of an alt are as old as your last session on it, and a character never played with this version is unknown. The notice changes nothing of the dialog: the button stays yours.

## Testing

`lua5.1 Ebonkit/tools/mock.lua .` from the AddOns folder runs the addon against a strict mock of the 3.3.5 API (add `noresonance` to run it without Resonance). `lua5.1 Ebonkit/tools/mock.lua . noresonance lean` is a short second run with most modules switched off and the settings of an older version. Both check the arithmetic and that nothing errors; they prove nothing about the server.

## Working on it

The repository is the `Ebonkit` folder. The modules are kept inside it, in `Modules/Ebonkit_*`, because the game only loads addons that are folders of `Interface/AddOns`: a release unpacks them next to `Ebonkit`, and a working copy that sits in `Interface/AddOns` links them there with `sh Ebonkit/tools/link.sh`. A module's files start with `local ADDON, ns = "Ebonkit", Ebonkit` and share the core's table; the core (`Core.lua`) holds the saved settings and their defaults for every module, the list of modules, the key bindings and the `/ebonkit` command, to which a module adds its own (`ns.Command`, `ns.Help`). `Options.lua` of the core is the kit the pages are built with (`ns.Options.Page`). The version is in every `.toc` and must be the same in all of them.

## License

Copyright 2026 Imevul. Licensed under the [Apache License 2.0](LICENSE).
