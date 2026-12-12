# Unbroken Guildmanager

Guild window addon for **World of Warcraft: Forever**, made for the guild *Unbroken*.
A fork of [Guildy](https://github.com/svengabr/Guildy) by Conoar, under the GNU GPL v3 (or later).

Press **J**: the guild window opens, with tabs for dashboard, chat, members, events, professions,
marketplace, bank, overview, Hall of Fame, keys & weeklies, info, ranks, call to arms, blacklist, my chars,
**DKP**, reserves, loot council, the raid planner and (for officers) management, O-dashboard and gold book.

## What it adds to Guildy

- **DKP manager** (tab *DKP*): a ledger shared between all users of the addon, one **DKP pool per raid
  group**, overview of all pools side by side, manual adjustments (right click a player), decay, reset
  (officers, with a confirmation), raid start and end in the ledger.
- **Raid start**: raid group → disenchanter → (import of sign-ups: coming) → start.
- **Loot master**: the corpse's items and open items of earlier corpses, auction or roll, the winner
  picked by default, someone else only on purpose (twice), disenchanter button with a comment, hand
  out by master loot after 3 s with undo, ties rerolled, invalid rolls marked, countdown and chat
  announcements, trade helper when master loot is not possible.
- **Bid / roll window** for everyone: highest bid, own bid, own DKP and what is left after, the bids or
  rolls as a list, raising one's own bid with a second click, no popup in combat.
- **Raid bar** while a raid runs: time, own DKP, the item up now, last loot; for officers boss kills,
  presence, reminders of what was forgotten, bonus and end buttons.
- **Boss kill popup** to give the boss DKP (amount to change, or skip).
- **Raid groups** (10/20/40, level 60 only): roles with icons, raid buffs present and missing, invite with
  one click, shared with the guild.
- **Overview**: roles by talents (tanks, healers, melee, ranged), rank filter, level brackets 50-59 and
  60 apart, time windows 3 days to all.
- **Spec column** in the member list (the former plugin Guildy_Spec).
- **Events**: guild events with the dungeon or raid stored, sign-ups and roles, reminders.
- **Reputation**: the standing of every member with the factions the officers chose, and all factions of the
  own characters with gains, goals and the days left.
- **Keys & Weeklies**: attunements and keys of the whole guild, and the weekly Pix Xizzix quest with
  the items still missing; a chat reminder at level 60 when the weekly is not taken yet.
- **Call to arms** (`/cta`): start a dungeon or battleground group now; everyone with a fitting
  character, twinks included, gets a popup and can say yes.
- **Marketplace** (`/markt`), **soft reserves** (`/softres`) and **loot council** (`/lc`).
- Demo mode to try it all alone: `/dkp demo`, `/dkp demo loot`, `/dkp demo boss`.

## Commands

| Command | |
|---|---|
| `/ugm` | open / close (in the guild window) |
| `/dkp` | DKP tab · `/dkp [item link]` auction · `/dkp roll [item link]` roll |
| `/dkp groups` | raid groups |
| `/dkp hud` | raid bar on / off |
| `/dkp sound` | DKP sounds on / off |
| `/dkp demo [loot \| boss]` | demo mode |
| `/cta` | call to arms |
| `/markt` | marketplace |
| `/softres` | soft reserves |
| `/lc` | loot council |

## Installation

- **GitHub**: the zip of the latest release, https://github.com/eagleffz/unbroken-guildmanager/releases
- **CurseForge app**: search for *Unbroken Guildmanager* (as soon as it is published there).
- **By hand**: copy the folder `UnbrokenGuildmanager` into `World of Warcraft/_forever_/Interface/AddOns/`.

Unbroken Guildmanager and Guildy are separate addons: use one of them, not both at once (disable
*Guildy* and *Guildy_Spec* in the addon list). They do not talk to each other (own addon message
prefixes `UNBRKGM` / `UNBRKGMDKP`), and their saved data is kept apart (`UnbrokenGMDB`).

### Taking over Guildy's saved data (optional)

With the game closed, in PowerShell (replace `ACCOUNT`):

```powershell
$sv = "C:\Program Files (x86)\World of Warcraft\_forever_\WTF\Account\ACCOUNT\SavedVariables"
$text = [IO.File]::ReadAllText("$sv\Guildy.lua").Replace("GuildyDB", "UnbrokenGMDB")
[IO.File]::WriteAllText("$sv\UnbrokenGuildmanager.lua", $text, (New-Object Text.UTF8Encoding $false))
```

The DKP ledger does not need this: it comes back from the guild by itself.

## License and credits

- **Unbroken Guildmanager** is free software under the **GNU General Public License v3.0 or later**,
  see [LICENSE](LICENSE). It comes without any warranty.
- It is based on **Guildy** by **Conoar** (https://github.com/svengabr/Guildy), GPL-3.0-or-later. What
  was changed and added, and when, is listed in [NOTICE.md](NOTICE.md) and [CHANGELOG.md](CHANGELOG.md).
- Bundled libraries keep their own licenses: LibDeflate (zlib, `Libs/LibDeflate/LibDeflate-LICENSE.txt`),
  json.lua (MIT, `Libs/json/LICENSE`).
- Some loot ideas come from the addon auxLoot.
