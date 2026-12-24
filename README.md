# Ebonkit

Small utilities for Project Ebonhold. Options: `/ebonkit` (or `/ek`), also under Interface > AddOns.

## Install

Download the latest `Ebonkit-x.y.z.zip` from [Releases](https://github.com/imevul/Ebonkit/releases/latest) and unpack it into `Interface/AddOns` of the game folder, so that `Interface/AddOns/Ebonkit/Ebonkit.toc` exists. A release is made by itself whenever a new version is pushed.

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

[Frostveil Finder](https://github.com/myAgentic/Moophistos-Addons) is another addon for the same gifts. Its players tell their finds in the chat channel "Frostveil". Ebonkit joins that channel and takes those gifts and presents into your list; with the server interface's map borders they get world coordinates, so the arrow works for them. Its coded lines are hidden from chat, what people type there is not. Ebonkit only listens: it sends nothing in that addon's form. `/ebonkit finder` or the options switch it off and leave the channel. Its places are less sure than Ebonkit's own: that addon's players also pass on places somebody typed or marked by hand. They show as "not taken? - Finder", are never passed on by Ebonkit, and entries in the corner of a map (1.0, 1.0), which that network carries for many zones, are dropped. `/ebonkit finder clear` forgets everything that came from it.

### Update notice

An addon cannot reach a website, so Ebonkit learns of updates from other players: its version rides on messages it sends anyway (the channel question and the end of a shared list). When somebody has a newer one you get a single chat line per session. `/ebonkit updates` switches it off.

### The arrow

An arrow floats on screen and points to the nearest gift you have not taken, with its name and distance. It follows the camera: up means straight ahead of the camera, left means to its left, whatever the tilt and wherever the arrow sits on screen. It turns green once the gift is in view, and a gift in view also gets a small marker on the spot. Within 20 yards it says "about here". It appears only when such a gift is known on the continent you are on (inside an instance: in that instance). Drag it to move it, right-click it to pass over a gift until your next login. `/ebonkit arrow` or the options switch it off, `/ebonkit arrow reset` puts it back in place. It needs the position and screen functions of the Project Ebonhold client; without the screen one it turns with your character instead.

### Pins on the world map

Every gift and every heap of presents you have not opened gets a pin on the world map of its zone. Places close together share one pin. Click a pin and the arrow keeps to that place until it is taken; shift-click marks it as taken; ctrl-click discards everything under the pin. A discarded place (also one forgotten with a right-click in the list) is not taken again when somebody tells of it; `/ebonkit frostveil unignore` lifts that. Places that came through Frostveil Finder are drawn fainter. A pin is where the finder stood, so the box is about there.

With Frostveil Finder installed as well, its map pins are hidden while Ebonkit's are on, so nothing is pinned twice (its minimap icons are left alone: Ebonkit has none). `/ebonkit pins` or the options switch Ebonkit's pins off, and the other addon's come back.

### Notice of a find nearby

When somebody finds a gift or opens presents in the zone you are in, at a place new to you, a small notice shows on screen for nine seconds instead of the chat line, with the place and the distance. Click it and the arrow points there; right-click puts it away; drag it to move it. Finds in other zones stay a chat line. A find that came through Frostveil Finder gets no notice while that addon runs, because it shows its own. `/ebonkit toast` switches the notice, `/ebonkit toast sound` its sound; `toast test` shows one, `toast reset` puts it back in place.

### Look

The tracker window, the notice and the pins are flat: a dark panel with a thin border and plain buttons, drawn with colours only (`Flat.lua`). Ebonkit's other windows still have the stock look.

## Minimap button

Click: the Frostveil tracker. Shift-click: the Soul Ash achievements. Right-click: the options. Drag it around the minimap. `/ebonkit minimap` or the options hide it.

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

## Testing

`lua5.1 Ebonkit/tools/mock.lua .` from the AddOns folder runs the addon against a strict mock of the 3.3.5 API (add `noresonance` to run it without Resonance). It checks the arithmetic and that nothing errors; it proves nothing about the server.

## License

Copyright 2026 Imevul. Licensed under the [Apache License 2.0](LICENSE).
