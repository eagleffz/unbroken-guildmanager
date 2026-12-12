-- The player dashboard: what matters for the next raid on one page, shown after the login (unless
-- switched off: settings.dashOnStart == false) and with /ugm dash; and as the first tab of the main window
-- (the book in the title bar), there with six tiles and six sections (next dungeons & events, DKP history)
-- and the marketplace below them (offers, requests; Game/Market.lua, UI/Market.lua).
--   the character (main spec, rank, raid-ready) - DKP, place in the pool, raid attendance, enchants -
--   the missing enchants and who enchants online - the next raids and the own raid group - the own items -
--   the officers' message board (Game/OfficerBoard.lua; officers write them in the Management tab, and take them down there or here)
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
local SECTION_LINES = 4 -- lines a section of the window shows
local TAB_LINES = 12    -- the most a section of the tab shows (by its height)

local popup, tabView -- the window of its own, the tab of the main window
local frame, lines     -- the one being filled now (D.Refresh), the lines its sections show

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

local function Section(parent, title, x, y, w, h, count)
  local box = W.Box(parent, 0.09, 0.45)
  box:SetPoint("TOPLEFT", x, y)
  box:SetSize(w, h)
  box.Title = W.Text(box, "GameFontNormal", title)
  box.Title:SetPoint("TOPLEFT", 10, -8)
  box.Note = W.Text(box, "GameFontDisableSmall")
  box.Note:SetPoint("TOPRIGHT", -10, -9)
  box.lines = {}
  for i = 1, count or SECTION_LINES do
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

-- (the officers' dashboard, UI/OfficerDashboard.lua, builds of the same parts)
D.Section, D.Tile = Section, Tile

-- the character: class icon, name, the line under it, raid-ready
local function Header(host)
  host.ClassIcon = host:CreateTexture(nil, "ARTWORK")
  host.ClassIcon:SetSize(38, 38)
  host.ClassIcon:SetPoint("TOPLEFT", PAD, -PAD)
  host.Name = W.Text(host, "GameFontNormalLarge")
  host.Name:SetPoint("TOPLEFT", host.ClassIcon, "TOPRIGHT", 10, -2)
  host.Sub = W.Text(host, "GameFontDisableSmall")
  host.Sub:SetPoint("TOPLEFT", host.Name, "BOTTOMLEFT", 0, -4)
  host.Ready = W.Text(host, "GameFontNormal")
end

-- the foot: show after the login, and the ways on (right to left from `right`)
local function Foot(host, right)
  local L = ns.L
  local check = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, host, "UICheckButtonTemplate"))
  check:SetSize(22, 22)
  check:SetPoint("BOTTOMLEFT", PAD - 2, 10)
  check:SetScript("OnClick", function(self) ns.Settings().dashOnStart = self:GetChecked() and true or false end)
  host.OnStart = check
  local label = W.Text(host, "GameFontDisableSmall", L.DASH_ON_START)
  label:SetPoint("LEFT", check, "RIGHT", 2, 0)
  host.Groups = W.Button(host, L.RG_TITLE, function() UI.RaidGroups.Show() end, 90, { small = true, maxWidth = 130 })
  if right then
    host.Groups:SetPoint("RIGHT", right, "LEFT", -6, 0)
  else
    host.Groups:SetPoint("BOTTOMRIGHT", -PAD, 10)
  end
  host.Standings = W.Button(host, L.ST_SHOW_BUTTON, function() UI.DKPStandings.Toggle() end, 90, { small = true, maxWidth = 130 })
  host.Standings:SetPoint("RIGHT", host.Groups, "LEFT", -6, 0)
  host.Reserves = W.Button(host, L.RES_BUTTON, function() UI.SoftRes.Toggle() end, 90, { small = true, maxWidth = 130 })
  host.Reserves:SetPoint("RIGHT", host.Standings, "LEFT", -6, 0)
  W.Tooltip(host.Reserves, L.RES_TITLE, L.RES_BUTTON_TIP)
end

