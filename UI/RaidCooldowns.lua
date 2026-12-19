-- Raid cooldowns, the bars (Game/RaidCooldowns.lua, Core/RaidCooldowns.lua): one bar per player and spell,
-- grouped by spell, then by name, in a fixed order (CD-01, CD-02). Green: ready; running: the bar fills up
-- toward ready, red turning orange; grey with "?": no report (no Guildmanager, or an older one, CD-07). No frame
-- and no title (CD-03): only the bars, and only in a group. Unlocked, they are dragged; right-click: the
-- menu (lock, size, rows, spells, macros); left-click: start or clear a timer by hand (CD-13).
-- /ugm cds shows or hides them; they are off until switched on (here, or in the raid check's gear menu).
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local View = {}
UI.RaidCDs = View

local C = {
  ready = { 0.16, 0.62, 0.16 },
  runStart = { 0.85, 0.12, 0.08 }, -- just used: red ...
  runEnd = { 1, 0.7, 0 }, -- ... toward orange while it comes back
  unknown = { 0.35, 0.35, 0.35 },
  text = { 1, 1, 1 },
  unknownText = { 0.7, 0.7, 0.7 },
  pull = "e8d44d",
}
-- the game's own textures (DBM's look as a model: its files are not ours to use)
local TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local SPARK = "Interface\\CastingBar\\UI-CastingBar-Spark"
local FONT = rawget(_G, "STANDARD_TEXT_FONT") or "Fonts\\FRIZQT__.TTF"
local BAR_W, BAR_H, GAP, COL_GAP, SPELL_GAP = 180, 20, 1, 6, 5

local frame

local function GRCD() return ns.GameRaidCDs end

local function Time(left)
  if left >= 3600 then return ("%dh%02d"):format(math.floor(left / 3600), math.floor(left % 3600 / 60)) end
  if left >= 600 then return ("%dm"):format(math.ceil(left / 60)) end
  return ("%d:%02d"):format(math.floor(left / 60), math.floor(left % 60))
end

local function Ago(seconds)
  if seconds < 60 then return ns.L.RCD_AGO_NOW end
  if seconds < 3600 then return ns.L.RCD_AGO_MIN:format(math.floor(seconds / 60)) end
  return ns.L.RCD_AGO_H:format(math.floor(seconds / 3600))
end

local function BarTip(self)
  local bar = self.bar
  if not bar then return end
  local L = ns.L
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(GRCD().Name(bar.def), 1, 0.82, 0)
  GameTooltip:AddLine(bar.name, 1, 1, 1)
  if bar.status == "unknown" then
    GameTooltip:AddLine(L.RCD_TIP_UNKNOWN, 0.69, 0.69, 0.69, true)
  else
    if bar.status == "running" then GameTooltip:AddLine(L.RCD_TIP_LEFT:format(Time(bar.readyAt - ns.Now())), 1, 0.6, 0.6)
    else GameTooltip:AddLine(L.RCD_TIP_READY, 0.6, 0.9, 0.6) end
    if bar.manual then GameTooltip:AddLine(L.RCD_TIP_MANUAL, 0.9, 0.83, 0.3, true)
    elseif bar.ts then GameTooltip:AddLine(L.RCD_TIP_AGE:format(Ago(math.max(0, ns.Now() - bar.ts))), 0.66, 0.66, 0.66) end
  end
  GameTooltip:AddLine(L.RCD_TIP_CLICKS, 0.5, 0.5, 0.5, true)
  GameTooltip:Show()
end

