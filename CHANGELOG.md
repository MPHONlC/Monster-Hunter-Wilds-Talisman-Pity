# Changelog

## 1.3

- Talismans from random melding at the Melding Pot now count like quest rewards, with no quest needed and no need for "Watch all the time".
- Crafted talismans and talismans you pick yourself at the Melding Pot are never counted or swapped, even right after a quest or with "Watch all the time" on.
- New setting "Count melded talismans", on by default.
- A big melding batch is counted. The guard against many talismans arriving at once now only applies outside the Melding Pot.
- The menu shows whether the Melding Pot is open, and whether you are on random melding or picking a talisman.
- The watch now also starts from the quest's clear state, not only its clear music, so field surveys (the hunts that start when you attack a monster in the field) are covered even if one ends without that music. The menu shows which of the two clear hooks is active.

## 1.2

- A swapped talisman now keeps to the game's rules. Before, the replacement was copied from another talisman in your box, which could be a different rarity, and its skills were written back in another order. The game's tables allow neither, so the game may have deleted such a talisman. The replacement is now built from the game's own talisman tables for the reward's rarity, with each skill in its place.
- The replacement is a talisman you do not own, with at least as many skills as the reward. Before, it was always a copy of one you already had.
- A reward is also swapped when you already own several identical talismans (new setting, default 2, 0 turns it off).
- Talismans you had before are never changed, and many talismans arriving at once, such as when the box reloads, are no longer counted or swapped.
- Entries in your own list are only used when the game's tables allow them for the reward's rarity.

## 1.1

- With "Watch all the time" on, starting the game or loading a save no longer counts every talisman in your box as new. Before, the first check after a load had nothing to compare against, so each talisman was logged again, and after a few loads inside your window the script could rewrite talismans you already owned. The first check now only notes what you have.
- A talisman now only counts as new when you have more copies of it than before, so a talisman that shows up in a different box slot is not taken for a new one.
- Your history is cleared once when you update, because it may hold talismans that were counted by mistake.

## 1.0

- First release.