-- the window of its own (after the login, /ugm dash): four tiles, four sections
local function Build()
  local L = ns.L
  popup = W.Box(UIParent, 0.06, 0.9)
  local f = popup
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetSize(WIDTH, HEIGHT)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint(1)
    ns.Settings().dashPoint = { point, relPoint, x, y }
  end)
  local saved = ns.Settings().dashPoint
  if type(saved) == "table" and saved[1] then
    f:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
  else
    f:SetPoint("CENTER", 0, 60)
  end
  local close = ns.CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  _G.UnbrokenGMDashboard = f
  tinsert(UISpecialFrames, "UnbrokenGMDashboard")

  Header(f)
  f.Ready:SetPoint("TOPRIGHT", -36, -18)
  local inner = WIDTH - 2 * PAD
  local tw = math.floor((inner - 3 * GAP) / 4)
  local ty = -60
  f.TileDKP = Tile(f, PAD, ty, tw, 58, L.DASH_DKP)
  f.TilePlace = Tile(f, PAD + (tw + GAP), ty, tw, 58, L.DASH_PLACE)
  f.TileRaids = Tile(f, PAD + 2 * (tw + GAP), ty, tw, 58, L.DASH_ATTEND)
  f.TileEnchants = Tile(f, PAD + 3 * (tw + GAP), ty, tw, 58, L.DASH_ENCHANTS)
  local sw = math.floor((inner - GAP) / 2)
  local sh = 104
  local y1, y2 = ty - 58 - GAP, ty - 58 - GAP - sh - GAP
  f.Enchants = Section(f, L.DASH_MISSING, PAD, y1, sw, sh)
  f.Raids = Section(f, L.DASH_NEXT_RAIDS, PAD + sw + GAP, y1, sw, sh)
  f.Items = Section(f, L.DASH_ITEMS, PAD, y2, sw, sh)
  f.Board = Section(f, L.BOARD_TITLE, PAD + sw + GAP, y2, sw, sh)
  f.Board.Note:Hide()
  f.lines = SECTION_LINES

  f.CloseButton = W.Button(f, L.DASH_CLOSE, function() f:Hide() end, 80, { small = true })
  f.CloseButton:SetPoint("BOTTOMRIGHT", -PAD, 10)
  Foot(f, f.CloseButton)

  f:SetScript("OnShow", function(self)
    self:Raise()
    D.Refresh()
    ns.GameBoard.MarkSeen()
  end)
  f:Hide()
end

-- the tab of the main window: six tiles, six sections, laid out by the window's size
local TAB_TILES = { "TileDKP", "TilePlace", "TileRaids", "TileEnchants", "TileNext", "TileOnline" }
local TAB_SECTIONS = { "Enchants", "Raids", "Events", "Items", "Ledger", "Board" }

