-- Raid check, the dashboard (Game/RaidCheck.lua, Core/RaidCheck.lua): a small floating window. From the
-- top: a title bar (settings, title, close) with a gold line, the state (how many are not ready, and a thin
-- bar of the ready share), the icons in sections (consumables, elixirs, class buffs; only those that count
-- in this group, the ones switched off dimmed), the bars of health, mana and the living in three blocks,
-- the dead / offline / AFK / away line, and the buttons Boss, R (ready check) and Trash.
-- On an icon: a gold edge and the number of those who lack it, or a green edge and a tick when nobody
-- does. Click: its check off or on; shift-click: report it alone; ctrl-click: whisper those who lack it.
-- /ugm check opens it, the raid bar's line too, and a ready check (unless switched off under "My chars").
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local View = {}
UI.RaidCheck = View

-- the colors of both raid check windows (the document's, plus shades of them)
View.COLORS = {
  panel = { 0x1A / 255, 0x1A / 255, 0x1A / 255, 0.97 },
  edge = { 0, 0, 0, 1 },
  inner = { 0xE5 / 255, 0xBE / 255, 0x5B / 255, 0.12 },
  head = { 0x10 / 255, 0x10 / 255, 0x10 / 255, 1 },
  headTop = { 0x1E / 255, 0x1E / 255, 0x1E / 255, 1 },
  accent = "e5be5b",
  accentRGB = { 0xE5 / 255, 0xBE / 255, 0x5B / 255 },
  text = "ebebeb",
  label = "a8a8a8",
  countOk = { 0xE6 / 255, 0xE6 / 255, 0xE6 / 255 },
  countMissing = { 0xFF / 255, 0xE1 / 255, 0x4A / 255 },
  edgeOk = { 0x3F / 255, 0x6A / 255, 0x2C / 255 },
  edgeOff = { 0.2, 0.2, 0.2 },
  missing = "e8574a",
  soon = "e8d44d",
  health = { 0x8F / 255, 0x2A / 255, 0x22 / 255 },
  mana = { 0x2D / 255, 0x4F / 255, 0x94 / 255 },
  alive = { 0x3F / 255, 0x6A / 255, 0x2C / 255 },
  barBack = { 0x09 / 255, 0x09 / 255, 0x09 / 255, 1 },
  button = { 0x10 / 255, 0x10 / 255, 0x10 / 255, 1 },
  buttonEdge = { 0.17, 0.17, 0.17, 1 },
}
local C = View.COLORS
local FONT = "Fonts\\ARIALN.TTF"
local BAR_TEX = "Interface\\TargetingFrame\\UI-StatusBar"
local WIDTH, PAD, ICON, GAP = 165, 6, 28, 3
local HEAD_H, BAR_H = 22, 18

local frame

local function Hex(color, text) return "|cff" .. color .. text .. "|r" end
local function GRC() return ns.GameRaidCheck end

local function Text(parent, size, color, flags)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFont(FONT, size or 13, flags or "")
  fs:SetJustifyH("LEFT")
  fs:SetShadowColor(0, 0, 0, 0.9)
  fs:SetShadowOffset(1, -1)
  if color then fs:SetTextColor(tonumber(color:sub(1, 2), 16) / 255, tonumber(color:sub(3, 4), 16) / 255, tonumber(color:sub(5, 6), 16) / 255) end
  return fs
end

-- a 1-pixel edge around a frame (four lines), its color set later
local function Edge(f, layer)
  local lines = {}
  for i = 1, 4 do lines[i] = f:CreateTexture(nil, layer or "BORDER") end
  lines[1]:SetPoint("TOPLEFT"); lines[1]:SetPoint("TOPRIGHT"); lines[1]:SetHeight(1)
  lines[2]:SetPoint("BOTTOMLEFT"); lines[2]:SetPoint("BOTTOMRIGHT"); lines[2]:SetHeight(1)
  lines[3]:SetPoint("TOPLEFT"); lines[3]:SetPoint("BOTTOMLEFT"); lines[3]:SetWidth(1)
  lines[4]:SetPoint("TOPRIGHT"); lines[4]:SetPoint("BOTTOMRIGHT"); lines[4]:SetWidth(1)
  function lines.Color(r, g, b, a) for i = 1, 4 do lines[i]:SetColorTexture(r, g, b, a or 1) end end
  return lines
end

local function Minutes(left) return ("%d:%02d"):format(math.floor(left / 60), math.floor(left % 60)) end

local function Say(why)
  local L = ns.L
  local text = ({ blocked = L.RC_ERR_BLOCKED, none = L.RC_ERR_NONE, group = L.RC_ERR_GROUP })[why]
  if text then ns.Print(text) end
end

-- the icon's tooltip (RC-04, RC-11): who lacks it (red), whose runs out soon (yellow, with the time), who gives it
local function IconTip(self)
  local r = self.result
  if not r then return end
  local L = ns.L
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(GRC().Label(r.def), 1, 0.82, 0)
  if r.off then GameTooltip:AddLine(L.RC_TIP_OFF, 0.66, 0.66, 0.66, true) end
  if r.dark then GameTooltip:AddLine(r.def.kind == "buff" and L.RC_TIP_NO_CLASS or L.RC_TIP_NOT_ASKED, 0.66, 0.66, 0.66, true) end
  local soon = {}
  for _, s in ipairs(r.soon) do soon[ns.Names.Key(s.name)] = s.left end
  if not r.dark and #r.missing > 0 then
    GameTooltip:AddLine(L.RC_TIP_MISSING:format(#r.missing), 1, 1, 1)
    for _, name in ipairs(r.missing) do
      local left = soon[ns.Names.Key(name)]
      if left then
        GameTooltip:AddLine("  " .. Hex(C.soon, name .. "  " .. Minutes(left)))
      else
        GameTooltip:AddLine("  " .. Hex(C.missing, name))
      end
    end
  elseif not r.dark then
    GameTooltip:AddLine(L.RC_TIP_ALL_OK, 0.6, 0.9, 0.6)
  end
  if r.def.kind == "buff" and #r.givers > 0 then
    GameTooltip:AddLine(L.RC_TIP_GIVERS:format(table.concat(r.givers, ", ")), 0.66, 0.66, 0.66, true)
  end
  if r.def.elixir then
    local roles = {}
    if r.def.roles == "all" then roles[1] = L.RC_ROLE_ALL
    else for _, kind in ipairs({ "phys", "caster", "heal", "tank" }) do
      if r.def.roles[kind] then roles[#roles + 1] = L["RC_ROLE_" .. kind:upper()] end
    end end
    GameTooltip:AddLine(L.RC_TIP_FOR:format(table.concat(roles, ", ")), 0.66, 0.66, 0.66, true)
  end
  if r.def.oil then GameTooltip:AddLine(L.RC_TIP_OIL, 0.66, 0.66, 0.66, true) end
  GameTooltip:AddLine(L.RC_TIP_CLICKS, 0.5, 0.5, 0.5, true)
  GameTooltip:Show()
end

local function MakeIcon(parent)
  local b = ns.CreateFrame("Button", nil, parent)
  b:SetSize(ICON, ICON)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b.Back = b:CreateTexture(nil, "BACKGROUND")
  b.Back:SetAllPoints()
  b.Back:SetColorTexture(0, 0, 0, 1)
  b.Tex = b:CreateTexture(nil, "ARTWORK")
  b.Tex:SetPoint("TOPLEFT", 2, -2)
  b.Tex:SetPoint("BOTTOMRIGHT", -2, 2)
  b.Tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.Edge = Edge(b, "BORDER")
  -- a dark corner behind the number, so it reads on any icon
  b.Shade = b:CreateTexture(nil, "OVERLAY", nil, 1)
  b.Shade:SetPoint("BOTTOMRIGHT", -2, 2)
  b.Shade:SetSize(14, 12)
  b.Shade:SetColorTexture(0, 0, 0, 0.65)
  b.Count = Text(b, 13, nil, "OUTLINE")
  b.Count:SetDrawLayer("OVERLAY", 2)
  b.Count:SetPoint("BOTTOMRIGHT", -2, 1)
  b.Count:SetJustifyH("RIGHT")
  b.Tick = b:CreateTexture(nil, "OVERLAY", nil, 2)
  b.Tick:SetSize(12, 12)
  b.Tick:SetPoint("BOTTOMRIGHT", -1, 1)
  b.Tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b:SetScript("OnClick", function(self)
    local r = self.result
    if not r then return end
    if IsShiftKeyDown() then
      local ok, why = GRC().Report("boss", r.def.key)
      if not ok then Say(why) end
    elseif IsControlKeyDown() then
      local ok, why = GRC().Whisper(r.def.key)
      if not ok then Say(why) end
    else
      GRC().ToggleOff(r.def.key)
    end
  end)
  b:SetScript("OnEnter", IconTip)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

-- how an icon looks: missing (gold edge, the number), all there (green edge, a tick), off (dim, grey edge)
local function PaintIcon(icon, r)
  icon.result = r
  icon.Tex:SetTexture(r.def.texture)
  if r.off then
    icon.Tex:SetDesaturated(true)
    icon.Tex:SetVertexColor(0.4, 0.4, 0.4)
    icon.Edge.Color(unpack(C.edgeOff))
    icon.Count:SetText("")
    icon.Shade:Hide()
    icon.Tick:Hide()
  elseif r.n > 0 then
    icon.Tex:SetDesaturated(false)
    icon.Tex:SetVertexColor(1, 1, 1)
    icon.Edge.Color(C.countMissing[1], C.countMissing[2], C.countMissing[3], 0.9)
    icon.Count:SetText(r.n)
    icon.Count:SetTextColor(unpack(C.countMissing))
    icon.Shade:SetWidth(r.n >= 10 and 18 or 12)
    icon.Shade:Show()
    icon.Tick:Hide()
  else
    icon.Tex:SetDesaturated(false)
    icon.Tex:SetVertexColor(0.85, 0.85, 0.85)
    icon.Edge.Color(C.edgeOk[1], C.edgeOk[2], C.edgeOk[3], 1)
    icon.Count:SetText("")
    icon.Shade:Hide()
    icon.Tick:Show()
  end
end

-- a section's title: small grey letters and a thin line to the right edge
local function MakeSection(parent)
  local s = {}
  s.Label = Text(parent, 10, C.label)
  s.Line = parent:CreateTexture(nil, "ARTWORK")
  s.Line:SetHeight(1)
  s.Line:SetColorTexture(C.accentRGB[1], C.accentRGB[2], C.accentRGB[3], 0.25)
  s.Line:SetPoint("LEFT", s.Label, "RIGHT", 4, 0)
  s.Line:SetPoint("RIGHT", parent, "RIGHT", -PAD, 0)
  function s.Place(y, text)
    s.Label:ClearAllPoints()
    s.Label:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, y)
    s.Label:SetText(text)
    s.Label:Show()
    s.Line:Show()
  end
  function s.Hide() s.Label:Hide(); s.Line:Hide() end
  return s
end

-- the raid bars in the look of the game's boss timers: an icon (a potion or flask for health and mana)
-- left of a dark, half see-through bar, the name in white, the value at the right
local BARS = {
  { key = "raidHp", color = "health", text = "RC_BAR_RAID_HP", block = 1, icon = "INV_Potion_54" },
  { key = "tankHp", color = "health", text = "RC_BAR_TANK_HP", block = 1, icon = "INV_Potion_39" },
  { key = "raidMana", color = "mana", text = "RC_BAR_RAID_MANA", block = 2, icon = "INV_Potion_76" },
  { key = "healMana", color = "mana", text = "RC_BAR_HEAL_MANA", block = 2, icon = "INV_Potion_137" },
  { key = "dpsMana", color = "mana", text = "RC_BAR_DPS_MANA", block = 2, icon = "INV_Potion_73" },
  { key = "alive", color = "alive", text = "RC_BAR_ALIVE", block = 3, icon = "Spell_Holy_Resurrection" },
  { key = "aliveHeal", color = "alive", text = "RC_BAR_ALIVE_HEAL", block = 3, icon = "Spell_Holy_FlashHeal" },
  { key = "aliveTank", color = "alive", text = "RC_BAR_ALIVE_TANK", block = 3, icon = "Ability_Warrior_DefensiveStance" },
}

local function MakeBar(parent)
  local bar = ns.CreateFrame("StatusBar", nil, parent)
  bar:SetHeight(BAR_H)
  bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
  bar:SetMinMaxValues(0, 1)
  bar.Back = bar:CreateTexture(nil, "BACKGROUND")
  bar.Back:SetAllPoints()
  bar.Back:SetColorTexture(0, 0, 0, 0.55)
  -- a light sheen over the upper half, as on the game's timer bars
  bar.Sheen = bar:CreateTexture(nil, "OVERLAY")
  bar.Sheen:SetPoint("TOPLEFT")
  bar.Sheen:SetPoint("TOPRIGHT")
  bar.Sheen:SetHeight(math.floor(BAR_H / 2))
  bar.Sheen:SetColorTexture(1, 1, 1, 0.05)
  -- the icon left of the bar, with a thin dark edge
  bar.IconBack = bar:CreateTexture(nil, "BACKGROUND")
  bar.IconBack:SetSize(BAR_H, BAR_H)
  bar.IconBack:SetPoint("RIGHT", bar, "LEFT", -2, 0)
  bar.IconBack:SetColorTexture(0, 0, 0, 0.8)
  bar.Icon = bar:CreateTexture(nil, "ARTWORK")
  bar.Icon:SetPoint("TOPLEFT", bar.IconBack, "TOPLEFT", 1, -1)
  bar.Icon:SetPoint("BOTTOMRIGHT", bar.IconBack, "BOTTOMRIGHT", -1, 1)
  bar.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  bar.Label = Text(bar, 13, C.text)
  bar.Label:SetPoint("LEFT", 4, 0)
  bar.Label:SetPoint("RIGHT", -34, 0)
  bar.Label:SetWordWrap(false)
  bar.Value = Text(bar, 13, C.text)
  bar.Value:SetPoint("RIGHT", -4, 0)
  bar.Value:SetJustifyH("RIGHT")
  return bar
end

-- a flat button: dark, a thin edge that turns gold under the mouse
local function FlatButton(parent, text, onClick, width, gold)
  local b = ns.CreateFrame("Button", nil, parent)
  b:SetSize(width, 20)
  b.Back = b:CreateTexture(nil, "BACKGROUND")
  b.Back:SetAllPoints()
  b.Back:SetColorTexture(unpack(C.button))
  b.Shine = b:CreateTexture(nil, "BORDER")
  b.Shine:SetPoint("TOPLEFT", 1, -1)
  b.Shine:SetPoint("TOPRIGHT", -1, -1)
  b.Shine:SetHeight(9)
  b.Shine:SetColorTexture(1, 1, 1, 0.04)
  b.Edge = Edge(b, "ARTWORK")
  b.Edge.Color(unpack(C.buttonEdge))
  b.Label = Text(b, 12, gold and C.accent or C.text)
  b.Label:SetPoint("CENTER", 0, 0)
  b.Label:SetJustifyH("CENTER")
  b.Label:SetText(text)
  b.gold = gold
  b:SetScript("OnClick", onClick)
  b:SetScript("OnEnter", function(self)
    if self:IsEnabled() then self.Edge.Color(C.accentRGB[1], C.accentRGB[2], C.accentRGB[3], 0.9) end
    if self.tipTitle then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(self.tipTitle, 1, 0.82, 0)
      GameTooltip:AddLine(self.tipText, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self)
    self.Edge.Color(unpack(C.buttonEdge))
    GameTooltip:Hide()
  end)
  b:SetScript("OnMouseDown", function(self) if self:IsEnabled() then self.Label:SetPoint("CENTER", 1, -1) end end)
  b:SetScript("OnMouseUp", function(self) self.Label:SetPoint("CENTER", 0, 0) end)
  function b.SetOn(on)
    b:SetEnabled(on)
    b.Label:SetAlpha(on and 1 or 0.35)
  end
  if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
  return b
end

local function SettingsMenu(anchor)
  local L = ns.L
  local G = ns.GameDKP
  local can = G.CanEdit()
  local s = ns.Settings()
  local rule = G.Config().rcFlask or "either"
  local function SaveRule(value)
    if not G.CanEdit() then return end
    local values = {}
    for k, v in pairs(G.Config()) do values[k] = v end
    values.rcFlask = value
    G.SaveConfig(values)
    ns.Fire("RAIDCHECK")
  end
  W.OpenMenu(anchor, {
    { text = L.RC_TITLE, isTitle = true },
    { text = L.RC_OPT_AUTO, checked = s.raidCheckAuto ~= false, onClick = function()
      s.raidCheckAuto = s.raidCheckAuto == false and nil or false
    end },
    { text = L.RC_OPT_FLASK, isTitle = true },
    { text = L.RC_OPT_FLASK_ONLY, checked = rule == "flask", disabled = not can, onClick = function() SaveRule("flask") end },
    { text = L.RC_OPT_FLASK_EITHER, checked = rule == "either", disabled = not can, onClick = function() SaveRule("either") end },
    { text = L.RC_OPT_ALL_ON, disabled = s.raidCheckOff == nil, onClick = function()
      s.raidCheckOff = nil
      ns.Fire("RAIDCHECK")
    end },
    { text = L.RC_OPT_CDS, checked = s.raidCDsShown == true, onClick = function()
      if ns.UI.RaidCDs then ns.UI.RaidCDs.Toggle() end
    end },
    { text = GRC().demo and L.RC_OPT_DEMO_OFF or L.RC_OPT_DEMO_ON, onClick = function() GRC().DemoToggle() end },
  }, 230)
end

-- a small square button in the title bar (settings, close)
local function HeadButton(parent, icon, text)
  local b = ns.CreateFrame("Button", nil, parent)
  b:SetSize(18, 18)
  if icon then
    b.Icon = b:CreateTexture(nil, "ARTWORK")
    b.Icon:SetSize(13, 13)
    b.Icon:SetPoint("CENTER")
    b.Icon:SetTexture(icon)
    b.Icon:SetVertexColor(0.75, 0.75, 0.75)
  else
    b.Text = Text(b, 13, C.label)
    b.Text:SetPoint("CENTER", 0, 1)
    b.Text:SetText(text)
  end
  b:SetScript("OnEnter", function(self)
    if self.Icon then self.Icon:SetVertexColor(unpack(C.accentRGB)) end
    if self.Text then self.Text:SetTextColor(unpack(C.accentRGB)) end
    if self.tip then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(self.tip, 1, 0.82, 0)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self)
    if self.Icon then self.Icon:SetVertexColor(0.75, 0.75, 0.75) end
    if self.Text then self.Text:SetTextColor(0xA8 / 255, 0xA8 / 255, 0xA8 / 255) end
    GameTooltip:Hide()
  end)
  return b
end

local function Build()
  local L = ns.L
  frame = ns.CreateFrame("Frame", "UnbrokenGMRaidCheck", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetWidth(WIDTH)
  frame:SetFrameStrata("HIGH")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint(1)
    ns.Settings().raidCheckPoint = { point, relPoint, x, y }
  end)
  local saved = ns.Settings().raidCheckPoint
  if type(saved) == "table" and saved[1] then frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
  else frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -420, -180) end
  if frame.SetBackdrop then
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    frame:SetBackdropColor(unpack(C.panel))
    frame:SetBackdropBorderColor(unpack(C.edge))
  end
  -- a faint gold line inside the black edge
  frame.Inner = ns.CreateFrame("Frame", nil, frame)
  frame.Inner:SetPoint("TOPLEFT", 1, -1)
  frame.Inner:SetPoint("BOTTOMRIGHT", -1, 1)
  Edge(frame.Inner, "BORDER").Color(unpack(C.inner))
  if ns.Skin.Active() then ns.Skin.Apply("Panel", frame) end
  -- Escape closes it
  if type(UISpecialFrames) == "table" then tinsert(UISpecialFrames, "UnbrokenGMRaidCheck") end

  -- title bar: a dark gradient, a gold line below
  frame.Head = frame:CreateTexture(nil, "BORDER")
  frame.Head:SetPoint("TOPLEFT", 1, -1)
  frame.Head:SetPoint("TOPRIGHT", -1, -1)
  frame.Head:SetHeight(HEAD_H)
  frame.Head:SetColorTexture(1, 1, 1, 1)
  if frame.Head.SetGradient and CreateColor then
    frame.Head:SetGradient("VERTICAL", CreateColor(unpack(C.head)), CreateColor(unpack(C.headTop)))
  else
    frame.Head:SetColorTexture(unpack(C.head))
  end
  frame.HeadLine = frame:CreateTexture(nil, "ARTWORK")
  frame.HeadLine:SetPoint("TOPLEFT", frame.Head, "BOTTOMLEFT", 0, 0)
  frame.HeadLine:SetPoint("TOPRIGHT", frame.Head, "BOTTOMRIGHT", 0, 0)
  frame.HeadLine:SetHeight(1)
  frame.HeadLine:SetColorTexture(C.accentRGB[1], C.accentRGB[2], C.accentRGB[3], 0.55)
  frame.Settings = HeadButton(frame, "Interface\\Icons\\INV_Misc_Gear_01")
  frame.Settings:SetPoint("TOPLEFT", 3, -3)
  frame.Settings.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  frame.Settings:SetScript("OnClick", function(self) SettingsMenu(self) end)
  frame.Settings.tip = L.RC_SETTINGS
  frame.Title = Text(frame, 13, C.accent)
  frame.Title:SetPoint("LEFT", frame.Settings, "RIGHT", 4, 0)
  frame.Close = HeadButton(frame, nil, "x")
  frame.Close:SetPoint("TOPRIGHT", -3, -3)
  frame.Close:SetScript("OnClick", function() frame:Hide() end)

  -- the state: text, and a thin bar of how many are ready
  frame.State = Text(frame, 12, C.label)
  frame.State:SetPoint("TOPLEFT", PAD, -(HEAD_H + 6))
  frame.State:SetPoint("RIGHT", -PAD, 0)
  frame.State:SetWordWrap(false)
  frame.Ready = ns.CreateFrame("StatusBar", nil, frame)
  frame.Ready:SetPoint("TOPLEFT", PAD, -(HEAD_H + 21))
  frame.Ready:SetPoint("RIGHT", -PAD, 0)
  frame.Ready:SetHeight(3)
  frame.Ready:SetStatusBarTexture(BAR_TEX)
  frame.Ready:SetMinMaxValues(0, 1)
  frame.Ready.Back = frame.Ready:CreateTexture(nil, "BACKGROUND")
  frame.Ready.Back:SetAllPoints()
  frame.Ready.Back:SetColorTexture(unpack(C.barBack))

  frame.Icons = {}
  frame.Sections = { MakeSection(frame), MakeSection(frame), MakeSection(frame), MakeSection(frame) }
  frame.Bars = {}
  for i, def in ipairs(BARS) do
    local bar = MakeBar(frame)
    bar.def = def
    local color = C[def.color]
    bar:SetStatusBarColor(color[1], color[2], color[3], 0.75)
    bar.Icon:SetTexture("Interface\\Icons\\" .. def.icon)
    bar.Label:SetText(L[def.text])
    frame.Bars[i] = bar
  end
  frame.Extras = Text(frame, 11, C.label)
  frame.Extras:SetJustifyH("CENTER")

  local bw = math.floor((WIDTH - 2 * PAD - 8 - 26) / 2)
  frame.Boss = FlatButton(frame, L.RC_BOSS, function()
    local ok, why = GRC().Report("boss")
    if not ok then Say(why) end
  end, bw, true)
  frame.Boss.tipTitle, frame.Boss.tipText = L.RC_BOSS, L.RC_BOSS_TIP
  frame.ReadyCheck = FlatButton(frame, "R", function()
    if not GRC().ReadyCheck() then ns.Print(L.RC_ERR_READY) end
  end, 26)
  frame.ReadyCheck.tipTitle, frame.ReadyCheck.tipText = L.RC_READY, L.RC_READY_TIP
  frame.Trash = FlatButton(frame, L.RC_TRASH, function()
    local ok, why = GRC().Report("trash")
    if not ok then Say(why) end
  end, bw)
  frame.Trash.tipTitle, frame.Trash.tipText = L.RC_TRASH, L.RC_TRASH_TIP

  -- while shown: the bars every second
  local elapsed = 0
  frame:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 1 then return end
    elapsed = 0
    ns.SafeCall(GRC().ReadBars)
    View.RefreshBars()
  end)
  frame:SetScript("OnShow", function() ns.SafeCall(GRC().Read, true) end)
  frame:Hide()
