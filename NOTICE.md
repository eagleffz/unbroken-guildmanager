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

## 2026-12-06 · version 1.18.0

Upstream changes of Guildy 1.26.0 and 1.27.0 by Conoar taken over (renamed as above): own notes on
members kept only on this computer, the summary of what happened while the player was away, the tab the
window opens on, crowns before the guild master's and officers' names, copying the bank ledger as a
table, since when an item lies in the bank, the throttle message reported only after repeated asks.
New files `Core/MyNotes.lua`, `Core/Away.lua`, `Game/Away.lua`, `UI/Away.lua`; changed `Core/Asks.lua`,
`Core/Bank.lua`, `Core/Init.lua`, `Core/News.lua`, `Core/Runtime.lua`, `Core/Search.lua`,
`Game/Roster.lua`, `Game/Sync.lua`, `UI/BankContents.lua`, `UI/CharacterPage.lua`, `UI/Main.lua`,
`UI/Options.lua`, `UI/Popups.lua`, `UI/TabBank.lua`, `UI/TabChat.lua`, `UI/TabInfo.lua`,
`UI/TabMembers.lua`, `Locales/*.lua`, `UnbrokenGuildmanager.toc`. Dates in the new code are written
day.month.year, as everywhere in Unbroken Guildmanager. Not taken over: the main set by hand of 1.27.0
(`Core/Family.lua`, `Game/Activity.lua`; Unbroken Guildmanager has its own shared main and twink links).

## 2026-12-07 · version 1.43.0

Upstream changes of Guildy 1.27.1 by Conoar taken over (renamed as above): fishing and cooking kept
across logins (Forever's profession list has holes), a join date from the oldest guild log line that
names a member or set by hand on this computer, officers deleting names from the blacklist's removed
list, no limit for the guild master's bank gold, "Members with professions" on the Overview. Changed
`Core/Bank.lua`, `Core/Blacklist.lua`, `Core/Tenure.lua`, `Game/Bank.lua`, `Game/Blacklist.lua`,
`Game/Roster.lua`, `Game/Sync.lua`, `Game/TradeSkill.lua`, `UI/Popups.lua`, `UI/TabBank.lua`,
`UI/TabBlacklist.lua`, `Locales/*.lua`. The join date is typed and shown day first (the language's
DATE_LONG), as everywhere in Unbroken Guildmanager, since it has no date order option.

## 2026-12-08 · version 1.52.0

The O-Dashboard for officers, Unbroken Guildmanager's own: new files `Game/OfficerFeed.lua` and
`UI/OfficerDashboard.lua`; changed `Game/Roster.lua` (leaves from the guild event log, whether a scan was
complete, the number of ranks, rank changes from the guild event log), `UI/Dashboard.lua` (its tiles and
sections shared), `Core/DKP.lua` (its thresholds in the guild settings), `UI/TabManage.lua` (those
settings), `Core/Init.lua`
(`/ugm offi`), `UI/LootCouncil.lua` (the item level of each candidate), `Locales/DKP.lua`,
`UnbrokenGuildmanager.toc`.

## 2026-12-09 to 2026-12-11 · versions 1.52.1 to 1.56.2

Unbroken Guildmanager's own: the weekly Pix Xizzix quest per character, read from the quest log and bags
and shared with the guild (new file `Game/Weekly.lua`), shown as the first column of the Keys & Weeklies
tab (`UI/TabAttunes.lua`); the dungeon of an event stored with the event and shared (new file
`Game/EventDungeons.lua`, changed `UI/TabEvents.lua`, `Game/Events.lua`); calls to arms for battlegrounds
(`Game/CallToArms.lua`, `UI/CallToArms.lua`); a chat reminder for a missing weekly (`Game/Weekly.lua`,
`UI/TabProfile.lua`); `Locales/DKP.lua`, `UnbrokenGuildmanager.toc`. Release notes of the tagged version
only (`.github/workflows/release.yml`), `.gitattributes`, README, DEPLOY.md.

## 2026-12-11 · version 1.57.0

Unbroken Guildmanager's own: the raid archive. New files `Game/RaidLog.lua` (a raid's kills, wipes, drops,
loot lines and who came and left, recorded while a raid runs and shared with the guild) and
`UI/RaidArchive.lua` (the archive in the raid planner: time line, what happened, loot, history and loot per
player); changed `UI/TabRoster.lua` (the archive in the list, line-ups put into the archive),
`Locales/DKP.lua`, `UnbrokenGuildmanager.toc`.

