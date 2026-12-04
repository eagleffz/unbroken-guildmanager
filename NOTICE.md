# Notice of changes (GNU GPL v3, section 5)

Unbroken Guildmanager is a modified version of **Guildy 1.23.0** by **Conoar**
(https://github.com/svengabr/Guildy), licensed under the GNU General Public License v3.0 or later.
Unbroken Guildmanager is released under the same license (see [LICENSE](LICENSE)).

## 2026-12-02 · version 1.0.0

**Changed in every Lua file, the TOC and the texts** (outside `Libs/`):

- Renamed from Guildy to Unbroken Guildmanager: folder and TOC `UnbrokenGuildmanager`, saved variables
  `UnbrokenGMDB`, globals and frame names `UnbrokenGM…`, slash command `/ugm`, texture paths, addon
  message prefixes `UNBRKGM` and `UNBRKGMDKP`, the name in the texts ("Guildmanager").

**Changed files** (beyond the renaming):

- `Core/API.lua` (member column API: `RegisterMemberColumn`, `TalentSpec`)
- `Core/Search.lua` (sort values of added columns)
- `Core/Census.lua` (level brackets 50-59 and 60)
- `UI/TabMembers.lua` (columns of plugins, time windows)
- `UI/TabOverview.lua` (rank filter, roles box, time window dropdown with 3 and 7 days; the filters apply to every chart)
- `UI/OverviewEndgame.lua` (the rank filter and time window apply there too)
- `Locales/*.lua` (texts)
- `UnbrokenGuildmanager.toc` (name, version, files)

**New files:**

- `Core/DKP.lua`, `Core/RaidGroups.lua`
- `Game/DKP.lua`, `Game/DKPDemo.lua`, `Game/RaidGroups.lua`
- `UI/TabDKP.lua`, `UI/DKPWindows.lua`, `UI/DKPSounds.lua`, `UI/DKPHud.lua`, `UI/DKPTrade.lua`,
  `UI/RaidGroups.lua`
- `Locales/DKP.lua`
- `Plugins/SpecColumn.lua` (formerly the separate plugin Guildy_Spec)
- `NOTICE.md`, `DEPLOY.md`, `.pkgmeta`, `.github/workflows/release.yml`, `.gitignore`

The professions tab and recipe sharing were reworked in the same period (recipe database view, own
recipe books only); those changes are part of the files listed above and of the Guildy files they touch.

## 2026-12-04 · version 1.2.2

Upstream fixes of Guildy 1.23.1 to 1.23.3 by Conoar taken over (renamed as above):
`Core/Protocol.lua`, `Game/Sync.lua`, `Game/Events.lua`, `UI/TabEvents.lua`. In `Game/Sync.lua` the
time a record's first part went out is also passed to the per-profession bookkeeping (`SawProf`) of
Unbroken Guildmanager's split profession messages.

## 2026-12-04 · version 1.5.0

New files `Game/SoftRes.lua` and `UI/SoftResWindow.lua`: soft reserves as a second loot system. The
idea and the chat commands ("!sr") follow the addon **LootReserve** by **Anonomit**
(https://github.com/Anonomit/LootReserve, MIT License); no code of it is used, the implementation is
Unbroken Guildmanager's own.

## 2026-12-04 · version 1.7.0

Upstream changes of Guildy 1.24.0 and of 1.25.0 up to the bank chart fix (commit 52504b9) by Conoar taken
over (renamed as above): the guild news in Info & Log, the Hall of Fame guild standard, menus as wide as
their longest entry, guild info read out of combat only, the server's throttle message to the error
handler, luacheck fixes. New files `Core/News.lua`, `Game/News.lua`, `Core/FameStandard.lua`,
`Core/Asks.lua`; changed `Core/Init.lua`, `Core/Runtime.lua`, `Core/Stats.lua`, `Core/Upgrades.lua`,
`Game/Bank.lua`, `Game/Chat.lua`, `Game/Ding.lua`, `Game/Events.lua`, `Game/Roster.lua`, `Game/Stats.lua`,
`Game/Sync.lua`, `UI/Board.lua`, `UI/FamePicker.lua`, `UI/Main.lua`, `UI/TabBank.lua`, `UI/TabFame.lua`,
`UI/TabInfo.lua`, `UI/TabOverview.lua`, `UI/Widgets.lua`, `Locales/*.lua`. Not taken over: the date order
option, the Class column and the event sign-up order and roles of 1.25.0 (Unbroken Guildmanager has its
own event roles).
