-- CSV export. WoW cannot write files: the CSV text goes into a window, selected, to copy (Ctrl+C) and
-- paste into a spreadsheet or a text file. The separator is ";" where a spreadsheet takes "," as the decimal
-- point's partner (German and most European clients), else ",".
--
--   UI.Export.Show(title, header, rows)  rows = { { field, ... }, ... }
--   UI.Export.Standings(pool), .AllStandings(), .Ledger(entries), .Raid(entry), .Group(group),
--   .Members(list) - the exports of the DKP tab, the raid groups window, the member list and the raid end
local _, ns = ...
local UI, W = ns.UI, ns.Widgets

local Export = {}
UI.Export = Export

local COMMA_LOCALES = { enUS = true, enGB = true, koKR = true, zhCN = true, zhTW = true }
function Export.Separator()
  local locale = GetLocale and GetLocale() or "enUS"
  return COMMA_LOCALES[locale] and "," or ";"
end

-- Plain text of a field: no colors, links as their name, no icons
local function Plain(value)
  if value == nil then return "" end
  local text = tostring(value)
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  text = text:gsub("|H.-|h%[?(.-)%]?|h", "%1")
  text = text:gsub("|T.-|t", ""):gsub("|A.-|a", "")
  text = text:gsub("||", "|")
  return (text:match("^%s*(.-)%s*$"))
end
Export.Plain = Plain

local function Field(value, sep)
  local text = Plain(value)
  if text:find(sep, 1, true) or text:find('"', 1, true) or text:find("[\r\n]") then
    text = '"' .. text:gsub('"', '""') .. '"'
  end
  return text
end