end

function View.RefreshBars()
  if not frame then return end
  local b = GRC().bars
  for _, bar in ipairs(frame.Bars) do
    local value = b[bar.def.key]
    bar:SetValue(math.min(1, value or 0))
    bar.Value:SetText(value and (math.floor(value * 100 + 0.5) .. "%") or "–")
  end
end

-- the sections of the icons: consumables (flask, food, oil), elixirs, class buffs
local function SectionOf(def)
  if def.kind == "buff" then return 3 end
  if def.elixir then return 2 end
  return 1
end

function View.Refresh()
  if not (frame and frame:IsShown()) then return end
  local L = ns.L
  local G = GRC()
  frame.Title:SetText((G.InDemo() and "|cffff9933[Demo]|r " or "") .. L.RC_TITLE)
  local results = G.Results()

  -- the icons that count in this group (the ones switched off stay, dimmed), by section, five in a row
  local groups = { {}, {}, {} }
  for _, r in ipairs(results) do
    if not r.dark then table.insert(groups[SectionOf(r.def)], r) end
  end
  local names = { L.RC_SEC_CONSUMES, L.RC_SEC_ELIXIRS, L.RC_SEC_BUFFS }
  local y = -(HEAD_H + 30)
  local used = 0
  for s, list in ipairs(groups) do
    local section = frame.Sections[s]
    if #list == 0 then
      section.Hide()
    else
      section.Place(y, names[s])
      y = y - 14
      for i, r in ipairs(list) do
        used = used + 1
        local icon = frame.Icons[used] or MakeIcon(frame)
        frame.Icons[used] = icon
        local row, col = math.floor((i - 1) / ns.RaidCheck.PER_ROW), (i - 1) % ns.RaidCheck.PER_ROW
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", PAD + col * (ICON + GAP), y - row * (ICON + GAP))
        PaintIcon(icon, r)
        icon:Show()
      end
      y = y - math.ceil(#list / ns.RaidCheck.PER_ROW) * (ICON + GAP) - 4
    end
  end
  for i = used + 1, #frame.Icons do frame.Icons[i]:Hide() end

  -- the bars, in three blocks (health, mana, the living)
  frame.Sections[4].Place(y, L.RC_SEC_RAID)
  y = y - 14
  local block
  for _, bar in ipairs(frame.Bars) do
    if block and bar.def.block ~= block then y = y - 3 end
    block = bar.def.block
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", PAD + BAR_H + 2, y)
    bar:SetPoint("RIGHT", -PAD, 0)
    y = y - BAR_H - 2
  end
  View.RefreshBars()

  -- dead, offline, AFK, away (RC-14): numbers above zero stand out
  local e = ns.RaidCheck.Extras(G.members)
  local function N(n, color) return n > 0 and Hex(color, tostring(n)) or Hex(C.label, "0") end
  frame.Extras:ClearAllPoints()
  frame.Extras:SetPoint("TOPLEFT", PAD, y - 4)
  frame.Extras:SetPoint("RIGHT", -PAD, 0)
  frame.Extras:SetText(L.RC_EXTRAS:format(N(e.dead, C.missing), N(e.offline, C.label),
    N(e.afk, C.soon), N(e.away, C.soon)))
  y = y - 20

  -- the buttons; Boss and Trash off while the chat is locked (RC-06)
  frame.Boss:ClearAllPoints()
  frame.Boss:SetPoint("TOPLEFT", PAD, y - 2)
  frame.ReadyCheck:ClearAllPoints()
  frame.ReadyCheck:SetPoint("LEFT", frame.Boss, "RIGHT", 4, 0)
  frame.Trash:ClearAllPoints()
  frame.Trash:SetPoint("LEFT", frame.ReadyCheck, "RIGHT", 4, 0)
  local blocked = G.Blocked()
  frame.Boss.SetOn(not blocked)
  frame.Trash.SetOn(not blocked)
  frame.ReadyCheck.SetOn(G.MayReadyCheck())
  y = y - 26
  frame:SetHeight(-y + 4)

  -- the state line: frozen in combat (RC-07), else how many are not ready
  local inGroup = G.InDemo() or (IsInGroup and IsInGroup())
  local all = #G.members
  local n = G.NotReady() or 0
  frame.Ready:SetValue(all > 0 and (all - n) / all or 0)
  frame.Ready:SetStatusBarColor(unpack(n == 0 and C.alive or C.countMissing))
  frame.Ready:SetShown(inGroup and all > 0)
  if not inGroup then
    frame.State:SetText(Hex(C.label, L.RC_NO_GROUP))
  elseif G.frozen and G.at then
    frame.State:SetText(Hex(C.soon, L.RC_FROZEN:format(date("%H:%M", G.at))))
  else
    frame.State:SetText(n > 0 and Hex(C.soon, L.RC_NOT_READY:format(n, all)) or Hex("8fd16a", L.RC_ALL_READY:format(all)))
  end
end

function View.Show()
  if not frame then Build() end
  frame:Show()
  View.Refresh()
end

function View.Toggle()
  if frame and frame:IsShown() then frame:Hide() else View.Show() end
end

ns.On("RAIDCHECK", function() View.Refresh() end)
ns.On("DKP", function() View.Refresh() end)
