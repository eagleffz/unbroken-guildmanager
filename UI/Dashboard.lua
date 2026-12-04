-- The player dashboard: what matters for the next raid on one page, shown after the login (unless
-- switched off: settings.dashOnStart == false), from the button in the title bar and with /ugm dash.
--   the character (main spec, rank, raid-ready) - DKP, place in the pool, raid attendance, enchants -
--   the missing enchants and who enchants online - the next raids and the own raid group - the own items -
--   the officers' message board (Game/OfficerBoard.lua; officers write and take messages down here)
local _, ns = ...

local UI = ns.UI
local W = ns.Widgets

local D = {}
UI.Dashboard = D

local WIDTH, HEIGHT = 580, 452
local PAD, GAP = 12, 8
local ATTEND_DAYS = 28
-- the enchantable slots in the order of the character window (Core/Gear.lua Gear.ENCHANTABLE)
local SLOT_ORDER = { 1, 2, 15, 5, 9, 10, 7, 8, 16, 17 }
local SLOT_GLOBAL = { [1] = "HEADSLOT", [2] = "NECKSLOT", [15] = "BACKSLOT", [5] = "CHESTSLOT", [9] = "WRISTSLOT",
  [10] = "HANDSSLOT", [7] = "LEGSSLOT", [8] = "FEETSLOT", [16] = "MAINHANDSLOT", [17] = "SECONDARYHANDSLOT" }
local SECTION_LINES = 4

local frame

local function Short(name) return (tostring(name):match("^[^-]+")) end
local function Hex(classFile) return W.ClassHex and W.ClassHex(classFile) or "ffffffff" end -- (with the alpha: "ff" .. rrggbb)
local function Colored(name, classFile)
  if not name then return "" end
  return "|c" .. Hex(classFile) .. Short(name) .. "|r"
end
local function Gray(text) return "|cff9a917f" .. text .. "|r" end

-- the player as a roster member (a stand-in before the roster is in)
local function Me()
  local m = ns.Roster.Me()
  if m then return m end
  local name = ns.PlayerName()
  local _, classFile = UnitClass("player")
  return { name = name, key = ns.Names.Key(name), classFile = classFile, level = UnitLevel("player") }
end

local function SlotName(slot)
  local text = SLOT_GLOBAL[slot] and rawget(_G, SLOT_GLOBAL[slot])
  return type(text) == "string" and text or tostring(slot)
end

-- data ---------------------------------------------------------------------------------------------

