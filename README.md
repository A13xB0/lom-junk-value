# Junk Value for Legendary Mir

Shows, above your bag, what the things your character has no use for would sell for:
**"Junk: 14 items, worth 3,240 gold"**. Junk is marked in the bag and storage so you can't miss it: a thick red frame, a red wash that
pulses, and a dark band reading **JUNK** across the top (on by default; **Hide** or the addon's
page turns it off, and the pulse can be switched off on its own); `/junkvalue` lists them,
most valuable first, with why each counts (bag, then storage) (`/junk` belongs to Junk Seller).

**Storage** is counted too, on a second line above the bag: "Storage junk: 6 items, worth 1,200
gold". The game only has your storage's contents once you've opened it, so until then the line
says so; after that the last count is remembered per character, with the time it was read
("as of 14:02"), across logins. In the storage window a line shows the junk in it, its cells are
marked when **Show** is on, and **Take out** moves it into your bag one item at a time (so it
can be sold), stopping if an item won't come out, which is what a full bag looks like.

With the catalogue's **Junk Seller** installed, a **Mark all** button (or `/junkvalue mark`)
puts its coin on everything listed, and Junk Seller sells the lot the next time you open a shop
that buys. Nothing is marked until you press it.

## What counts as junk

Judged for your class and character with the same comparison as [Gear Check](https://github.com/A13xB0/lom-gear-check), built in, so nothing else needs installing:

- gear worse than what you wear in its slot (rings and bracelets against the weaker of your two)
- gear no better than what you wear (a duplicate)
- gear your class can't wear
- skill books for another class
- gear you're not high enough for yet **and** that would still be worse once you are

Never junk: what you wear, locked items, things a shop won't buy, upgrades now or for a coming
level, gear you'll grow into, and anything that isn't gear or a book (potions, scrolls, ore,
charms, quest items). Each kind can be switched off on the addon's page; books also have a **Keep books** tick box right
on the bar above the bag (and `/junkvalue books`).

The value is each row's `sell_value`, the number the bag's own Sell button adds up, so a stack
counts once at its stack price. Junk Value itself never sells.

## Install

Copy the `junk_value` folder into the game's `etc/addons` folder (or run `./install.sh` on Linux),
then type `/reload` in the game. It works on its own; Gear Check and Junk Seller are optional.

```sh
./install.sh
lua5.4 test/sim.lua junk_value
```
