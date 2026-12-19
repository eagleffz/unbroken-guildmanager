-- The demo panel (officers: the officers' dashboard, the demo bar, /ugm demo panel): a small window with every
-- demo mode (DKP, loot council, soft reserves; Game/DKPDemo.lua, Game/SoftRes.lua), what happens in a raid
-- (a corpse, a boss kill, a wipe request), the windows to look at, and a button that ends every demo.
local _, ns = ...

local UI = ns.UI
local W = ns.Widgets

local DP = {}
UI.DemoPanel = DP

local frame

local function Demo() return ns.GameDKPDemo end
local function Gray(text) return "|cff9a917f" .. text .. "|r" end

-- the main window on a tab
local function Tab(key)
  if not UI.IsShown() then UI.Show() end
  UI.SelectTab(key)
end

local function Build()
  local L = ns.L
  local f = W.Box(UIParent, 0.06, 0.92)
  frame = f
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetSize(476, 346)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint(1)
    ns.Settings().demoPanelPoint = { point, relPoint, x, y }
  end)
  local saved = ns.Settings().demoPanelPoint
  if type(saved) == "table" and saved[1] then
    f:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
  else
    f:SetPoint("CENTER", 0, 80)
  end
  local close = ns.CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  _G.UnbrokenGMDemoPanel = f
  tinsert(UISpecialFrames, "UnbrokenGMDemoPanel")
  f:HookScript("OnShow", function(self) self:Raise() end)

  f.Title = W.Text(f, "GameFontNormalLarge", L.DEMO_PANEL_TITLE)
  f.Title:SetPoint("TOPLEFT", 12, -12)
  f.State = W.Text(f, "GameFontHighlightSmall")
  f.State:SetPoint("TOPLEFT", 12, -34)
  f.State:SetPoint("RIGHT", -30, 0)
  f.State:SetJustifyH("LEFT")
  f.State:SetWordWrap(false)

  local y = -56
  local function Heading(text)
    local t = W.Text(f, "GameFontNormal", text)
    t:SetPoint("TOPLEFT", 12, y)
    y = y - 20
  end
  -- buttons three in a row: { label, onClick, tip }
  local function Row(buttons)
    for i, b in ipairs(buttons) do
      local button = W.Button(f, b[1], function()
        ns.SafeCall(b[2])
        C_Timer.After(0.2, DP.Refresh)
      end, 146, { small = true })
      button:SetPoint("TOPLEFT", 12 + (i - 1) * 152, y)
      if b[3] then W.Tooltip(button, b[1], b[3]) end
      f[b[4] or ("B" .. b[1])] = button
    end
    y = y - 26
  end

  Heading(L.DEMO_PANEL_MODES)
  Row({
    { L.DEMO_PANEL_DKP, function()
      -- (on: off; the loot council's on: over to the DKP demo)
      local d = Demo()
      local lc = d.On() and ns.GameDKP.Config().system == "lc"
      d.Toggle()
      if lc then d.Toggle() end
    end, L.DEMO_PANEL_DKP_TIP, "Dkp" },
    { L.DEMO_PANEL_LC, function() Demo().LC() end, L.DEMO_PANEL_LC_TIP, "Lc" },
    { L.DEMO_PANEL_SR, function() ns.GameSR.Demo() end, L.DEMO_PANEL_SR_TIP, "Sr" },
  })
  Heading(L.DEMO_PANEL_RAID)
  Row({
    { L.DEMO_PANEL_LOOT, function() Demo().Loot() end, L.DEMO_PANEL_LOOT_TIP },
    { L.DEMO_PANEL_BOSS, function() Demo().Boss() end, L.DEMO_PANEL_BOSS_TIP },
    { L.DEMO_PANEL_WIPE, function() Demo().Command("wipe") end, L.DEMO_PANEL_WIPE_TIP },
  })
  Heading(L.DEMO_PANEL_WINDOWS)
  Row({
    { L.DEMO_PANEL_W_LM, function() UI.DKPLootMaster.Show() end },
    { L.DEMO_PANEL_W_COUNCIL, function() UI.LootCouncil.Open() end },
    { L.DEMO_PANEL_W_ANSWER, function()
      local LC = ns.GameLC
      local item = LC.Unanswered()[1] or LC.List(true)[1]
      if item then UI.LootCouncil.Respond.Show(item.sid) else ns.Print(L.DEMO_PANEL_NO_ITEM) end
    end, L.DEMO_PANEL_W_ANSWER_TIP },
  })
  Row({
    { L.DEMO_PANEL_W_STANDINGS, function() UI.DKPStandings.Toggle() end },
    { L.DEMO_PANEL_W_SR, function() UI.SoftRes.Show() end },
    { L.DEMO_PANEL_W_HUD, function() UI.DKPHud.Toggle() end },
  })
  Row({
    { L.DEMO_PANEL_T_LC, function() Tab("lootcouncil") end },
    { L.DEMO_PANEL_T_WISH, function() Tab("wishlist") end },
    { L.DEMO_PANEL_T_DKP, function() Tab("dkp") end },
  })
  Row({
    { L.DEMO_PANEL_RC, function() ns.GameRaidCheck.DemoToggle() end, L.DEMO_PANEL_RC_TIP, "Rc" },
    { L.DEMO_PANEL_RCD, function() ns.GameRaidCDs.DemoToggle() end, L.DEMO_PANEL_RCD_TIP, "Rcd" },
  })

  f.Stop = W.Button(f, "|cffff5a4a" .. L.DEMO_STOP_ALL .. "|r", function()
    Demo().StopAll()
    C_Timer.After(0.2, DP.Refresh)
  end, 200, { small = true })
  f.Stop:SetPoint("BOTTOMRIGHT", -12, 10)
  W.Tooltip(f.Stop, L.DEMO_STOP_ALL, L.DEMO_STOP_ALL_TIP)
  f.Hint = W.Text(f, "GameFontDisableSmall", L.DEMO_PANEL_HINT)
  f.Hint:SetPoint("BOTTOMLEFT", 12, 14)
  f.Hint:SetPoint("RIGHT", f.Stop, "LEFT", -8, 0)
  f.Hint:SetJustifyH("LEFT")
  f.Hint:SetWordWrap(true)
  f:Hide()
end

function DP.Refresh()
  if not (frame and frame:IsShown()) then return end
  local L = ns.L
  local dkp = Demo().On()
  local lc = dkp and ns.GameDKP.Config().system == "lc"
  local sr = ns.GameSR.DemoOn and ns.GameSR.DemoOn()
  local on = {}
  if dkp then on[#on + 1] = lc and L.DEMO_PANEL_LC or L.DEMO_PANEL_DKP end
  if sr then on[#on + 1] = L.DEMO_PANEL_SR end
  frame.State:SetText(#on > 0 and ("|cffff9933" .. L.DEMO_PANEL_ON:format(table.concat(on, ", ")) .. "|r")
    or Gray(L.DEMO_PANEL_OFF))
  frame.Dkp:SetText(dkp and not lc and L.DEMO_PANEL_DKP_OFF or L.DEMO_PANEL_DKP)
  if frame.Rc then frame.Rc:SetText(ns.GameRaidCheck and ns.GameRaidCheck.demo and L.DEMO_PANEL_RC_OFF or L.DEMO_PANEL_RC) end
  if frame.Rcd then frame.Rcd:SetText(ns.GameRaidCDs and ns.GameRaidCDs.demo and L.DEMO_PANEL_RCD_OFF or L.DEMO_PANEL_RCD) end
  frame.Stop:SetEnabled(#on > 0)
end

function DP.Toggle()
  if not Demo().Allowed() then
    ns.Print(ns.L.DKP_DEMO_OFFICERS)
    return
  end
  if not frame then Build() end
  frame:SetShown(not frame:IsShown())
  DP.Refresh()
end

function DP.Show()
  if frame and frame:IsShown() then DP.Refresh() return end
  DP.Toggle()
end

for _, event in ipairs({ "DKP", "SOFTRES", "DEMO", "LC" }) do ns.On(event, function() DP.Refresh() end) end