## 2026-12-11 · version 1.58.0

Unbroken Guildmanager's own: an officer note per raid line-up (`Game/RosterPlan.lua` RP.Note/RP.SetNote,
kept in guild.rosterNotes and shared on the officer channel only; the note box in `UI/TabRoster.lua`).

## 2026-12-11 · version 1.58.1–1.59.0

Unbroken Guildmanager's own: the raid planner's bench beside the groups, the groups in two rows of up to four,
an archive button, and the officers' list of players from outside the guild (`Game/RosterPlan.lua`
guild.rosterExternals, shared on the officer channel; `UI/TabRoster.lua`).

## 2026-12-11 · version 1.60.0

Upstream changes of Guildy 1.28.0, 1.29.0, 1.29.1 and 1.30.0 and of its main branch up to commit b6ccc1a
(news loot folded by instance ID) by Conoar taken over (renamed as above): empty notes left blank as an
option, the members list's sort kept, `/ugm throttle` and `/ugm holes`, Blizzard's hidden guild window
kept from taking clicks, each member's best items per slot sent with their gear (Hall of Fame), the race of
the member on the character page, the bank ledger's copy range, the option "J opens Blizzard's guild
window", Ukrainian (new file `Locales/ukUA.lua`), loot of one raid folded by instance ID. Changed
`Core/Asks.lua`, `Core/Bank.lua`, `Core/Gear.lua`, `Core/Init.lua`, `Core/News.lua`, `Core/Runtime.lua`,
`Core/Search.lua`, `Core/Stats.lua`, `Game/Gear.lua`, `Game/ModelPool.lua`, `Game/News.lua`, `Game/Stats.lua`,
`Game/Sync.lua`, `UI/Away.lua`, `UI/CharacterPage.lua`, `UI/Commands.lua`, `UI/Main.lua`, `UI/Options.lua`,
`UI/Popups.lua`, `UI/TabBank.lua`, `UI/TabInfo.lua`, `UI/TabMembers.lua`, `Locales/*.lua`,
`UnbrokenGuildmanager.toc`. `Search.CanSort` also accepts the sort keys of plugin columns.

## 2026-12-12 · version 1.61.0

Unbroken Guildmanager's own: the Reputation tab (new files `Game/Reputation.lua` and `UI/TabReputation.lua`;
the setting showRep in `Core/DKP.lua` and `UI/TabManage.lua`, texts in `Locales/DKP.lua`).

## 2026-12-12 · version 1.62.0

Unbroken Guildmanager's own: Barrow Deeps on the Keys & Weeklies tab, the owl statuette quest and the Brooch of
the Wardens with its shards (`Game/Attunes.lua`, `UI/TabAttunes.lua`, `Locales/DKP.lua`).

## 2026-12-12 · version 1.62.1

Unbroken Guildmanager's own: archived line-ups no longer count as raid groups still ahead (`Game/RaidGroups.lua`,
`Game/OfficerFeed.lua`, `UI/OfficerDashboard.lua`, `UI/Dashboard.lua`, `UI/DKPWindows.lua`, `UI/SoftResWindow.lua`,
`Locales/DKP.lua`).

## 2026-12-12 · version 2.0.0

Unbroken Guildmanager's own: new version number, no change to the code since 1.62.1 (`UnbrokenGuildmanager.toc`,
`CHANGELOG.md`).

## 2026-12-12 · version 2.0.1

Unbroken Guildmanager's own: opening with the guild bank is off by default (`UI/Main.lua`, `UI/Options.lua`).

## 2026-12-12 · version 2.1.0

Unbroken Guildmanager's own: call to arms for Upper Blackrock Spire with ten players, and the Darkspear Islands
battleground (`Game/CallToArms.lua`, `Game/RaidGroups.lua`, `UI/CallToArms.lua`, `Locales/DKP.lua`).

## 2026-12-12 · version 2.2.0

Unbroken Guildmanager's own: only an event's creator and officers may delete it (`Game/Events.lua`).

## 2026-12-13 · version 2.2.1

Unbroken Guildmanager's own: the guild view of the reputation tab shows the standing as numbers (`UI/TabReputation.lua`).

## 2026-12-15 · version 2.3.0