local function Menu(anchor)
  local L = ns.L
  local s = ns.Settings()
  local items = {
    { text = L.RCD_TITLE, isTitle = true },
    { text = L.RCD_LOCK, checked = s.raidCDsLocked == true, onClick = function()
      s.raidCDsLocked = not s.raidCDsLocked or nil
    end },
  }
  for _, scale in ipairs({ 0.8, 1, 1.2, 1.5 }) do
    items[#items + 1] = { text = L.RCD_SCALE:format(math.floor(scale * 100)), checked = (s.raidCDsScale or 1) == scale, onClick = function()
      s.raidCDsScale = scale ~= 1 and scale or nil
      View.Refresh()
    end }
  end
  for _, rows in ipairs({ 10, 18, 30 }) do
    items[#items + 1] = { text = L.RCD_ROWS:format(rows), checked = (s.raidCDsRows or ns.RaidCDs.ROWS) == rows, onClick = function()
      s.raidCDsRows = rows ~= ns.RaidCDs.ROWS and rows or nil
      View.Refresh()
    end }
  end
  items[#items + 1] = { text = L.RCD_SPELLS, isTitle = true }
  local off = type(s.raidCDsOff) == "table" and s.raidCDsOff or {}
  for _, def in ipairs(GRCD().Defs()) do
    items[#items + 1] = { text = GRCD().Name(def) .. (def.added and (" |cff999999(" .. def.key .. ")|r") or ""),
      checked = not off[def.key], onClick = function() GRCD().ToggleOff(def.key) end,
      onRightClick = def.added and function() GRCD().Add(def.key, false) end or nil }
  end
  items[#items + 1] = { text = L.RCD_ADD_HINT, disabled = true }
  items[#items + 1] = { text = L.RCD_MACROS, onClick = function()
    local made, why = GRCD().MakeMacros()
    if made then ns.Print(L.RCD_MACROS_DONE:format(made)) else ns.Print(why == "combat" and L.RCD_ERR_COMBAT or L.RCD_ERR_MACRO) end
  end }
  items[#items + 1] = { text = GRCD().demo and L.RCD_OPT_DEMO_OFF or L.RCD_OPT_DEMO_ON, onClick = function() GRCD().DemoToggle() end }
  items[#items + 1] = { text = L.RCD_HIDE, onClick = function() View.SetShown(false) end }
  W.OpenMenu(anchor, items, 220)
end

local function OnDragStart()
  if not ns.Settings().raidCDsLocked then frame:StartMoving() end
end
local function OnDragStop()
  frame:StopMovingOrSizing()
  local point, _, relPoint, x, y = frame:GetPoint(1)
  ns.Settings().raidCDsPoint = { point, relPoint, x, y }
end

-- one bar built like DBM's timers: the spell's icon flush at the left, as high as the bar; a textured
-- status bar on a faint dark back; a soft spark at the fill's end; the name at the left, the time at the right
local function MakeBar()
  local b = ns.CreateFrame("Button", nil, frame)
  b:SetSize(BAR_W, BAR_H)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnDragStart", OnDragStart)
  b:SetScript("OnDragStop", OnDragStop)
  b.Icon = b:CreateTexture(nil, "ARTWORK")
  b.Icon:SetSize(BAR_H, BAR_H)
  b.Icon:SetPoint("LEFT")
  b.Icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.Bar = ns.CreateFrame("StatusBar", nil, b)
  b.Bar:SetPoint("TOPLEFT", b.Icon, "TOPRIGHT", 0, 0)
  b.Bar:SetPoint("BOTTOMRIGHT")
  b.Bar:SetStatusBarTexture(TEXTURE)
  b.Bar:SetMinMaxValues(0, 1)
  b.Bar:EnableMouse(false)
  b.Back = b.Bar:CreateTexture(nil, "BACKGROUND")
  b.Back:SetAllPoints()
  b.Back:SetColorTexture(0, 0, 0, 0.3)
  b.Spark = b.Bar:CreateTexture(nil, "OVERLAY")
  b.Spark:SetTexture(SPARK)
  b.Spark:SetBlendMode("ADD")
  b.Spark:SetSize(12, BAR_H * 2.2)
  b.Name = b.Bar:CreateFontString(nil, "OVERLAY")
  b.Name:SetFont(FONT, 11, "")
  b.Name:SetShadowColor(0, 0, 0, 1)
  b.Name:SetShadowOffset(1, -1)
  b.Name:SetPoint("LEFT", b.Bar, "LEFT", 5, 0.5)
  b.Name:SetPoint("RIGHT", b.Bar, "RIGHT", -42, 0.5)
  b.Name:SetJustifyH("LEFT")
  b.Name:SetWordWrap(false)
  b.Time = b.Bar:CreateFontString(nil, "OVERLAY")
  b.Time:SetFont(FONT, 11, "")
  b.Time:SetShadowColor(0, 0, 0, 1)
  b.Time:SetShadowOffset(1, -1)
  b.Time:SetPoint("RIGHT", b.Bar, "RIGHT", -3, 0.5)
  b.Time:SetJustifyH("RIGHT")
  b.Glow = b:CreateTexture(nil, "HIGHLIGHT")
  b.Glow:SetAllPoints(b.Bar)
  b.Glow:SetColorTexture(1, 1, 1, 0.1)
  b:SetScript("OnClick", function(self, button)
    if button == "RightButton" then Menu(self) return end
    if self.bar then GRCD().Toggle(self.bar) end
  end)
  b:SetScript("OnEnter", BarTip)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

local function ClassColor(classFile)
  local colors = rawget(_G, "RAID_CLASS_COLORS")
  local c = colors and classFile and colors[classFile]
  if c then return c.r, c.g, c.b end
  return unpack(C.text)
end

-- the colors and the time of one bar (every half second). Running, the bar fills up toward ready and turns
-- from red to orange on the way; ready, it is full and green; no report, full and grey with "?".
local function Paint(b)
  local bar = b.bar
  local now = ns.Now()
  if bar.status == "running" and bar.readyAt <= now then bar.status = "ready" end
  if bar.status == "running" then
    local left = bar.readyAt - now
    local cd = math.max(bar.def.cd > 0 and bar.def.cd or left, left)
    local done = math.max(0, math.min(1, 1 - left / cd))
    local s, e = C.runStart, C.runEnd
    b.Bar:SetStatusBarColor(s[1] + (e[1] - s[1]) * done, s[2] + (e[2] - s[2]) * done, s[3] + (e[3] - s[3]) * done, 0.85)
    b.Bar:SetValue(done)
    b.Spark:ClearAllPoints()
    b.Spark:SetPoint("CENTER", b.Bar, "LEFT", done * (BAR_W - BAR_H), 0)
    b.Spark:Show()
    b.Time:SetText(Time(left))
    b.Name:SetTextColor(ClassColor(bar.classFile))
    b.Time:SetTextColor(unpack(C.text))
    b.Icon:SetDesaturated(false)
    b.Icon:SetVertexColor(0.65, 0.65, 0.65)
  elseif bar.status == "ready" then
    b.Bar:SetStatusBarColor(C.ready[1], C.ready[2], C.ready[3], 0.85)
    b.Bar:SetValue(1)
    b.Spark:Hide()
    b.Time:SetText("")
    b.Name:SetTextColor(ClassColor(bar.classFile))
    b.Icon:SetDesaturated(false)
    b.Icon:SetVertexColor(1, 1, 1)
  else
    b.Bar:SetStatusBarColor(C.unknown[1], C.unknown[2], C.unknown[3], 0.6)
    b.Bar:SetValue(1)
    b.Spark:Hide()
    b.Time:SetText("?")
    b.Name:SetTextColor(unpack(C.unknownText))
    b.Time:SetTextColor(unpack(C.unknownText))
    b.Icon:SetDesaturated(true)
    b.Icon:SetVertexColor(0.8, 0.8, 0.8)
  end
end

local function Build()
  frame = ns.CreateFrame("Frame", "UnbrokenGMRaidCDs", UIParent)
  frame:SetSize(BAR_W, BAR_H)
  frame:SetFrameStrata("MEDIUM")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  local saved = ns.Settings().raidCDsPoint
  if type(saved) == "table" and saved[1] then frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
  else frame:SetPoint("LEFT", UIParent, "LEFT", 40, 120) end
  -- "as of the pull" (CD-05), above the bars
  frame.Pull = frame:CreateFontString(nil, "OVERLAY")
  frame.Pull:SetFont(FONT, 12, "OUTLINE")
  frame.Pull:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 2)
  frame.Bars = {}
  local elapsed, rebuild = 0, 0
  frame:SetScript("OnUpdate", function(_, dt)
    elapsed, rebuild = elapsed + dt, rebuild + dt
    if rebuild >= 5 then rebuild, elapsed = 0, 0; View.Refresh() return end
    if elapsed < 0.5 then return end
    elapsed = 0
    for _, b in ipairs(frame.Bars) do if b:IsShown() and b.bar then Paint(b) end end
  end)
end

function View.Wanted()
  local G = ns.GameRaidCheck
  if GRCD().demo then return true end -- (its own demo shows them always)
  return ns.Settings().raidCDsShown == true and ((IsInGroup and IsInGroup()) or (G and G.InDemo()))
end

function View.Refresh()
  if not View.Wanted() then
    if frame then frame:Hide() end
    return
  end
  if not frame then Build() end
  local s = ns.Settings()
  local bars = GRCD().Bars()
  if #bars == 0 then frame:Hide() return end
  frame:SetScale(s.raidCDsScale or 1)
  local rows = s.raidCDsRows or ns.RaidCDs.ROWS
  -- a little more room where the spell changes; a new column after `rows` bars
  local y, lowest, lastKey = 0, 0, nil
  for i, bar in ipairs(bars) do
    local b = frame.Bars[i] or MakeBar()
    frame.Bars[i] = b
    b.bar = bar
    local col, row = math.floor((i - 1) / rows), (i - 1) % rows
    if row == 0 then y = 0
    elseif bar.def.key ~= lastKey then y = y - SPELL_GAP end
    lastKey = bar.def.key
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", frame, "TOPLEFT", col * (BAR_W + COL_GAP), y)
    y = y - BAR_H - GAP
    lowest = math.min(lowest, y)
    b.Icon:SetTexture(GRCD().Icon(bar.def))
    b.Name:SetText(ns.RaidCDs.First(bar.name) .. (bar.manual and "*" or ""))
    Paint(b)
    b:Show()
  end
  for i = #bars + 1, #frame.Bars do frame.Bars[i]:Hide(); frame.Bars[i].bar = nil end
  local cols = math.ceil(#bars / rows)
  frame:SetSize(cols * BAR_W + (cols - 1) * COL_GAP, -lowest)
  local pull = GRCD().pullAt
  frame.Pull:SetText(pull and ("|cff" .. C.pull .. ns.L.RCD_PULL:format(date("%H:%M", pull)) .. "|r") or "")
  frame:Show()
end

-- /ugm cds: shows or hides the bars (stored)
function View.SetShown(on)
  ns.Settings().raidCDsShown = on and true or nil
  ns.Print(on and ns.L.RCD_SHOWN or ns.L.RCD_HIDDEN)
  View.Refresh()
end

function View.Toggle()
  View.SetShown(ns.Settings().raidCDsShown ~= true)
end

ns.On("RAIDCDS", function() View.Refresh() end)
ns.On("RAIDCHECK", function() View.Refresh() end)
ns.On("DEMO", function() View.Refresh() end)
