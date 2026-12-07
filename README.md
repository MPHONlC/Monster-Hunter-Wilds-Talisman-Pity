# Talisman Pity

A REFramework script for Monster Hunter Wilds that stops the same talisman from dropping again and again. When a reward matches a talisman you already got several times recently, the script rewrites it into a different talisman of the same rarity that you do not own.

Quest clear opens a watch window. You claim the talisman on the reward screen and it goes to your box, which is when the script sees it. It works on any quest, field surveys included. If you sell the reward instead of claiming it, nothing happens. Random melding at the Melding Pot counts too.

> [!WARNING]
> Back up your save before using it. The script writes straight into the loaded save data. Use at your own risk.

## Key features

- Logs every talisman you receive from quest rewards and random melding, with a timestamp. Crafted talismans and ones you pick yourself at the Melding Pot are left out.
- Compares each new talisman against that log. Skills, levels and slots all have to match.
- Once you have received the same talisman a set number of times inside your chosen time window, or already own several identical ones, the next copy is changed into another combination. Talismans you had before are never changed.
- Builds the replacement from the game's own talisman tables, so it is a combination the game rolls for that rarity. It is one you do not own, with at least as many skills as the reward, and preferably one you have not received in the window.
- Lets you add your own combinations to a list through the config file. They are tried first when they fit the reward's rarity.
- Ignores many talismans arriving at once, such as when the box reloads.
- Shows the latest swaps in the REFramework menu.

## Requirements

- Monster Hunter Wilds (PC, Steam)
- [REFramework](https://github.com/praydog/REFramework) for Monster Hunter Wilds

## Installation

1. Install REFramework if you do not have it.
2. Copy `talisman_pity.lua` into `reframework/autorun/` in your game folder.
3. Start the game. Open the REFramework menu (Insert by default) and find **Talisman Pity**.

To uninstall, delete `talisman_pity.lua`. Your history and settings are in `reframework/data/talisman_pity.json`. Delete that file too if you want a clean start.

## Settings

- **Enable**: turns the script on or off.
- **Swap after this many repeats** (default 2): how many times you must already have received a talisman inside the window before the next copy is swapped.
- **Window in hours** (default 24): how far back the script looks. Set it to 0 to use "since midnight" instead.
- **Watch seconds after quest clear** (default 600): how long new talismans count as quest rewards after a clear.
- **Also swap when you already own this many identical** (default 2, 0 turns it off): a reward is also swapped when you already own at least this many talismans with exactly the same skills, levels and slots.
- **Minimum skills to count** (default 2): talismans with fewer skills are ignored.
- **Count melded talismans** (on by default): talismans from random melding at the Melding Pot count and can be swapped.
- **Watch all the time**: counts every new random talisman, not only quest rewards and melding. Crafted talismans and ones you pick yourself at the Melding Pot are still left alone.
- **Clear history**: forgets everything received so far.

## Custom pool (optional)

Open `talisman_pity.json` and add entries to the `pool` list, each with the three skill values and a slot value:

```json
"pool": [ { "raw": [3001, 2002, 0], "slots": 3010 } ]
```

A skill value is level x 1000 plus the skill id. These combinations are only used as replacements, and only when the game's tables allow them for the reward's rarity.

## Compatibility

It is meant for single-player use. Do not use it in online or multiplayer sessions.

## Known issues

- The script tells random melding from picking a talisman by which Melding Pot screen is open. That was worked out from the game files and has not been checked in game yet; the menu shows which one it sees.
- The script reads the game's talisman tables after the game loads them. If it cannot, the menu says so and rewards are kept as they are.
- The reward screen may still show the original talisman while the swapped one lands in your box. If that bothers you, check your box after claiming.
- The swap rewrites the talisman's skill and slot values, each in the position the game's tables use. A talisman with only a weapon slot is written with a last slot digit of 3, which has only been seen on level 1 weapon slots.

## Troubleshooting

- **Menu missing**: check that `talisman_pity.lua` sits in `reframework/autorun/` and that REFramework shows no script errors.
- **"Quest clear hooks: NOT found"**: tick "Watch all the time" instead. "1 of 2 active" means quest rewards are still watched.
- **"Melding Pot: screens NOT readable"**: a game update changed the Melding Pot screens. Melded talismans are not counted until the script is updated.
- **Nothing gets swapped**: you may not have hit the repeat count yet, or the menu says the talisman rules could not be read. Load into the game and check again.

## Credits

- [praydog](https://www.nexusmods.com/profile/praydog?gameId=6993), for REFramework.
- [DavidLight](https://www.nexusmods.com/profile/DavidLight?gameId=6993), for [Talisman Analyser](https://www.nexusmods.com/monsterhunterwilds/mods/4472), and [Ninull](https://www.nexusmods.com/profile/ninull?gameId=6993), for [Talisman Data Export (mhwilds.wiki-db.com)](https://www.nexusmods.com/monsterhunterwilds/mods/3652), whose decoders showed how talisman skills and slots are stored.
- [Paradyse19](https://www.nexusmods.com/profile/Paradyse19?gameId=6993), for [Bonus Quest Rewards](https://www.nexusmods.com/monsterhunterwilds/mods/921), whose quest clear hook this script follows.
- [lingsamuel](https://www.nexusmods.com/profile/lingsamuel?gameId=6993), for Charm Editor, which showed which game tables hold the talisman rules.

## Support

If you'd like to support my work, you can buy me a coffee.

[![Buy me a coffee](https://img.shields.io/badge/Buy%20me%20a%20coffee-aph0nlc-FFDD00?logo=buymeacoffee&logoColor=black)](https://buymeacoffee.com/aph0nlc)