local function LayoutTab(v)
  local w, h = v:GetWidth(), v:GetHeight()
  if not w or w < 200 or not h or h < 200 then return end
  local inner = w - 2 * PAD
  local tw = math.floor((inner - (#TAB_TILES - 1) * GAP) / #TAB_TILES)
  local ty = -60
  for i, key in ipairs(TAB_TILES) do
    local tile = v[key]
    tile:ClearAllPoints()
    tile:SetPoint("TOPLEFT", PAD + (i - 1) * (tw + GAP), ty)
    tile:SetSize(tw, 58)
  end
  -- two rows of three sections, below them the marketplace: offers and requests side by side
  local top = ty - 58 - GAP
  local sw = math.floor((inner - 2 * GAP) / 3)
  local sh = math.floor((h + top - 44 - 2 * GAP) / 3)
  for i, key in ipairs(TAB_SECTIONS) do
    local box = v[key]
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", PAD + col * (sw + GAP), top - row * (sh + GAP))
    box:SetSize(sw, sh)
  end
  local mw = math.floor((inner - GAP) / 2)
  for i, key in ipairs({ "MarketOffer", "MarketSeek" }) do
    local box = v[key]
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", PAD + (i - 1) * (mw + GAP), top - 2 * (sh + GAP))
    box:SetSize(mw, sh)
  end
  v.lines = math.max(2, math.min(TAB_LINES, math.floor((sh - 30) / 17)))
end

-- a marketplace section: its title opens the window, "+" a new entry of its kind
local function MarketSection(v, title, newKind)
  local L = ns.L
  local box = Section(v, title, 0, 0, 10, 10, TAB_LINES)
  box.New = W.Button(box, "+ " .. L.MK_NEW_SHORT, function() UI.Market.Show(newKind) end, 70, { small = true })
  box.New:SetHeight(18)
  box.New:SetPoint("TOPRIGHT", -6, -5)
  W.Tooltip(box.New, L.MK_TITLE, newKind == "seek" and L.MK_NEW_SEEK_TIP or L.MK_NEW_OFFER_TIP)
  box.All = W.Button(box, L.MK_ALL, function() UI.Market.Show() end, 60, { small = true })
  box.All:SetHeight(18)
  box.All:SetPoint("RIGHT", box.New, "LEFT", -4, 0)
  box.Note:ClearAllPoints()
  box.Note:SetPoint("RIGHT", box.All, "LEFT", -8, 0)
  return box
end

local function BuildTab(panel)
  local L = ns.L
  local v = ns.CreateFrame("Frame", nil, panel)
  v:SetPoint("TOPLEFT", 0, -2)
  v:SetPoint("BOTTOMRIGHT", 0, 0)
  tabView = v
  Header(v)
  v.Ready:SetPoint("TOPRIGHT", -PAD, -18)
  v.TileDKP = Tile(v, 0, 0, 10, 58, L.DASH_DKP)
  v.TilePlace = Tile(v, 0, 0, 10, 58, L.DASH_PLACE)
  v.TileRaids = Tile(v, 0, 0, 10, 58, L.DASH_ATTEND)
  v.TileEnchants = Tile(v, 0, 0, 10, 58, L.DASH_ENCHANTS)
  v.TileNext = Tile(v, 0, 0, 10, 58, L.DASH_NEXT_RAID)
  v.TileOnline = Tile(v, 0, 0, 10, 58, L.DASH_ONLINE)
  v.Enchants = Section(v, L.DASH_MISSING, 0, 0, 10, 10, TAB_LINES)
  v.Raids = Section(v, L.DASH_NEXT_RAIDS, 0, 0, 10, 10, TAB_LINES)
  v.Events = Section(v, L.DASH_NEXT_EVENTS, 0, 0, 10, 10, TAB_LINES)
  v.Items = Section(v, L.DASH_ITEMS, 0, 0, 10, 10, TAB_LINES)
  v.Ledger = Section(v, L.DASH_LEDGER, 0, 0, 10, 10, TAB_LINES)
  v.Board = Section(v, L.BOARD_TITLE, 0, 0, 10, 10, TAB_LINES)
  v.MarketOffer = MarketSection(v, L.MK_DASH_OFFERS, "offer")
  v.MarketSeek = MarketSection(v, L.MK_DASH_SEEKS, "seek")
  v.Board.Note:Hide()
  v.lines = SECTION_LINES
  Foot(v)
  v:SetScript("OnSizeChanged", function(self)
    LayoutTab(self)
    D.Refresh()
  end)
  v:SetScript("OnShow", function(self)
    LayoutTab(self)
    D.Refresh()
    ns.GameBoard.MarkSeen()
  end)
  LayoutTab(v)
  return { Refresh = function() D.Refresh() end }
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
        if #rows == lines - 1 then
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
  rows[math.min(#rows + 1, lines)] = { Gray(L.DASH_ENCHANTERS) .. " " .. who,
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
  for i = 1, math.min(#raids, math.max(2, lines - 2)) do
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
    if #rows >= lines then break end
    local role
    for _, entry in ipairs(group.members or {}) do
      if ns.Names.Same(entry.n, me.name) then role = L["RG_ROLE_" .. tostring(entry.r or "dps"):upper()] end
    end
    local raidName = ns.GameRaidGroups.RaidName(group)
    rows[#rows + 1] = { Gray(L.DASH_GROUP) .. " " .. (group.name or "?") .. (raidName and Gray(" (" .. raidName .. ")") or ""), role or "",
      onClick = function() UI.RaidGroups.Show(group.id) end }
  end
  if #groups == 0 and #rows < lines then rows[#rows + 1] = { Gray(L.DASH_GROUP) .. " " .. Gray(L.DASH_NO_GROUP) } end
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
  for i = 1, math.min(#loot, lines) do
    local e = loot[i]
    local how = (e.h == "de" and L.DKP_REASON_DE) or (e.h == "rnd" and L.DKP_REASON_RANDOM) or (e.h == "self" and L.DKP_REASON_SELF)
    rows[#rows + 1] = { e.i or "?", how and Gray(how) or Gray("-" .. (e.a or 0) .. " DKP"), link = e.i, tip = e.i and {} or nil }
  end
  if #rows == 0 then rows[1] = { Gray(L.DASH_NO_ITEMS) } end
  frame.Items:Fill(rows)
  frame.Items.Note:SetText(recent > 0 and L.DASH_ITEMS_NOTE:format(recent, spent) or "")
end

local function FillBoard()
  local box = frame.Board
  local L = ns.L
  local B = ns.GameBoard
  local officer = B.MayPost()
  local rows = {}
  for _, msg in ipairs(B.List()) do
    if #rows == lines then break end
    local author = ns.GameDKP.Member(msg.by)
    local when = date(L.DASH_DATE, msg.first)
    rows[#rows + 1] = { Colored(msg.by, author and author.classFile) .. ": " .. msg.text, Gray(when),
      tip = { Short(msg.by) .. "  " .. date(L.DASH_DATE_LONG, msg.first), msg.text, officer and L.BOARD_REMOVE_HINT or nil },
      onClick = function(_, button)
        if button == "RightButton" and officer then
          W.OpenMenu(box, {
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

-- when an event is, as the calendar shows it; the player's answer, colored
local function EventWhen(item)
  local GE, E = ns.GameEvents, ns.Events
  local shown = item.stamp + GE.Shift()
  local _, _, _, h, mi = E.Civil(shown)
  return E.ShortDate(shown, GE.DayNames(), GetLocale() == "enUS") .. " " .. E.Clock(h, mi)
end
local function EventAnswer(item)
  if not item.answerable then return "" end
  return "|cff" .. (ANSWER_COLOR[item.answer or "open"] or "ffd100") .. ns.GameEvents.StatusLabel(item.status) .. "|r"
end
local function ToEvents() if UI.SelectTab and UI.IsShown and UI.IsShown() then UI.SelectTab("events") end end

-- the tab's two extra tiles: the next raid, who is online
local function FillMore()
  if not frame.TileNext then return end
  local L = ns.L
  local ok, list = pcall(ns.GameEvents.List)
  local nextRaid
  for _, item in ipairs(ok and list or {}) do
    if item.kind == "raid" then nextRaid = item break end
  end
  local t = frame.TileNext
  if nextRaid then
    t.Value:SetText(EventWhen(nextRaid))
    local answer = EventAnswer(nextRaid)
    t.Sub:SetText(answer ~= "" and answer or (nextRaid.name or nextRaid.title))
    t.tip = { nextRaid.name or nextRaid.title, L.DASH_RAIDS_HINT }
  else
    t.Value:SetText("–")
    t.Sub:SetText(L.DASH_NO_RAIDS)
    t.tip = nil
  end

  local online, total, officers = 0, 0, 0
  for _, m in ipairs(ns.Roster.Members() or {}) do
    total = total + 1
    if m.online then
      online = online + 1
      if ns.Roster.IsOfficer(m.name) then officers = officers + 1 end
    end
  end
  frame.TileOnline.Value:SetText(online .. Gray(" / " .. total))
  frame.TileOnline.Sub:SetText(L.DASH_ONLINE_SUB:format(officers))
  frame.TileOnline.tip = { L.DASH_ONLINE, L.DASH_ONLINE_TIP }
end

-- the next dungeons and other events (not the raids), with the player's answer
local function FillEvents()
  if not frame.Events then return end
  local L = ns.L
  local rows = {}
  local ok, list = pcall(ns.GameEvents.List)
  for _, item in ipairs(ok and list or {}) do
    if #rows >= lines then break end
    if item.kind ~= "raid" then
      local when = EventWhen(item)
      local kind = L["EV_TYPE_" .. tostring(item.kind):upper()] or ""
      rows[#rows + 1] = { Gray(when) .. "  " .. (item.name or item.title), EventAnswer(item),
        tip = { item.name or item.title, when .. "  ·  " .. kind, L.DASH_RAIDS_HINT }, onClick = ToEvents }
    end
  end
  if #rows == 0 then rows[1] = { Gray(L.DASH_NO_EVENTS) } end
  frame.Events:Fill(rows)
  frame.Events.Note:SetText("")
end

-- the player's newest DKP changes: raids and bosses, adjustments, items; decay and resets of the pool
local function FillLedger(me)
  if not frame.Ledger then return end
  local L, G = ns.L, ns.GameDKP
  local data = G.Data()
  local rows, list = {}, {}
  local pool = G.Pool()
  if data then
    local _, undone = G.Standings()
    for _, e in pairs(data.entries or {}) do
      if not undone[e.id] then
        if (e.k == "award" or e.k == "adjust" or e.k == "loot") and type(e.n) == "table" then
          for _, n in ipairs(e.n) do
            if ns.Names.Same(n, me.name) then list[#list + 1] = e break end
          end
        elseif (e.k == "decay" or e.k == "reset") and (e.g == nil or e.g == pool or e.g == "*") then
          list[#list + 1] = e
        end
      end
    end
  end
  table.sort(list, function(a, b) return (a.ts or 0) > (b.ts or 0) end)
  for i = 1, math.min(#list, lines) do
    local e = list[i]
    local right
    if e.k == "loot" then
      right = "|cffff5a4a-" .. (e.a or 0) .. "|r"
    elseif e.k == "award" or e.k == "adjust" then
      local a = e.a or 0
      right = (a >= 0 and "|cff4ce64c+" or "|cffff5a4a") .. a .. "|r"
    else
      right = Gray(e.k == "decay" and ("-" .. (e.p or 0) .. "%") or "0")
    end
    local what = e.k == "loot" and (e.i or e.r or "?") or (e.r or "?")
    rows[#rows + 1] = { Gray(date(L.DASH_DATE, e.ts or 0)) .. "  " .. what, right,
      link = e.k == "loot" and e.i or nil,
      tip = { what, date(L.DASH_DATE_LONG, e.ts or 0) .. "  ·  " .. G.PoolName(e.g or "") } }
  end
  if #rows == 0 then rows[1] = { Gray(L.DASH_NO_LEDGER) } end
  frame.Ledger:Fill(rows)
  frame.Ledger.Note:SetText(G.PoolName(pool))
end


-- the marketplace (Game/Market.lua): the newest offers and requests, a click for the answers
local function FillMarket()
  if not frame.MarketOffer then return end
  local L, GM, MK = ns.L, ns.GameMarket, UI.Market
  for kind, box in pairs({ offer = frame.MarketOffer, seek = frame.MarketSeek }) do
    local list = GM.List(kind)
    local rows = {}
    for _, o in ipairs(list) do
      if #rows == lines then break end
      local answers, mine = GM.Answers(o)
      local right
      if GM.Mine(o) then
        right = Gray(L.MK_DASH_YOURS) .. (#answers > 0 and ("  |cff40ff40" .. #answers .. "|r") or "")
      elseif mine then
        right = "|cff40ff40" .. (kind == "seek" and L.MK_YOU_HAVE_IT or L.MK_YOU_WANT_IT) .. "|r"
      else
        local m = ns.Roster.Find(o.by)
        right = Colored(o.by, m and m.classFile)
      end
      rows[#rows + 1] = { GM.Label(o) .. (o.pr and ("  |cffffd100" .. o.pr .. "|r") or ""), right,
        link = GM.Link(o), tip = { o.txt, o.note, L.MK_DASH_HINT },
        onClick = function(line) MK.Menu(o, line) end }
    end
    if #rows == 0 then rows[1] = { Gray(kind == "seek" and L.MK_DASH_EMPTY_SEEK or L.MK_DASH_EMPTY_OFFER),
      onClick = function() MK.Show(kind) end } end
    box:Fill(rows)
    box.Note:SetText(#list > 0 and Gray(L.MK_COUNT:format(#list)) or "")
  end
end
function D.Refresh()
  local me
  for _, v in ipairs({ popup or false, tabView or false }) do
    if v and v:IsVisible() then
      me = me or Me()
      frame, lines = v, v.lines or SECTION_LINES
      for _, fill in ipairs({ FillHeader, FillTiles, FillMore, FillEnchants, FillRaids, FillEvents, FillItems,
        FillLedger, FillBoard, FillMarket }) do
        local ok, err = pcall(fill, me)
        if not ok and ns.Debug then ns.Debug("dashboard: " .. tostring(err)) end
      end
      v.OnStart:SetChecked(ns.Settings().dashOnStart ~= false)
      v.Reserves:SetShown(ns.GameSR.Available())
    end
  end
end

function D.Show()
  if not popup then Build() end
  popup:Show()
end

function D.Toggle()
  if popup and popup:IsShown() then popup:Hide() else D.Show() end
end

-- the tab of the main window, the first one
UI.RegisterTab("dashboard", 0.5, "DASH_TITLE", BuildTab)

for _, event in ipairs({ "DKP", "BOARD", "PROFILE", "EVENTS", "PROFS", "ROSTER", "MARKET", "RAIDLOG" }) do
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