Unbroken Guildmanager's own: loot lists for the loot council, with rosters, class priorities and players' wish lists, wired to the raid planner (`Core/LootTables.lua`, `Game/LootWish.lua`, `UI/LootWish.lua`; changes in `Game/LootCouncil.lua`, `UI/LootCouncil.lua`, `UI/DKPWindows.lua`, `UI/TabRoster.lua`). The loot tables hold item IDs and boss names from the public loot lists of thatsmybis.com. One button that ends every demo (`UI/DemoBar.lua`, `Game/DKPDemo.lua`). The officers' messages as a popup with read receipts (`UI/BoardPopup.lua`, `Game/OfficerBoard.lua`, `UI/TabManage.lua`). A change log and a lock for the loot lists. When Forever Leveling BiS is installed, its public API (`ForeverLevelingBiS_API`, which its author allows any addon to call) gives the gain columns; none of its code or data is copied.

Also in this version: the loot council tab loses its own history and priority-notes pages (the loot given now shows in the loot lists' log, the notes are edited at the item); old loot-list data is cleaned up on its own; items in the lists can be linked and tried on.
Also in this version: a general wish list for every member (`Game/WishList.lua`, `UI/WishList.lua`), shown on the officers' dashboard and in the loot council's windows; the loot lists get the raids' trash drops (item IDs from foreverchanges.pro and wowhead.com).

## 2026-12-15 · version 2.3.1

The general wish list grouped by raid in the guild view (`UI/WishList.lua`); raid icons in the officers' dashboard and the loot log (`UI/OfficerDashboard.lua`, `UI/LootWish.lua`).

## 2026-12-15 · version 2.3.2

The places on the general wish list count per raid (`Game/WishList.lua`, `UI/WishList.lua`).

## 2026-12-15 · version 2.3.3

In the raid planner a loot-council line-up picks or creates its loot roster directly, and the DKP pool shows only when the raid uses DKP (`UI/TabRoster.lua`, `Game/LootWish.lua`); icons in the menus (`UI/Widgets.lua`, `UI/LootWish.lua`, `UI/TabRoster.lua`); the update notice in the chat comes at the login only (`UI/Main.lua`, `Core/Init.lua`).

## 2026-12-15 · version 2.3.4

A close button on the raid bar (`UI/DKPHud.lua`, `Locales/DKP.lua`); raid and dungeon events get the calendar's picture, and the event form no longer stays waiting (`Game/Events.lua`, `UI/TabEvents.lua`); the loot council demo keeps its drops apart from the items up (`Game/DKPDemo.lua`).

## 2026-12-17 · version 2.3.5

Inviting characters to an event by name, completed while typing (`UI/TabEvents.lua`, `Game/Events.lua`, `UI/Widgets.lua`, `Locales/DKP.lua`); the loot tables brought up to date, the Barrow Deeps bosses behind the Brooch of the Wardens included (`Core/LootTables.lua`; item IDs and boss names from thatsmybis.com, foreverchanges.pro and wowhead.com); icons no longer stay over the head rows of the lists (`UI/Widgets.lua`).

## 2026-12-19 · version 2.4.0

Raid check: consumables, class buffs, health and mana before the pull, with reports on a click and a demo (`Core/RaidCheck.lua`, `Game/RaidCheck.lua`, `UI/RaidCheck.lua`, `Locales/RaidCheck.lua`, `Core/RaidGroups.lua`, `Core/DKP.lua`, `UI/DKPHud.lua`; consumable spell IDs from wowsims.com); raid cooldown bars, off by default (`Core/RaidCooldowns.lua`, `Game/RaidCooldowns.lua`, `UI/RaidCooldowns.lua`); the talent trees of both specs on the character page (`UI/TalentView.lua`, `Core/Talents.lua`, `Game/Talents.lua`, `Game/Sync.lua`, `UI/CharacterPage.lua`, `Locales/Talents.lua`; how the client names the spec groups' configs and lays out the talents was learned from AltsForever by Kadmai, MIT License); private events with invitations (`Game/Events.lua`, `Game/EventRoles.lua`, `Game/EventDungeons.lua`, `UI/TabEvents.lua`, `Locales/DKP.lua`); every raid can be picked for an event, the officers' choice of raids is gone (`UI/TabManage.lua`, `Game/CustomFields.lua`); demo, commands and switches for these (`UI/DemoPanel.lua`, `Game/DKPDemo.lua`, `Core/Init.lua`, `UI/TabProfile.lua`).
