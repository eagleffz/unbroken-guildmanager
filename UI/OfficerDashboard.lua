-- The officers' dashboard: a tab of the main window only officers see (those who may edit DKP), and
-- /ugm offi. What came in since the last look and what is to do (Game/OfficerFeed.lua has the data):
--   tiles:    members (mains, online) - joined this week - left this week - open tasks - inactive -
--             promotions to check
--   sections: a main left the guild (its twinks, with what to do with each: make one the new main, mark
--             as a player of their own, whisper, remove) - the tasks - who joined and left -
--             new members (main or twink set?) - on the lowest rank for long - inactive players
-- What came in since the last look shows "new" until the tab is left.
local _, ns = ...

local UI = ns.UI
local W = ns.Widgets

local O = {}
UI.OfficerDashboard = O

local PAD, GAP = 12, 8
local MAX_LINES = 16
local ICON_ALERT = "|TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:14:14|t "
local TILES = { "TileMembers", "TileJoins", "TileLeaves", "TileTasks", "TileInactive", "TileProbation" }
local SECTIONS = { "MainLeft", "Tasks", "Feed", "Changes", "Newcomers", "Returners", "Probation", "Inactive", "Recruit", "Wishes" }

local view, lines

local function Short(name) return (tostring(name or "?"):match("^[^-]+")) end
local function Gray(text) return "|cff9a917f" .. text .. "|r" end
local function Colored(name, classFile)
  local hex = classFile and W.ClassHex and W.ClassHex(classFile) or "ffffffff"
  return "|c" .. hex .. Short(name) .. "|r"
end
local function Member(name) return ns.Roster.Find(name) end
local function ColoredMember(name)
  local m = Member(name)
  return Colored(name, m and m.classFile)
end
local function When(ts) return date(ns.L.DASH_DATE_LONG, ts or 0) end

local function Say(ok, why)
  if ok then return end
  local text = ns.L["TWINK_ERR_" .. tostring(why):upper()]
  ns.Print(text or tostring(why))
end