-- The CSV text of a header and rows
function Export.CSV(header, rows)
  local sep = Export.Separator()
  local lines = {}
  local function Line(fields)
    local out = {}
    for i = 1, #fields do out[i] = Field(fields[i], sep) end
    lines[#lines + 1] = table.concat(out, sep)
  end
  Line(header)
  for _, row in ipairs(rows) do Line(row) end
  return table.concat(lines, "\n")
end

local function Date(ts) return ts and date("%Y-%m-%d %H:%M", ts) or "" end

-- the window ---------------------------------------------------------------------------------------------

local win
local function Build()
  local L = ns.L
  win = ns.Pad.Popup(W.Box(UIParent, 0.06, 0.96))
  win:SetFrameStrata("DIALOG")
  win:SetSize(640, 420)
  win:SetPoint("CENTER")
  win:EnableMouse(true)
  win:SetMovable(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", win.StopMovingOrSizing)
  win:SetClampedToScreen(true)
  win.Title = W.Text(win, "GameFontNormal")
  win.Title:SetPoint("TOPLEFT", 14, -12)
  win.Hint = W.Text(win, "GameFontDisableSmall", L.EXPORT_HINT)
  win.Hint:SetPoint("TOPLEFT", win.Title, "BOTTOMLEFT", 0, -4)
  win.Hint:SetPoint("RIGHT", -14, 0)
  win.Hint:SetJustifyH("LEFT")
  win.Scroll = W.InputArea(win)
  win.Scroll:SetPoint("TOPLEFT", 14, -50)
  win.Scroll:SetPoint("BOTTOMRIGHT", -34, 44)
  local box = win.Scroll.EditBox
  box:SetWidth(580)
  box:SetFontObject("GameFontHighlightSmall")
  -- typing must not change the text: put it back
  box:SetScript("OnTextChanged", function(self, user)
    if user and self:GetText() ~= win.text then self:SetText(win.text); self:HighlightText() end
  end)
  box:SetScript("OnEscapePressed", function() win:Hide() end)
  box:SetScript("OnKeyDown", function(_, key)
    if key == "C" and IsControlKeyDown() then C_Timer.After(0, function() ns.Print(L.EXPORT_COPIED) end) end
  end)
  win.SelectAll = W.Button(win, L.EXPORT_SELECT, function() box:SetFocus(); box:HighlightText() end, 120, { small = true })
  win.SelectAll:SetPoint("BOTTOMLEFT", 14, 12)
  win.Count = W.Text(win, "GameFontDisableSmall")
  win.Count:SetPoint("LEFT", win.SelectAll, "RIGHT", 10, 0)
  win.Close = W.Button(win, L.EXPORT_CLOSE, function() win:Hide() end, 90, { small = true })
  win.Close:SetPoint("BOTTOMRIGHT", -14, 12)
  win:HookScript("OnHide", function() box:ClearFocus() end)
  _G.UnbrokenGMExportWindow = win
  tinsert(UISpecialFrames, "UnbrokenGMExportWindow")
end

-- Shows rows as CSV, all of it selected
function Export.Show(title, header, rows)
  if not win then Build() end
  local text = Export.CSV(header, rows or {})
  win.text = text
  win.Title:SetText(ns.L.EXPORT_TITLE:format(title or ""))
  win.Count:SetText(ns.L.EXPORT_ROWS:format(#(rows or {})))
  win:Show()
  win:Raise()
  local box = win.Scroll.EditBox
  box:SetText(text)
  box:SetCursorPosition(0)
  box:SetFocus()
  box:HighlightText()
end

-- the exports ----------------------------------------------------------------------------------------------

local function ClassText(classFile)
  local male = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
  return classFile and (male and male[classFile] or classFile) or ""
end

local function MemberInfo(name)
  local m = ns.GameDKP.Member(name)
  return m and ClassText(m.classFile) or "", m and m.rank or ""
end

local function StandingsRows(pool, rows)
  local book = ns.GameDKP.Standings(pool)
  local list = {}
  for _, rec in pairs(book) do list[#list + 1] = rec end
  table.sort(list, function(a, b) if a.dkp ~= b.dkp then return a.dkp > b.dkp end return a.name < b.name end)
  local poolName = ns.GameDKP.PoolName(pool)
  for _, rec in ipairs(list) do
    local class, rank = MemberInfo(rec.name)
    rows[#rows + 1] = { rec.name, class, rank, poolName, rec.dkp, rec.earned, rec.spent, rec.last and rec.last > 0 and Date(rec.last) or "" }
  end
end

local function StandingsHeader()
  local L = ns.L
  return { L.EXPORT_COL_NAME, L.EXPORT_COL_CLASS, L.EXPORT_COL_RANK, L.EXPORT_COL_POOL, "DKP", L.EXPORT_COL_EARNED, L.EXPORT_COL_SPENT, L.EXPORT_COL_LAST }
end

function Export.Standings(pool)
  local rows = {}
  StandingsRows(pool, rows)
  Export.Show(ns.L.EXPORT_STANDINGS .. " - " .. ns.GameDKP.PoolName(pool), StandingsHeader(), rows)
end

function Export.AllStandings()
  local rows = {}
  local pools = {}
  for pool in pairs(ns.GameDKP.AllPools()) do pools[#pools + 1] = pool end
  table.sort(pools, function(a, b) return ns.GameDKP.PoolName(a) < ns.GameDKP.PoolName(b) end)
  for _, pool in ipairs(pools) do StandingsRows(pool, rows) end
  Export.Show(ns.L.EXPORT_STANDINGS .. " - " .. ns.L.DKP_POOL_ALL, StandingsHeader(), rows)
end

local function KindText(e) return ns.L["DKP_KIND_" .. tostring(e.k):upper()] or e.k end

-- The ledger entries given (newest first as shown): one row each, the names joined
function Export.Ledger(entries, title)
  local L = ns.L
  local data = ns.GameDKP.Data()
  local _, undone = ns.GameDKP.Standings()
  local rows = {}
  for _, e in ipairs(entries or {}) do
    local amount = e.a
    if e.k == "loot" then amount = -(e.a or 0) elseif e.k == "decay" then amount = "-" .. (e.p or 0) .. "%" end
    local reason = e.r or ""
    if e.k == "undo" then
      local target = data and data.entries[e.u]
      reason = target and (target.r or KindText(target)) or ""
    end
    local pool = (e.k == "undo") and "" or (e.g == "*" and L.RESET_ALL or ns.GameDKP.PoolName(ns.DKP.Pool(e)))
    rows[#rows + 1] = { Date(e.ts), KindText(e), pool, table.concat(e.n or {}, ", "), amount or "", e.i or "", reason,
      e.by or "", undone and undone[e.id] and L.EXPORT_YES or "" }
  end
  Export.Show(title or L.DKP_LEDGER, { L.EXPORT_COL_DATE, L.EXPORT_COL_KIND, L.EXPORT_COL_POOL, L.EXPORT_COL_NAME,
    "DKP", L.EXPORT_COL_ITEM, L.EXPORT_COL_REASON, L.EXPORT_COL_BY, L.EXPORT_COL_UNDONE }, rows)
end

-- A raid that ran (its "raid" ledger entry): one row per player per entry in its time - who was there,
-- the DKP they got and the items they took - then a summary row per player
function Export.Raid(raidEntry)
  local L = ns.L
  local data = ns.GameDKP.Data()
  if not data or not raidEntry then return end
  local from, to = raidEntry.st or raidEntry.ts, raidEntry.ts
  local _, undone = ns.GameDKP.Standings()
  local rows, per, order = {}, {}, {}
  local function Person(name)
    local key = ns.Names.Key(name)
    if not per[key] then
      per[key] = { name = name, got = 0, paid = 0, items = 0 }
      order[#order + 1] = key
    end
    return per[key]
  end
  for _, name in ipairs(raidEntry.n or {}) do
    Person(name)
    local class = MemberInfo(name)
    rows[#rows + 1] = { Date(from), L.EXPORT_ATTENDED, name, class, "", "", raidEntry.r or "" }
  end
  for _, e in ipairs(ns.DKP.Sorted(data)) do
    if e.ts >= from and e.ts <= to + 5 and not undone[e.id] and (e.k == "award" or e.k == "adjust" or e.k == "loot") then
      for _, name in ipairs(e.n or {}) do
        local p = Person(name)
        local class = MemberInfo(name)
        if e.k == "loot" then
          p.paid, p.items = p.paid + (e.a or 0), p.items + 1
          rows[#rows + 1] = { Date(e.ts), KindText(e), name, class, -(e.a or 0), e.i or "", e.r or "" }
        else
          p.got = p.got + (e.a or 0)
          rows[#rows + 1] = { Date(e.ts), KindText(e), name, class, e.a or 0, "", e.r or "" }
        end
      end
    end
  end
  for _, key in ipairs(order) do
    local p = per[key]
    rows[#rows + 1] = { Date(to), L.EXPORT_SUMMARY, p.name, (MemberInfo(p.name)), p.got - p.paid, p.items > 0 and L.EXPORT_ITEMS:format(p.items) or "",
      L.EXPORT_SUMMARY_LINE:format(p.got, p.paid) }
  end
  Export.Show(L.EXPORT_RAID:format(raidEntry.r or L.HUD_RAID, Date(from)), { L.EXPORT_COL_DATE, L.EXPORT_COL_KIND,
    L.EXPORT_COL_NAME, L.EXPORT_COL_CLASS, "DKP", L.EXPORT_COL_ITEM, L.EXPORT_COL_REASON }, rows)
end

-- A planned raid group: its members with role, class, level and their DKP in the group's pool
function Export.Group(group)
  local L = ns.L
  if not group then return end
  local rows = {}
  for _, entry in ipairs(group.members or {}) do
    local m = ns.GameDKP.Member(entry.n)
    rows[#rows + 1] = { entry.n, L["RG_ROLE_" .. tostring(entry.r):upper()] or entry.r or "", m and ClassText(m.classFile) or "",
      m and m.level or "", m and m.key and (UI.TalentSpec(m) or {}).name or "", ns.GameDKP.Balance(entry.n, group.id) }
  end
  Export.Show(group.name .. (group.when and (" (" .. group.when .. ")") or ""), { L.EXPORT_COL_NAME, L.EXPORT_COL_ROLE,
    L.EXPORT_COL_CLASS, L.EXPORT_COL_LEVEL, L.EXPORT_COL_SPEC, "DKP" }, rows)
end

-- Members as the member list shows them now (its filters): the base fields, then the plugin columns
-- (ext = { { title, text = function(m) } })
function Export.Members(list, ext)
  local L = ns.L
  local header = { L.EXPORT_COL_NAME, L.EXPORT_COL_LEVEL, L.EXPORT_COL_CLASS, L.EXPORT_COL_RANK, L.EXPORT_COL_ZONE,
    L.EXPORT_COL_ONLINE, L.EXPORT_COL_NOTE, L.EXPORT_COL_OFFICERNOTE }
  for _, col in ipairs(ext or {}) do header[#header + 1] = col.title end
  local rows = {}
  for _, m in ipairs(list or {}) do
    local seen = m.online and L.EXPORT_ONLINE_NOW or (m.daysOffline and ("%.1f"):format(m.daysOffline)) or ""
    local row = { m.name, m.level or "", ClassText(m.classFile), m.rank or "", m.zone or "", seen, m.note or "", m.officerNote or "" }
    for _, col in ipairs(ext or {}) do row[#row + 1] = col.text(m) or "" end
    rows[#rows + 1] = row
  end
  Export.Show(L.EXPORT_MEMBERS, header, rows)
end

-- The newest raid in the ledger (not undone), nil without one
function Export.LastRaid()
  local data = ns.GameDKP.Data()
  if not data then return nil end
  local _, undone = ns.GameDKP.Standings()
  local list = ns.DKP.Sorted(data)
  for i = #list, 1, -1 do
    local e = list[i]
    if e.k == "raid" and not undone[e.id] then return e end
  end
  return nil
end

-- At a raid's end its export opens for the one who led it (settings.exportAfterRaid, on by default)
ns.On("DKP_RAID_LOGGED", function(entry)
  if ns.Settings().exportAfterRaid == false or type(entry) ~= "table" then return end
  Export.Raid(entry)
end)
