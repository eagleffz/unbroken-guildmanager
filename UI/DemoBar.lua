-- While any demo runs (the DKP demo with the loot council's, the soft reserve demo): a small bar at the top
-- of the screen that says so, with one button that ends every demo (Game/DKPDemo.lua StopAll; also
-- /ugm demo off). Movable (also: the demo panel, UI/DemoPanel.lua); where it was put is kept.
local _, ns = ...

local UI = ns.UI
local W = ns.Widgets

local bar

local function Build()
  local L = ns.L
  bar = W.Box(UIParent, 0.06, 0.92)
  bar:SetFrameStrata("HIGH")
  bar:SetSize(440, 34)
  bar:SetClampedToScreen(true)
  bar:EnableMouse(true)
  bar:SetMovable(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", bar.StartMoving)
  bar:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint(1)
    ns.Settings().demoBarPoint = { point, relPoint, x, y }
  end)
  local saved = ns.Settings().demoBarPoint
  if type(saved) == "table" and saved[1] then
    bar:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
  else
    bar:SetPoint("TOP", 0, -90)
  end
  bar.Text = W.Text(bar, "GameFontNormal", "|cffff9933" .. L.DEMO_BAR .. "|r")
  bar.Text:SetPoint("LEFT", 12, 0)
  bar.Stop = W.Button(bar, L.DEMO_STOP_ALL, function() ns.GameDKPDemo.StopAll() end, 150, { small = true })
  bar.Stop:SetPoint("RIGHT", -6, 0)
  W.Tooltip(bar.Stop, L.DEMO_STOP_ALL, L.DEMO_STOP_ALL_TIP)
  bar.Panel = W.Button(bar, L.DEMO_PANEL_OPEN, function() UI.DemoPanel.Toggle() end, 100, { small = true })
  bar.Panel:SetPoint("RIGHT", bar.Stop, "LEFT", -6, 0)
  bar:Hide()
end

local function Update()
  local on = ns.GameDKPDemo and ns.GameDKPDemo.Any()
  if not on then
    if bar then bar:Hide() end
    return
  end
  if not bar then Build() end
  bar:Show()
end

UI.DemoBar = { Update = Update }
for _, event in ipairs({ "DKP", "SOFTRES", "DEMO", "LC" }) do ns.On(event, Update) end