-- the rows a section can show; the last one says how many more there are
local function Cap(rows, title)
  if #rows <= lines then return rows end
  local kept, rest = {}, {}
  for i = 1, lines - 1 do kept[i] = rows[i] end
  for i = lines, #rows do rest[#rest + 1] = rows[i][1] end
  kept[lines] = { Gray(ns.L.OFD_MORE:format(#rows - lines + 1)), tip = { title, table.concat(rest, "\n") } }
  return kept
end

-- menus -------------------------------------------------------------------------------------------------

-- what can be done with a member: whisper, character page, twinks, promote, remove
local function MemberItems(m, opts)
  local L = ns.L
  opts = opts or {}
  local items = { { text = Colored(m.name, m.classFile), isTitle = true } }
  for _, extra in ipairs(opts.first or {}) do items[#items + 1] = extra end
  items[#items + 1] = { text = L.OFD_WHISPER, onClick = function() UI.Whisper(m.fullName or m.name) end }
  items[#items + 1] = { text = L.OFD_CHAR_PAGE, onClick = function() UI.ShowMember(m) end }
  if opts.twinks and UI.Twinks then
    items[#items + 1] = { text = L.OFD_SET_TWINKS, onClick = function() UI.Twinks.Open(m.name) end }
  end
  local rights = ns.Roster.Rights(m)
  if opts.promote and rights.promote then
    local nextRank = ns.Roster.NextRank and ns.Roster.NextRank(m, "promote") or "?"
    items[#items + 1] = { text = L.OFD_PROMOTE:format(nextRank), onClick = function()
      UI.Confirm(L.OFD_PROMOTE_CONFIRM:format(Colored(m.name, m.classFile), nextRank), UI.Action.Manage("promote", m),
        L.OFD_PROMOTE_BUTTON)
    end }
  end
  if rights.remove then
    items[#items + 1] = { text = "|cffff5a4a" .. L.OFD_REMOVE .. "|r", onClick = function() UI.ConfirmRemove(m) end }
  end
  return items
end

-- removes several members, one secure click each (UI/Commands.lua)
local function RemoveAll(names)
  local keys = {}
  for _, name in ipairs(names) do
    local m = Member(name)
    if m and ns.Roster.Rights(m).remove then keys[#keys + 1] = m.key end
  end
  if #keys > 0 then UI.RunBatch("remove", keys) end
  return #keys
end

local function MainLeftMenu(ev, anchor)
  local L, F = ns.L, ns.GameOfficerFeed
  local open = F.OpenAlts(ev)
  local items = { { text = Colored(ev.n, ev.c) .. " " .. Gray(L.OFD_LEFT_SHORT), isTitle = true } }
  for _, name in ipairs(open) do
    items[#items + 1] = { text = L.OFD_MAKE_MAIN:format(ColoredMember(name)), onClick = function()
      Say(F.MakeMain(ev, name))
    end }
  end
  if #open > 0 and ns.Roster.Can().remove then
    items[#items + 1] = { text = "|cffff5a4a" .. L.OFD_REMOVE_ALL:format(#open) .. "|r", onClick = function()
      UI.Confirm(L.OFD_REMOVE_ALL_CONFIRM:format(#open, Colored(ev.n, ev.c)), { run = function() RemoveAll(open) end },
        L.OFD_REMOVE_ALL_BUTTON, true)
    end }
  end
  items[#items + 1] = { text = L.OFD_DONE, onClick = function() F.Done(ev) end }
  W.OpenMenu(anchor, items, 240)
end

local function AltMenu(ev, name, anchor)
  local L, F = ns.L, ns.GameOfficerFeed
  local m = Member(name)
  if not m then return end
  local first = {
    { text = L.OFD_MAKE_MAIN_REST, onClick = function() Say(F.MakeMain(ev, name)) end },
    { text = L.OFD_MAKE_SOLO, onClick = function() Say(F.MakeSolo(name)) end },
  }
  W.OpenMenu(anchor, MemberItems(m, { first = first, twinks = true }), 240)
end

-- filling -----------------------------------------------------------------------------------------------

local STATE_COLOR = { main = "4ce64c", solo = "4ce64c", linked = "4ce64c", gone = "9a917f", open = "ffd100" }

local function AltRight(state, other)
  local L = ns.L
  local text = state == "linked" and L.OFD_ALT_LINKED:format(Short(other)) or L["OFD_ALT_" .. state:upper()]
  return "|cff" .. (STATE_COLOR[state] or "ffffff") .. text .. "|r"
end

local function HowText(ev)
  local L = ns.L
  if ev.how == "remove" then
    return ev.by and L.OFD_REMOVED_BY:format(Short(ev.by)) or L.OFD_REMOVED
  end
  return L.OFD_LEFT_SHORT
end

local function FillMainLeft()
  local L, F = ns.L, ns.GameOfficerFeed
  local rows = {}
  local list = F.OpenMainLeft()
  for _, ev in ipairs(list) do
    rows[#rows + 1] = { ICON_ALERT .. Colored(ev.n, ev.c) .. " " .. Gray(HowText(ev)), Gray(When(ev.ts)),
      tip = { ev.n, L.OFD_MAIN_LEFT_TIP:format(#(ev.alts or {}), ev.r or "?"), L.OFD_MAIN_LEFT_HINT },
      onClick = function(line) MainLeftMenu(ev, line) end }
    for _, name in ipairs(ev.alts or {}) do
      local state, other = F.AltState(name, ev.key)
      local m = Member(name)
      rows[#rows + 1] = { "    » " .. ColoredMember(name) .. (m and Gray(" " .. (m.level or "")) or ""),
        AltRight(state, other),
        tip = { Short(name), L.OFD_ALT_TIP:format(Short(ev.n)), state ~= "gone" and L.OFD_ALT_HINT or nil },
        onClick = function(line) AltMenu(ev, name, line) end }
    end
  end
  if #rows == 0 then rows[1] = { "|cff4ce64c" .. L.OFD_NO_MAIN_LEFT .. "|r", tip = { L.OFD_MAIN_LEFT, L.OFD_MAIN_LEFT_ABOUT } } end
  view.MainLeft:Fill(Cap(rows, L.OFD_MAIN_LEFT))
  view.MainLeft.Note:SetText(#list > 0 and ("|cffff5a4a" .. #list .. "|r") or "")
end

local function FeedLine(ev)
  local L = ns.L
  local name = Colored(ev.n, ev.c)
  if ev.k == "join" then
    local text = "|cff4ce64c+|r " .. name .. " " .. Gray(L.OFD_JOINED)
    if ev.bl then text = text .. "  |cffff5a4a" .. L.OFD_ON_BLACKLIST .. "|r" end
    return text
  end
  local text = "|cffff5a4a-|r " .. name .. " " .. Gray(HowText(ev))
  if ev.k == "mainLeft" then
    text = text .. "  |cffffd100" .. L.OFD_WAS_MAIN:format(#(ev.alts or {})) .. "|r"
  elseif ev.main then
    text = text .. Gray("  " .. L.OFD_WAS_TWINK:format(Short(ev.main)))
  end
  return text
end

local function FillFeed()
  local L, F = ns.L, ns.GameOfficerFeed
  local rows = {}
  for _, ev in ipairs(F.Events()) do
    if F.IsComing(ev) then
      local new = F.IsNew(ev)
      local right = (new and ("|cffffd100" .. L.OFD_NEW .. "|r  ") or "") .. Gray(When(ev.ts))
      local detail = L.OFD_FEED_TIP:format(ev.l or "?", ev.r or "?")
      local closed = ev.done and ev.db and L.OFD_DONE_BY:format(Short(ev.db)) or nil
      rows[#rows + 1] = { FeedLine(ev), right, tip = { Short(ev.n), detail, closed or date(L.DASH_DATE_LONG, ev.ts or 0) } }
    end
  end
  if #rows == 0 then rows[1] = { Gray(L.OFD_NO_FEED), tip = { L.OFD_FEED, L.OFD_FEED_ABOUT } } end
  view.Feed:Fill(Cap(rows, L.OFD_FEED))
  local unseen = F.Unseen()
  view.Feed.Note:SetText(unseen > 0 and ("|cffffd100" .. L.OFD_NEW_COUNT:format(unseen) .. "|r") or "")
end

local NEW_STATE = { main = "4ce64c", alt = "4ce64c", none = "ffd100" }

local function FillNewcomers()
  local L, F = ns.L, ns.GameOfficerFeed
  local rows = {}
  for _, item in ipairs(F.Newcomers()) do
    local m = item.m
    local state = item.state == "alt" and L.OFD_NEW_ALT:format(Short(item.main)) or L["OFD_NEW_" .. item.state:upper()]
    rows[#rows + 1] = { Colored(m.name, m.classFile) .. Gray(" " .. (m.level or "") .. "  " .. L.OFD_DAYS_AGO:format(item.days)),
      "|cff" .. NEW_STATE[item.state] .. state .. "|r",
      tip = { Short(m.name), L.OFD_NEWCOMER_TIP:format(m.rank or "?"), L.OFD_ROW_HINT },
      onClick = function(line) W.OpenMenu(line, MemberItems(m, { twinks = true }), 220) end }
  end
  if #rows == 0 then rows[1] = { Gray(L.OFD_NO_NEWCOMERS:format(F.NEW_DAYS)) } end
  view.Newcomers:Fill(Cap(rows, L.OFD_NEWCOMERS))
  view.Newcomers.Note:SetText(Gray(L.OFD_DAYS_WINDOW:format(F.NEW_DAYS)))
end

local function FillProbation()
  local L, F = ns.L, ns.GameOfficerFeed
  local rows = {}
  for _, item in ipairs(F.Probation()) do
    local m = item.m
    rows[#rows + 1] = { Colored(m.name, m.classFile) .. Gray(" " .. (m.level or "") .. "  " .. (m.rank or "")),
      "|cffffd100" .. L.OFD_SINCE_DAYS:format(item.days) .. "|r",
      tip = { Short(m.name), L.OFD_PROBATION_TIP:format(m.rank or "?", item.days), L.OFD_ROW_HINT },
      onClick = function(line) W.OpenMenu(line, MemberItems(m, { promote = true }), 220) end }
  end
  if #rows == 0 then rows[1] = { Gray(L.OFD_NO_PROBATION:format(F.PROBATION_DAYS)), tip = { L.OFD_PROBATION, L.OFD_PROBATION_ABOUT:format(F.PROBATION_DAYS) } } end
  view.Probation:Fill(Cap(rows, L.OFD_PROBATION))
  view.Probation.Note:SetText(Gray(L.OFD_DAYS_WINDOW_MIN:format(F.PROBATION_DAYS)))
end

local function InactiveMenu(fam, anchor)
  local L = ns.L
  local names = {}
  for _, c in ipairs(fam.chars) do names[#names + 1] = c.name end
  local first = {}
  if #names > 1 and ns.Roster.Can().remove then
    first[1] = { text = "|cffff5a4a" .. L.OFD_REMOVE_FAMILY:format(#names) .. "|r", onClick = function()
      UI.Confirm(L.OFD_REMOVE_FAMILY_CONFIRM:format(#names, Colored(fam.m.name, fam.m.classFile), fam.days),
        { run = function() RemoveAll(names) end }, L.OFD_REMOVE_ALL_BUTTON, true)
    end }
  end
  W.OpenMenu(anchor, MemberItems(fam.m, { first = first }), 240)
end

local function FillInactive()
  local L, F = ns.L, ns.GameOfficerFeed
  local rows = {}
  for _, fam in ipairs(F.Inactive()) do
    local m = fam.m
    local twinks = #fam.chars > 1 and Gray("  " .. L.OFD_PLUS_TWINKS:format(#fam.chars - 1)) or ""
    local names = {}
    for _, c in ipairs(fam.chars) do names[#names + 1] = Colored(c.name, c.classFile) end
    rows[#rows + 1] = { Colored(m.name, m.classFile) .. Gray(" " .. (m.rank or "")) .. twinks,
      "|cffff9933" .. L.OFD_SINCE_DAYS:format(fam.days) .. "|r",
      tip = { Short(m.name), table.concat(names, ", "), L.OFD_ROW_HINT },
      onClick = function(line) InactiveMenu(fam, line) end }
  end
  if #rows == 0 then rows[1] = { "|cff4ce64c" .. L.OFD_NO_INACTIVE:format(F.INACTIVE_DAYS) .. "|r" } end
  view.Inactive:Fill(Cap(rows, L.OFD_INACTIVE))
  view.Inactive.Note:SetText(Gray(L.OFD_DAYS_WINDOW_MIN:format(F.INACTIVE_DAYS)))
end

-- rank changes (who did it, when the event log says) and note changes
local function FillChanges()
  local L, F = ns.L, ns.GameOfficerFeed
  local rows = {}
  for _, ev in ipairs(F.Changes()) do
    local new = F.IsNew(ev) and ("|cffffd100" .. L.OFD_NEW .. "|r  ") or ""
    local text, tip
    if ev.k == "rank" then
      local color = ev.up and "4ce64c" or "ff9933"
      text = Colored(ev.n, ev.c) .. "  " .. Gray(ev.from or "?") .. " |cff" .. color .. "» " .. (ev.to or "?") .. "|r"
      tip = { Short(ev.n), (ev.up and L.OFD_PROMOTED or L.OFD_DEMOTED):format(ev.from or "?", ev.to or "?"),
        ev.by and L.OFD_CHANGED_BY:format(Short(ev.by)) or L.OFD_CHANGED_BY_UNKNOWN }
    else
      local which = ev.f == "off" and L.OFD_NOTE_OFFICER or L.OFD_NOTE_PUBLIC
      text = Colored(ev.n, ev.c) .. "  " .. Gray(which .. ":") .. " " .. (ev.to ~= "" and ev.to or Gray(L.OFD_NOTE_EMPTY))
      tip = { Short(ev.n) .. "  ·  " .. which, L.OFD_NOTE_FROM_TO:format(ev.from ~= "" and ev.from or "-", ev.to ~= "" and ev.to or "-") }
    end
    rows[#rows + 1] = { text, new .. Gray(When(ev.ts)), tip = tip }
  end
  if #rows == 0 then rows[1] = { Gray(L.OFD_NO_CHANGES), tip = { L.OFD_CHANGES, L.OFD_CHANGES_ABOUT } } end
  view.Changes:Fill(Cap(rows, L.OFD_CHANGES))
  view.Changes.Note:SetText("")
end

-- who came back after a long time away: greet them, plan them in again
local function FillReturners()
  local L, F = ns.L, ns.GameOfficerFeed
  local rows = {}
  for _, ev in ipairs(F.Returners()) do
    local m = Member(ev.n)
    if m then
      local first = { { text = "|cff4ce64c" .. L.OFD_GREETED .. "|r", onClick = function() F.Done(ev) end } }
      if UI.RaidGroups then first[2] = { text = L.RG_TITLE, onClick = function() UI.RaidGroups.Show() end } end
      rows[#rows + 1] = { Colored(m.name, m.classFile) .. Gray(" " .. (m.level or "") .. "  " .. L.OFD_BACK_AFTER:format(ev.days or 0)),
        Gray(When(ev.ts)),
        tip = { Short(m.name), L.OFD_BACK_TIP:format(ev.days or 0), L.OFD_ROW_HINT },
        onClick = function(line) W.OpenMenu(line, MemberItems(m, { first = first }), 220) end }
    end
  end
  if #rows == 0 then rows[1] = { Gray(L.OFD_NO_RETURNERS), tip = { L.OFD_RETURNERS, L.OFD_RETURNERS_ABOUT:format(F.INACTIVE_DAYS, F.NEW_DAYS) } } end
  view.Returners:Fill(Cap(rows, L.OFD_RETURNERS))
  view.Returners.Note:SetText(Gray(L.OFD_DAYS_WINDOW:format(F.NEW_DAYS)))
end

local function NeedText(missing)
  local L = ns.L
  local parts = {}
  for _, role in ipairs({ "tank", "heal", "dps" }) do
    local n = missing[role] or 0
    if n > 0 then parts[#parts + 1] = n == 1 and L["EV_NEED_" .. role:upper() .. "_1"] or L["EV_NEED_" .. role:upper() .. "_N"]:format(n) end
  end
  return table.concat(parts, ", ")
end

-- what the raid groups lack in roles: whom to recruit
local function FillRecruit()
  local L, F = ns.L, ns.GameOfficerFeed
  local rows = {}
  for _, item in ipairs(F.Recruiting()) do
    local g = item.group
    local raidName = ns.GameRaidGroups.RaidName and ns.GameRaidGroups.RaidName(g)
    local count = #(g.members or {})
    local classes = {}
    for classFile, n in pairs(item.have.classes or {}) do
      local name = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFile] or classFile
      classes[#classes + 1] = Colored(name, classFile) .. " " .. n
    end
    table.sort(classes)
    local need = NeedText(item.missing)
    rows[#rows + 1] = { (g.name or "?") .. (raidName and Gray("  " .. raidName) or ""),
      (count >= item.size and "|cff4ce64c" or "|cffffd100") .. count .. "/" .. item.size .. "|r",
      tip = { g.name or "?", #classes > 0 and table.concat(classes, ", ") or L.OFD_RECRUIT_EMPTY, L.OFD_RECRUIT_HINT },
      onClick = function() UI.RaidGroups.Show(g.id) end }
    rows[#rows + 1] = { "    » " .. (need ~= "" and ("|cffff9933" .. L.OFD_RECRUIT_MISSING:format(need) .. "|r")
      or ("|cff4ce64c" .. L.OFD_RECRUIT_FULL .. "|r")), "",
      tip = { g.name or "?", L.OFD_RECRUIT_ABOUT }, onClick = function() UI.RaidGroups.Show(g.id) end }
  end
  if #rows == 0 then rows[1] = { Gray(L.OFD_NO_RECRUIT), tip = { L.OFD_RECRUIT, L.OFD_RECRUIT_ABOUT } } end
  view.Recruit:Fill(Cap(rows, L.OFD_RECRUIT))
  view.Recruit.Note:SetText("")
end

-- the general wish lists (Game/WishList.lua): the most wanted items not got yet; a click opens them in the tab
local function FillWishes()
  local L, GW = ns.L, ns.GameWishList
  local rows = {}
  for _, it in ipairs(GW and GW.Items() or {}) do
    if it.n > 0 then
      local names = {}
      for _, w in ipairs(GW.Wishers(it.id)) do
        if not w.got then
          names[#names + 1] = ColoredMember(w.name) .. Gray(" #" .. w.rank)
            .. (w.level and (" " .. GW.LevelText(w.level)) or "")
        end
      end
      rows[#rows + 1] = { ns.LootTables.IconText(ns.LootTables.Where(it.id) or "", 14) .. ns.GameSR.Link(it.id), (it.bis > 0 and (GW.LevelText(1) .. " " .. it.bis .. "  ") or "") .. "|cffffd100" .. it.n .. "|r",
        tip = { ns.GameSR.Link(it.id), table.concat(names, ", "), L.OFD_WISH_HINT },
        onClick = function() UI.WishList.ShowItem(it.id) end }
    end
  end
  if #rows == 0 then rows[1] = { Gray(L.OFD_NO_WISHES), tip = { L.OFD_WISHES, L.OFD_WISHES_ABOUT } } end
  view.Wishes:Fill(Cap(rows, L.OFD_WISHES))
  view.Wishes.Note:SetText(Gray(L.OFD_WISHES_NOTE:format(GW and #GW.Players() or 0)))
end

-- DKP: negative balances, wipe requests waiting for this officer, officers on an old Guildmanager
local function DKPTasks(tasks)
  local L, F, G = ns.L, ns.GameOfficerFeed, ns.GameDKP
  local negative = F.NegativeDKP()
  if #negative > 0 then
    local lines = {}
    for i, item in ipairs(negative) do
      if i > 15 then break end
      lines[#lines + 1] = Short(item.m.name) .. ": " .. item.dkp .. " (" .. G.PoolName(item.pool) .. ")"
    end
    tasks[#tasks + 1] = { L.OFD_TASK_NEGATIVE, #negative, "ff9933", table.concat(lines, "\n"),
      onClick = function() UI.SelectTab("dkp") end }
  end
  if #(G.wipeAsks or {}) > 0 then
    tasks[#tasks + 1] = { L.OFD_TASK_WIPE, #G.wipeAsks, "ff5a4a", L.OFD_TASK_WIPE_TIP, onClick = function() UI.SelectTab("manage") end }
  end
  if G.wipeAsk then
    tasks[#tasks + 1] = { L.OFD_TASK_WIPE_MINE, 1, "ffd100",
      L.OFD_TASK_WIPE_MINE_TIP:format(#(G.wipeAsk.ok or {}), G.WIPE_NEED or 0),
      onClick = function() UI.SelectTab("manage") end }
  end
  local old = F.OutdatedOfficers()
  if #old > 0 then
    local lines = {}
    for _, item in ipairs(old) do lines[#lines + 1] = Short(item.m.name) .. ": " .. item.v end
    tasks[#tasks + 1] = { L.OFD_TASK_OUTDATED, #old, "ffd100", table.concat(lines, "\n") }
  end
end

-- the tasks: one line per kind, with how many; a click where it leads somewhere
local function Tasks()
  local L, F = ns.L, ns.GameOfficerFeed
  local tasks = {}
  local orphans = 0
  for _, ev in ipairs(F.OpenMainLeft()) do orphans = orphans + #F.OpenAlts(ev) end
  if orphans > 0 then
    tasks[#tasks + 1] = { L.OFD_TASK_ORPHANS, orphans, "ff5a4a", L.OFD_TASK_ORPHANS_TIP }
  end
  local listed = F.Blacklisted()
  if #listed > 0 then
    local names = {}
    for _, item in ipairs(listed) do names[#names + 1] = Short(item.m.name) end
    tasks[#tasks + 1] = { L.OFD_TASK_BLACKLIST, #listed, "ff5a4a", table.concat(names, ", "),
      onClick = function(line)
        local items = { { text = L.OFD_TASK_BLACKLIST, isTitle = true } }
        for _, item in ipairs(listed) do
          items[#items + 1] = { text = Colored(item.m.name, item.m.classFile), onClick = function() UI.ShowMember(item.m) end }
        end
        W.OpenMenu(line, items, 200)
      end }
  end
  local unassigned = 0
  for _, item in ipairs(F.Newcomers()) do
    if item.state == "none" then unassigned = unassigned + 1 end
  end
  if unassigned > 0 then tasks[#tasks + 1] = { L.OFD_TASK_UNASSIGNED, unassigned, "ffd100", L.OFD_TASK_UNASSIGNED_TIP } end
  local probation = #F.Probation()
  if probation > 0 then
    tasks[#tasks + 1] = { L.OFD_TASK_PROBATION, probation, "ffd100", L.OFD_PROBATION_ABOUT:format(F.PROBATION_DAYS) }
  end
  local inactive = #F.Inactive()
  if inactive > 0 then
    tasks[#tasks + 1] = { L.OFD_TASK_INACTIVE, inactive, "ff9933", L.OFD_TASK_INACTIVE_TIP:format(F.INACTIVE_DAYS) }
  end
  local back = #F.Returners()
  if back > 0 then tasks[#tasks + 1] = { L.OFD_TASK_RETURNERS, back, "4ce64c", L.OFD_TASK_RETURNERS_TIP } end
  DKPTasks(tasks)
  local unseen = F.Unseen()
  if unseen > 0 then
    tasks[#tasks + 1] = { L.OFD_TASK_UNSEEN, unseen, "ffd100", L.OFD_TASK_UNSEEN_TIP, onClick = function() F.MarkSeen() end }
  end
  return tasks
end

local function FillTasks(tasks)
  local L = ns.L
  local rows, total = {}, 0
  for _, task in ipairs(tasks) do
    total = total + task[2]
    rows[#rows + 1] = { task[1], "|cff" .. task[3] .. task[2] .. "|r", tip = { task[1], task[4] }, onClick = task.onClick }
  end
  if #rows == 0 then rows[1] = { "|cff4ce64c" .. L.OFD_ALL_DONE .. "|r" } end
  view.Tasks:Fill(Cap(rows, L.OFD_TASKS))
  view.Tasks.Note:SetText("")
  return total
end

local function SetTile(tile, value, sub, tip)
  tile.Value:SetText(value)
  tile.Sub:SetText(sub or "")
  tile.tip = tip
end

local function FillTiles(openTasks)
  local L, F = ns.L, ns.GameOfficerFeed
  local members = ns.Roster.Members()
  local mains, families, online = ns.GameTwinks.Mains(), {}, 0
  local players = 0
  for _, m in ipairs(members) do
    local head = mains[m.key] or m.key
    if not families[head] then
      families[head] = true
      players = players + 1
    end
    if m.online then online = online + 1 end
  end
  SetTile(view.TileMembers, #members .. Gray(" / " .. players), L.OFD_TILE_MEMBERS_SUB:format(online),
    { L.OFD_TILE_MEMBERS, L.OFD_TILE_MEMBERS_TIP })
  local joins, leaves = F.Counts(F.WEEK_DAYS)
  SetTile(view.TileJoins, "|cff4ce64c" .. joins .. "|r", L.OFD_DAYS_WINDOW:format(F.WEEK_DAYS), { L.OFD_TILE_JOINS, L.OFD_TILE_WEEK_TIP })
  SetTile(view.TileLeaves, (leaves > 0 and "|cffff5a4a" or "") .. leaves .. (leaves > 0 and "|r" or ""),
    L.OFD_DAYS_WINDOW:format(F.WEEK_DAYS), { L.OFD_TILE_LEAVES, L.OFD_TILE_WEEK_TIP })
  SetTile(view.TileTasks, openTasks > 0 and ("|cffffd100" .. openTasks .. "|r") or "|cff4ce64c0|r",
    openTasks > 0 and L.OFD_TILE_TASKS_SUB or L.OFD_ALL_DONE, { L.OFD_TILE_TASKS, L.OFD_TILE_TASKS_TIP })
  SetTile(view.TileInactive, #F.Inactive(), L.OFD_DAYS_WINDOW_MIN:format(F.INACTIVE_DAYS),
    { L.OFD_INACTIVE, L.OFD_TASK_INACTIVE_TIP:format(F.INACTIVE_DAYS) })
  SetTile(view.TileProbation, #F.Probation(), L.OFD_DAYS_WINDOW_MIN:format(F.PROBATION_DAYS),
    { L.OFD_PROBATION, L.OFD_PROBATION_ABOUT:format(F.PROBATION_DAYS) })
end

local function FillHeader()
  local L, F = ns.L, ns.GameOfficerFeed
  local seen = F.Seen()
  local joins, leaves = 0, 0
  for _, ev in ipairs(F.Events()) do
    if (ev.ts or 0) > seen and F.IsComing(ev) then
      if ev.k == "join" then joins = joins + 1 else leaves = leaves + 1 end
    end
  end
  if seen <= 0 then
    view.Sub:SetText(Gray(L.OFD_SUB_FIRST))
  elseif joins + leaves == 0 then
    view.Sub:SetText(Gray(L.OFD_SUB_NOTHING:format(date(L.DASH_DATE_LONG, seen))))
  else
    view.Sub:SetText(L.OFD_SUB_NEWS:format(date(L.DASH_DATE_LONG, seen), joins, leaves))
  end
end

function O.Refresh()
  if not (view and view:IsVisible()) then return end
  lines = view.lines or 4
  local openTasks = 0
  ns.GameOfficerFeed.Thresholds()
  local ok, err = pcall(function()
    FillHeader()
    openTasks = FillTasks(Tasks())
    FillMainLeft()
    FillFeed()
    FillTiles(openTasks)
  end)
  if not ok and ns.Debug then ns.Debug("officer dashboard: " .. tostring(err)) end
  -- each box on its own: one that fails leaves the others standing
  for _, fill in ipairs({ FillChanges, FillNewcomers, FillReturners, FillProbation, FillInactive, FillRecruit, FillWishes }) do
    local fine, why = pcall(fill)
    if not fine and ns.Debug then ns.Debug("officer dashboard: " .. tostring(why)) end
  end
end

-- building ----------------------------------------------------------------------------------------------

local function Layout(v)
  local w, h = v:GetWidth(), v:GetHeight()
  if not w or w < 200 or not h or h < 200 then return end
  local inner = w - 2 * PAD
  local tw = math.floor((inner - (#TILES - 1) * GAP) / #TILES)
  local ty = -60
  for i, key in ipairs(TILES) do
    local tile = v[key]
    tile:ClearAllPoints()
    tile:SetPoint("TOPLEFT", PAD + (i - 1) * (tw + GAP), ty)
    tile:SetSize(tw, 58)
  end
  local top = ty - 58 - GAP
  -- (ten boxes: four columns; the last row has two)
  local cols = #SECTIONS > 9 and 4 or 3
  local rowsN = math.ceil(#SECTIONS / cols)
  local sw = math.floor((inner - (cols - 1) * GAP) / cols)
  local sh = math.floor((h + top - PAD - (rowsN - 1) * GAP) / rowsN)
  for i, key in ipairs(SECTIONS) do
    local box = v[key]
    local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", PAD + col * (sw + GAP), top - row * (sh + GAP))
    box:SetSize(sw, sh)
  end
  v.lines = math.max(2, math.min(MAX_LINES, math.floor((sh - 30) / 17)))
end

local function Build(panel)
  local L = ns.L
  local D = UI.Dashboard
  local v = ns.CreateFrame("Frame", nil, panel)
  ns.On("WISHLIST", function() O.Refresh() end)
  v:SetPoint("TOPLEFT", 0, -2)
  v:SetPoint("BOTTOMRIGHT", 0, 0)
  view = v
  v.Icon = v:CreateTexture(nil, "ARTWORK")
  v.Icon:SetSize(38, 38)
  v.Icon:SetPoint("TOPLEFT", PAD, -PAD)
  v.Icon:SetTexture("Interface\\Icons\\INV_Misc_Note_06")
  v.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  v.Title = W.Text(v, "GameFontNormalLarge", L.OFD_TITLE)
  v.Title:SetPoint("TOPLEFT", v.Icon, "TOPRIGHT", 10, -2)
  v.Sub = W.Text(v, "GameFontHighlightSmall")
  v.Sub:SetPoint("TOPLEFT", v.Title, "BOTTOMLEFT", 0, -4)
  v.Seen = W.Button(v, L.OFD_MARK_SEEN, function() ns.GameOfficerFeed.MarkSeen() end, 120, { small = true, maxWidth = 160 })
  v.Seen:SetPoint("TOPRIGHT", -PAD, -18)
  W.Tooltip(v.Seen, L.OFD_MARK_SEEN, L.OFD_MARK_SEEN_TIP)
  -- every demo in one small window (UI/DemoPanel.lua)
  v.Demo = W.Button(v, L.OFD_DEMO, function() UI.DemoPanel.Toggle() end, 110, { small = true })
  v.Demo:SetPoint("RIGHT", v.Seen, "LEFT", -8, 0)
  W.Tooltip(v.Demo, L.OFD_DEMO, L.OFD_DEMO_TIP)
  local tileLabels = { L.OFD_TILE_MEMBERS, L.OFD_TILE_JOINS, L.OFD_TILE_LEAVES, L.OFD_TILE_TASKS, L.OFD_INACTIVE, L.OFD_PROBATION }
  for i, key in ipairs(TILES) do v[key] = D.Tile(v, 0, 0, 10, 58, tileLabels[i]) end
  local titles = { L.OFD_MAIN_LEFT, L.OFD_TASKS, L.OFD_FEED, L.OFD_CHANGES, L.OFD_NEWCOMERS, L.OFD_RETURNERS,
    L.OFD_PROBATION, L.OFD_INACTIVE, L.OFD_RECRUIT, L.OFD_WISHES }
  for i, key in ipairs(SECTIONS) do v[key] = D.Section(v, titles[i], 0, 0, 10, 10, MAX_LINES) end
  v.lines = 4
  v:SetScript("OnSizeChanged", function(self)
    Layout(self)
    O.Refresh()
  end)
  v:SetScript("OnShow", function(self)
    Layout(self)
    O.Refresh()
  end)
  -- leaving the tab: what was new has been seen
  v:SetScript("OnHide", function() ns.SafeCall(ns.GameOfficerFeed.MarkSeen) end)
  Layout(v)
  return { Refresh = function() O.Refresh() end }
end

local function Allowed() return ns.GameDKP.CanEdit() == true end

-- /ugm offi
function O.Open()
  if not Allowed() then
    ns.Print(ns.L.OFD_ONLY_OFFICERS)
  elseif UI.IsShown() then
    UI.SelectTab("officers")
  else
    ns.Print(ns.L.OFD_OPEN_HINT)
  end
end

UI.RegisterTab("officers", 10.79, "OFD_TAB", Build, nil, Allowed)

for _, event in ipairs({ "OFFICER_FEED", "ROSTER", "TWINKS", "FAMILY", "BLACKLIST", "DKP", "DKP_WIPE_ASK", "USERS", "RAIDLOG" }) do
  ns.On(event, function() O.Refresh() end)
end