-- place in the pool's standings (1 = most DKP), how many, the DKP of the first
local function Place(name, pool)
  local book = ns.GameDKP.Standings(pool)
  local list = {}
  for _, rec in pairs(book) do list[#list + 1] = rec end
  table.sort(list, function(a, b) return (a.dkp or 0) > (b.dkp or 0) end)
  local me = ns.Names.Key(name)
  for i, rec in ipairs(list) do
    if ns.Names.Key(rec.name or "") == me then return i, #list, list[1].dkp or 0 end
  end
  return nil, #list, list[1] and list[1].dkp or 0
end

-- the logged raids of the last ATTEND_DAYS days: the player's, all
local function Attendance(name)
  local G = ns.GameDKP
  local data = G.Data()
  if not data then return 0, 0 end
  local _, undone = G.Standings()
  local since, mine, all = ns.Now() - ATTEND_DAYS * 86400, 0, 0
  for _, e in pairs(data.entries or {}) do
    if e.k == "raid" and e.ts >= since and not undone[e.id] then
      all = all + 1
      for _, n in ipairs(e.n or {}) do
        if ns.Names.Same(n, name) then mine = mine + 1 break end
      end
    end
  end
  return mine, all
end

-- the items the player got, newest first (every pool, nothing undone)
local function MyLoot(name)
  local G = ns.GameDKP
  local data = G.Data()
  local list = {}
  if not data then return list end
  local _, undone = G.Standings()
  for _, e in pairs(data.entries or {}) do
    if e.k == "loot" and not undone[e.id] and e.n and e.n[1] and ns.Names.Same(e.n[1], name) then list[#list + 1] = e end
  end
  table.sort(list, function(a, b) return a.ts > b.ts end)
  return list
end

local function MyGear(m)
  local guild = ns.GuildData and ns.GuildData()
  local rec = guild and type(guild.gear) == "table" and guild.gear[m.key]
  return type(rec) == "table" and type(rec.items) == "table" and rec or nil
end

-- enchanters online (not the player), class-colored
local function Enchanters(me)
  local out = {}
  local profsOf = ns.TradeSkill and ns.TradeSkill.ProfsOf
  if not profsOf then return out end
  for _, m in ipairs(ns.Roster.Members() or {}) do
    if m.online and m.key ~= me.key then
      local ok, set = pcall(profsOf, m)
      if ok and set and set[333] then out[#out + 1] = Colored(m.name, m.classFile) end
    end
  end
  table.sort(out)
  return out
end

-- building ------------------------------------------------------------------------------------------

local function Section(parent, title, x, y, w, h)
  local box = W.Box(parent, 0.09, 0.45)
  box:SetPoint("TOPLEFT", x, y)
  box:SetSize(w, h)
  box.Title = W.Text(box, "GameFontNormal", title)
  box.Title:SetPoint("TOPLEFT", 10, -8)
  box.Note = W.Text(box, "GameFontDisableSmall")
  box.Note:SetPoint("TOPRIGHT", -10, -9)
  box.lines = {}
  for i = 1, SECTION_LINES do
    local line = ns.CreateFrame("Button", nil, box)
    line:SetPoint("TOPLEFT", 10, -26 - (i - 1) * 17)
    line:SetPoint("RIGHT", -10, 0)
    line:SetHeight(16)
    line:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    line.Right = W.Text(line, "GameFontHighlightSmall")
    line.Right:SetPoint("RIGHT")
    line.Right:SetJustifyH("RIGHT")
    line.Left = W.Text(line, "GameFontHighlightSmall")
    line.Left:SetPoint("LEFT")
    line.Left:SetPoint("RIGHT", line.Right, "LEFT", -6, 0)
    line.Left:SetJustifyH("LEFT")
    line.Left:SetWordWrap(false)
    line:SetScript("OnEnter", function(self)
      if not self.tip then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if self.link then
        GameTooltip:SetHyperlink(self.link)
      else
        GameTooltip:SetText(self.tip[1], 1, 0.82, 0)
        if self.tip[2] then GameTooltip:AddLine(self.tip[2], 1, 1, 1, true) end
        if self.tip[3] then GameTooltip:AddLine(self.tip[3], 0.6, 0.6, 0.6, true) end
      end
      GameTooltip:Show()
    end)
    line:SetScript("OnLeave", function() GameTooltip:Hide() end)
    box.lines[i] = line
  end
  -- fills the lines: { { left, right, tip = {title, text, hint}, link, onClick }, ... }
  function box:Fill(rows)
    for i, line in ipairs(self.lines) do
      local row = rows[i]
      line:SetShown(row ~= nil)
      if row then
        line.Left:SetText(row[1] or "")
        line.Right:SetText(row[2] or "")
        line.tip, line.link = row.tip, row.link
        line:SetScript("OnClick", row.onClick)
      end
    end
  end
  return box
end

local function Tile(parent, x, y, w, h, label)
  local box = W.Box(parent, 0.09, 0.45)
  box:SetPoint("TOPLEFT", x, y)
  box:SetSize(w, h)
  box.Label = W.Text(box, "GameFontDisableSmall", label)
  box.Label:SetPoint("TOPLEFT", 10, -7)
  box.Value = W.Text(box, "GameFontHighlightLarge")
  box.Value:SetPoint("TOPLEFT", 10, -22)
  box.Sub = W.Text(box, "GameFontDisableSmall")
  box.Sub:SetPoint("BOTTOMLEFT", 10, 7)
  box.Sub:SetPoint("RIGHT", -6, 0)
  box.Sub:SetJustifyH("LEFT")
  box.Sub:SetWordWrap(false)
  box:EnableMouse(true)
  box:SetScript("OnEnter", function(self)
    if not self.tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(self.tip[1], 1, 0.82, 0)
    GameTooltip:AddLine(self.tip[2], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  box:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return box
end

-- the box for a new message (officers)
local postBox
local function OpenPost()
  local L = ns.L
  if not postBox then
    postBox = ns.Pad.Popup(W.Box(UIParent, 0.06, 0.95))
    postBox:SetFrameStrata("DIALOG")
    postBox:SetSize(480, 124)
    postBox:SetPoint("CENTER", 0, 120)
    postBox:EnableMouse(true)
    postBox.Title = W.Text(postBox, "GameFontNormal", L.BOARD_POST_TITLE)
    postBox.Title:SetPoint("TOPLEFT", 14, -12)
    postBox.Edit = W.EditBox(postBox, 440)
    postBox.Edit:SetMaxLetters(ns.GameBoard.TEXT_MAX)
    postBox.Edit:SetPoint("TOPLEFT", 18, -38)
    postBox.Count = W.Text(postBox, "GameFontDisableSmall")
    postBox.Count:SetPoint("TOPRIGHT", postBox.Edit, "BOTTOMRIGHT", 0, -4)
    postBox.Edit:HookScript("OnTextChanged", function(self)
      postBox.Count:SetText(#(self:GetText() or "") .. " / " .. ns.GameBoard.TEXT_MAX)
    end)
    local function Send()
      local ok, why = ns.GameBoard.Post(postBox.Edit:GetText() or "")
      if ok then
        postBox:Hide()
      elseif why ~= "empty" then
        ns.Print(L["TWINK_ERR_" .. tostring(why):upper()] or tostring(why))
      end
    end
    postBox.Edit:SetScript("OnEnterPressed", Send)
    postBox.Edit:SetScript("OnEscapePressed", function() postBox:Hide() end)
    postBox.Send = W.Button(postBox, L.BOARD_SEND, Send, 110, { small = true })
    postBox.Send:SetPoint("BOTTOMRIGHT", postBox, "BOTTOM", -4, 12)
    postBox.Cancel = W.Button(postBox, L.CANCEL, function() postBox:Hide() end, 110, { small = true })
    postBox.Cancel:SetPoint("BOTTOMLEFT", postBox, "BOTTOM", 4, 12)
    postBox:HookScript("OnHide", function() postBox.Edit:ClearFocus() end)
    _G.UnbrokenGMBoardPost = postBox
    tinsert(UISpecialFrames, "UnbrokenGMBoardPost")
  end
  postBox:Show()
  postBox:Raise()
  postBox.Edit:SetText("")
  postBox.Edit:SetFocus()
end

local function Build()
  local L = ns.L
  frame = W.Box(UIParent, 0.06, 0.9)
  frame:SetFrameStrata("HIGH")
  frame:SetToplevel(true)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint(1)
    ns.Settings().dashPoint = { point, relPoint, x, y }
  end)
  local saved = ns.Settings().dashPoint
  if type(saved) == "table" and saved[1] then
    frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
  else
    frame:SetPoint("CENTER", 0, 60)
  end
  local close = ns.CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  _G.UnbrokenGMDashboard = frame
  tinsert(UISpecialFrames, "UnbrokenGMDashboard")

  -- the character
  frame.ClassIcon = frame:CreateTexture(nil, "ARTWORK")
  frame.ClassIcon:SetSize(38, 38)
  frame.ClassIcon:SetPoint("TOPLEFT", PAD, -PAD)
  frame.Name = W.Text(frame, "GameFontNormalLarge")
  frame.Name:SetPoint("TOPLEFT", frame.ClassIcon, "TOPRIGHT", 10, -2)
  frame.Sub = W.Text(frame, "GameFontDisableSmall")
  frame.Sub:SetPoint("TOPLEFT", frame.Name, "BOTTOMLEFT", 0, -4)
  frame.Ready = W.Text(frame, "GameFontNormal")
  frame.Ready:SetPoint("TOPRIGHT", -36, -18)

  -- the tiles
  local inner = WIDTH - 2 * PAD
  local tw = math.floor((inner - 3 * GAP) / 4)
  local ty = -60
  frame.TileDKP = Tile(frame, PAD, ty, tw, 58, L.DASH_DKP)
  frame.TilePlace = Tile(frame, PAD + (tw + GAP), ty, tw, 58, L.DASH_PLACE)
  frame.TileRaids = Tile(frame, PAD + 2 * (tw + GAP), ty, tw, 58, L.DASH_ATTEND)
  frame.TileEnchants = Tile(frame, PAD + 3 * (tw + GAP), ty, tw, 58, L.DASH_ENCHANTS)

  -- the sections, two by two
  local sw = math.floor((inner - GAP) / 2)
  local sh = 104
  local y1, y2 = ty - 58 - GAP, ty - 58 - GAP - sh - GAP
  frame.Enchants = Section(frame, L.DASH_MISSING, PAD, y1, sw, sh)
  frame.Raids = Section(frame, L.DASH_NEXT_RAIDS, PAD + sw + GAP, y1, sw, sh)
  frame.Items = Section(frame, L.DASH_ITEMS, PAD, y2, sw, sh)
  frame.Board = Section(frame, L.BOARD_TITLE, PAD + sw + GAP, y2, sw, sh)
  frame.Board.Note:Hide()
  frame.Board.New = W.Button(frame.Board, L.BOARD_NEW, OpenPost, 60, { small = true, maxWidth = 90 })
  frame.Board.New:SetHeight(18)
  frame.Board.New:SetPoint("TOPRIGHT", -6, -4)
  W.Tooltip(frame.Board.New, L.BOARD_NEW, L.BOARD_NEW_TIP)

  -- the foot: show after the login, and the ways on
  local check = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate"))
  check:SetSize(22, 22)
  check:SetPoint("BOTTOMLEFT", PAD - 2, 10)
  check:SetScript("OnClick", function(self) ns.Settings().dashOnStart = self:GetChecked() and true or false end)
  frame.OnStart = check
  local label = W.Text(frame, "GameFontDisableSmall", L.DASH_ON_START)
  label:SetPoint("LEFT", check, "RIGHT", 2, 0)
  frame.CloseButton = W.Button(frame, L.DASH_CLOSE, function() frame:Hide() end, 80, { small = true })
  frame.CloseButton:SetPoint("BOTTOMRIGHT", -PAD, 10)
  frame.Groups = W.Button(frame, L.RG_TITLE, function() UI.RaidGroups.Show() end, 90, { small = true, maxWidth = 130 })
  frame.Groups:SetPoint("RIGHT", frame.CloseButton, "LEFT", -6, 0)
  frame.Standings = W.Button(frame, L.ST_SHOW_BUTTON, function() UI.DKPStandings.Toggle() end, 90, { small = true, maxWidth = 130 })
  frame.Standings:SetPoint("RIGHT", frame.Groups, "LEFT", -6, 0)

  frame:SetScript("OnShow", function(self)
    self:Raise()
    D.Refresh()
    ns.GameBoard.MarkSeen()
  end)
  frame:Hide()
end

-- filling ---------------------------------------------------------------------------------------------

local function FillHeader(me)
  local L = ns.L
  local coords = CLASS_ICON_TCOORDS and me.classFile and CLASS_ICON_TCOORDS[me.classFile]
  if coords then
    frame.ClassIcon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
    frame.ClassIcon:SetTexCoord(unpack(coords))
  else
    frame.ClassIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    frame.ClassIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end
  frame.Name:SetText(Colored(me.name, me.classFile))
  local parts = {}
  local className = me.className or (me.classFile and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[me.classFile]) or ""
  parts[#parts + 1] = L.DASH_LEVEL:format(me.level or UnitLevel("player") or 0, className)
  local spec = UI.TalentSpec and UI.TalentSpec(me)
  if spec and spec.name then parts[#parts + 1] = L.DASH_MAIN_SPEC:format(spec.name) end
  if me.rank and me.rank ~= "" then parts[#parts + 1] = me.rank end
  frame.Sub:SetText(table.concat(parts, "  ·  "))
  local ready = ns.GameProfile and ns.GameProfile.Ready and ns.GameProfile.Ready(me.name)
  if ready == "y" then
    frame.Ready:SetText("|TInterface\\RaidFrame\\ReadyCheck-Ready:16:16|t |cff4ce64c" .. L.READY_SET_YES .. "|r")
  elseif ready == "n" then
    frame.Ready:SetText("|TInterface\\RaidFrame\\ReadyCheck-NotReady:16:16|t |cffff5a4a" .. L.READY_NO .. "|r")
  else
    frame.Ready:SetText("")
  end
end

local function FillTiles(me)
  local L, G = ns.L, ns.GameDKP
  local pool = G.Pool()
  local dkp = G.Balance(me.name, pool)
  frame.TileDKP.Value:SetText(dkp)
  frame.TileDKP.Sub:SetText(G.PoolName(pool))
  frame.TileDKP.tip = { L.DASH_DKP, L.DASH_DKP_TIP }

  local place, count, top = Place(me.name, pool)
  if place then
    frame.TilePlace.Value:SetText(place .. Gray(" / " .. count))
    frame.TilePlace.Sub:SetText(place == 1 and L.DASH_PLACE_FIRST or L.DASH_PLACE_BEHIND:format(math.max(0, top - dkp)))
  else
    frame.TilePlace.Value:SetText("–")
    frame.TilePlace.Sub:SetText(L.DASH_PLACE_NONE)
  end
  frame.TilePlace.tip = { L.DASH_PLACE, L.DASH_PLACE_TIP }

  local mine, all = Attendance(me.name)
  if all > 0 then
    frame.TileRaids.Value:SetText(mine .. Gray(" / " .. all))
  else
    frame.TileRaids.Value:SetText("–")
  end
  frame.TileRaids.Sub:SetText(L.DASH_ATTEND_SUB:format(ATTEND_DAYS / 7))
  frame.TileRaids.tip = { L.DASH_ATTEND, L.DASH_ATTEND_TIP:format(ATTEND_DAYS / 7) }

  local done, total = ns.EnchantCount and ns.EnchantCount(me)
  if done then
    local color = done == total and "|cff4ce64c" or (done >= total - 2 and "|cffff9933" or "|cffff5a4a")
    frame.TileEnchants.Value:SetText(color .. done .. "|r" .. Gray(" / " .. total))
    frame.TileEnchants.Sub:SetText(done == total and L.DASH_ENCH_ALL or L.DASH_ENCH_MISSING:format(total - done))
  else
    frame.TileEnchants.Value:SetText("–")
    frame.TileEnchants.Sub:SetText(L.DASH_ENCH_UNKNOWN)
  end
  frame.TileEnchants.tip = { L.DASH_ENCHANTS, L.COL_ENCHANTS_TIP }
end

local function FillEnchants(me)
  local L = ns.L
  local rows = {}
  local rec = MyGear(me)
  local equipLoc = ns.GameGear and ns.GameGear.EquipLoc or function() return nil end
  if not rec then
    rows[1] = { Gray(L.DASH_ENCH_UNKNOWN) }
  else
    local missing = ns.Gear.Unenchanted(rec, equipLoc)
    local names = {}
    for _, slot in ipairs(SLOT_ORDER) do
      if missing[slot] then names[#names + 1] = SlotName(slot) end
    end
    if #names == 0 then
      rows[1] = { "|cff4ce64c" .. L.DASH_ENCH_ALL .. "|r" }
    else
      -- two slots a line, the rest in the tooltip of the last
      local per = 2
      for i = 1, #names, per do
        if #rows == SECTION_LINES - 1 then
          rows[#rows + 1] = { "|cffff5a4a" .. L.DASH_ENCH_MORE:format(#names - i + 1) .. "|r",
            tip = { L.DASH_MISSING, table.concat(names, ", ") } }
          break
        end
        rows[#rows + 1] = { "|cffff5a4a" .. table.concat(names, ", ", i, math.min(i + per - 1, #names)) .. "|r" }
      end
    end
  end
  local enchanters = Enchanters(me)
  local who = #enchanters > 0 and table.concat(enchanters, ", ", 1, math.min(3, #enchanters)) or Gray(L.DASH_NOBODY)
  rows[math.min(#rows + 1, SECTION_LINES)] = { Gray(L.DASH_ENCHANTERS) .. " " .. who,
    tip = #enchanters > 0 and { L.DASH_ENCHANTERS, table.concat(enchanters, ", ") } or nil }
  frame.Enchants:Fill(rows)
  frame.Enchants.Note:SetText("")
end

local ANSWER_COLOR = { yes = "4ce64c", no = "ff5a4a", maybe = "ff9933", open = "ffd100" }

local function FillRaids(me)
  local L = ns.L
  local GE, E = ns.GameEvents, ns.Events
  local rows = {}
  local ok, list = pcall(GE.List)
  local raids = {}
  for _, item in ipairs(ok and list or {}) do
    if item.kind == "raid" then raids[#raids + 1] = item end
  end
  for i = 1, math.min(#raids, 2) do
    local item = raids[i]
    local shown = item.stamp + GE.Shift()
    local _, _, _, h, mi = E.Civil(shown)
    local when = E.ShortDate(shown, GE.DayNames(), GetLocale() == "enUS") .. " " .. E.Clock(h, mi)
    local answer = item.answer or "open"
    local text = item.answerable and ("|cff" .. (ANSWER_COLOR[answer] or "ffd100") .. GE.StatusLabel(item.status) .. "|r") or ""
    rows[#rows + 1] = { Gray(when) .. "  " .. (item.name or item.title), text,
      tip = { item.name or item.title, when, L.DASH_RAIDS_HINT },
      onClick = function() if UI.SelectTab and UI.IsShown and UI.IsShown() then UI.SelectTab("events") end end }
  end
  if #rows == 0 then rows[1] = { Gray(L.DASH_NO_RAIDS) } end
  -- the raid groups the player is planned in
  local groups = ns.GameRaidGroups and ns.GameRaidGroups.Mine() or {}
  for _, group in ipairs(groups) do
    if #rows >= SECTION_LINES then break end
    local role
    for _, entry in ipairs(group.members or {}) do
      if ns.Names.Same(entry.n, me.name) then role = L["RG_ROLE_" .. tostring(entry.r or "dps"):upper()] end
    end
    local raidName = ns.GameRaidGroups.RaidName(group)
    rows[#rows + 1] = { Gray(L.DASH_GROUP) .. " " .. (group.name or "?") .. (raidName and Gray(" (" .. raidName .. ")") or ""), role or "",
      onClick = function() UI.RaidGroups.Show() end }
  end
  if #groups == 0 and #rows < SECTION_LINES then rows[#rows + 1] = { Gray(L.DASH_GROUP) .. " " .. Gray(L.DASH_NO_GROUP) } end
  frame.Raids:Fill(rows)
  frame.Raids.Note:SetText("")
end

local function FillItems(me)
  local L = ns.L
  local loot = MyLoot(me.name)
  local rows = {}
  local since, spent, recent = ns.Now() - ATTEND_DAYS * 86400, 0, 0
  for _, e in ipairs(loot) do
    if e.ts >= since then
      recent = recent + 1
      spent = spent + (e.a or 0)
    end
  end
  for i = 1, math.min(#loot, SECTION_LINES) do
    local e = loot[i]
    local how = (e.h == "de" and L.DKP_REASON_DE) or (e.h == "rnd" and L.DKP_REASON_RANDOM) or (e.h == "self" and L.DKP_REASON_SELF)
    rows[#rows + 1] = { e.i or "?", how and Gray(how) or Gray("-" .. (e.a or 0) .. " DKP"), link = e.i, tip = e.i and {} or nil }
  end
  if #rows == 0 then rows[1] = { Gray(L.DASH_NO_ITEMS) } end
  frame.Items:Fill(rows)
  frame.Items.Note:SetText(recent > 0 and L.DASH_ITEMS_NOTE:format(recent, spent) or "")
end

local function FillBoard()
  local L = ns.L
  local B = ns.GameBoard
  local officer = B.MayPost()
  frame.Board.New:SetShown(officer)
  local rows = {}
  for _, msg in ipairs(B.List()) do
    if #rows == SECTION_LINES then break end
    local author = ns.GameDKP.Member(msg.by)
    local when = date(L.DASH_DATE, msg.first)
    rows[#rows + 1] = { Colored(msg.by, author and author.classFile) .. ": " .. msg.text, Gray(when),
      tip = { Short(msg.by) .. "  " .. date(L.DASH_DATE_LONG, msg.first), msg.text, officer and L.BOARD_REMOVE_HINT or nil },
      onClick = function(_, button)
        if button == "RightButton" and officer then
          W.OpenMenu(frame.Board, {
            { text = L.BOARD_TITLE, isTitle = true },
            { text = "|cffff5a4a" .. L.BOARD_REMOVE .. "|r", onClick = function()
              local shown = #msg.text > 60 and (msg.text:sub(1, 57) .. "...") or msg.text
              UI.Confirm(L.BOARD_REMOVE_CONFIRM:format(Short(msg.by), shown), { run = function() B.Remove(msg.id) end },
                L.BOARD_REMOVE, true)
            end },
          }, 180)
        end
      end }
  end
  if #rows == 0 then rows[1] = { Gray(officer and L.BOARD_EMPTY_OFFICER or L.BOARD_EMPTY) } end
  frame.Board:Fill(rows)
end

function D.Refresh()
  if not frame or not frame:IsShown() then return end
  local me = Me()
  for _, fill in ipairs({ FillHeader, FillTiles, FillEnchants, FillRaids, FillItems }) do
    local ok, err = pcall(fill, me)
    if not ok and ns.Debug then ns.Debug("dashboard: " .. tostring(err)) end
  end
  pcall(FillBoard)
  frame.OnStart:SetChecked(ns.Settings().dashOnStart ~= false)
end

function D.Show()
  if not frame then Build() end
  frame:Show()
end

function D.Toggle()
  if frame and frame:IsShown() then frame:Hide() else D.Show() end
end

for _, event in ipairs({ "DKP", "BOARD", "PROFILE", "EVENTS", "PROFS" }) do
  ns.On(event, function() D.Refresh() end)
end

-- after the login, once the roster and the guild's data are in (not in combat, not without a guild)
local starter = ns.CreateFrame("Frame")
starter:RegisterEvent("PLAYER_LOGIN")
starter:SetScript("OnEvent", function()
  C_Timer.After(15, function()
    if ns.Settings().dashOnStart == false or not IsInGuild() then return end
    if InCombatLockdown() then return end
    ns.SafeCall(D.Show)
  end)
end)
