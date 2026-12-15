-- Raid groups: the published raids are kept in the raid planner (UI/TabRoster.lua, the "roster" tab) with
-- the drafts. Here:
--   RGW.Show(id) / RGW.Toggle()  the raid planner (/dkp groups, the "Raid groups" buttons), the raid id picked
--   RGW.Raids()                  the raid list (Molten Core, Blackwing Lair ...) in a small window
--   RGW.Create()                 a raid set up in one small window (the DKP tab's "Create raid")
-- Rules in Core/RaidGroups.lua, game side Game/RaidGroups.lua.
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local RGW = {}
UI.RaidGroups = RGW

-- The raid planner, on the raid id (or the one picked last). UnbrokenGM opens only with the guild window
-- (J): closed, it opens on the planner with the next J.
function RGW.Show(id)
  if id then ns.RosterPlan.pick = id end
  UI.SelectTabLater("roster")
  if not UI.IsShown() then UI.Show() end
  ns.Fire("ROSTERPLAN")
end

function RGW.Toggle()
  if UI.IsShown() and UI.Current() == "roster" then UI.Hide() else RGW.Show() end
end

-- The raid list ---------------------------------------------------------------------------------------
local rw

local function BuildRaids()
  local L = ns.L
  local G = ns.GameRaidGroups
  rw = W.Box(UIParent, 0.06, 0.9)
  rw:SetFrameStrata("DIALOG")
  rw:SetSize(400, 380)
  rw:SetPoint("CENTER", 0, 40)
  rw:SetClampedToScreen(true)
  rw:EnableMouse(true)
  rw:SetMovable(true)
  rw:RegisterForDrag("LeftButton")
  rw:SetScript("OnDragStart", rw.StartMoving)
  rw:SetScript("OnDragStop", rw.StopMovingOrSizing)
  local title = W.Text(rw, "GameFontNormal", L.RG_RAIDS)
  title:SetPoint("TOPLEFT", 12, -12)
  local close = ns.CreateFrame("Button", nil, rw, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  local hint = W.Text(rw, "GameFontDisableSmall", L.RG_RAIDS_HINT)
  hint:SetPoint("TOPLEFT", 12, -30)
  hint:SetPoint("RIGHT", -12, 0)
  hint:SetJustifyH("LEFT")
  hint:SetWordWrap(true)
  rw.List = W.ScrollList(rw, 20, function(row)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 6, 0)
    row.Name:SetWidth(220)
    row.Size = W.Text(row, "GameFontHighlightSmall")
    row.Size:SetPoint("LEFT", 236, 0)
    row.Remove = W.Button(row, "x", function()
      local list = {}
      for _, raid in ipairs(G.Raids().list) do
        if raid.id ~= row.raid.id then list[#list + 1] = raid end
      end
      G.SaveRaids(list)
    end, 22, { small = true, pad = 6 })
    row.Remove:SetPoint("LEFT", 300, 0)
    row.Remove:SetHeight(18)
  end, function(row, raid)
    row.raid = raid
    row.Name:SetText(ns.LootTables.IconText(raid.id) .. raid.name)
    row.Size:SetText(L.RG_PLAYERS:format(raid.size))
    row.Remove:SetShown(ns.GameDKP.CanEdit())
  end)
  rw.List:SetPoint("TOPLEFT", 8, -62)
  rw.List:SetPoint("BOTTOMRIGHT", -26, 50)
  rw.Name = W.EditBox(rw, 170)
  rw.Name:SetPoint("BOTTOMLEFT", 16, 16)
  rw.Name.Hint = W.Text(rw.Name, "GameFontDisableSmall", L.RG_RAID_NAME)
  rw.Name.Hint:SetPoint("LEFT", 2, 0)
  rw.Name:SetScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  rw.newSize = 40
  rw.Size = W.Segmented(rw, { { value = 10, text = "10" }, { value = 20, text = "20" }, { value = 40, text = "40" } }, function(size)
    rw.newSize = size
  end)
  rw.Size:SetPoint("LEFT", rw.Name, "RIGHT", 10, 0)
  for _, button in ipairs(rw.Size.buttons) do button:SetWidth(36) end
  rw.Size:SetValue(40)
  rw.Add = W.Button(rw, L.RG_RAID_ADD, function()
    local name = (rw.Name:GetText() or ""):match("^%s*(.-)%s*$")
    if name == "" then return end
    local list = {}
    for _, raid in ipairs(G.Raids().list) do list[#list + 1] = raid end
    local id = name:lower():gsub("[^%w]", "")
    if id == "" then id = "raid" .. ns.Now() end
    list[#list + 1] = { id = id .. "-" .. math.random(100, 999), name = name, size = rw.newSize }
    G.SaveRaids(list)
    rw.Name:SetText("")
    rw.Name:ClearFocus()
  end, 80, { small = true })
  rw.Add:SetPoint("LEFT", rw.Size, "RIGHT", 10, 0)
  rw.Name:SetScript("OnEnterPressed", function() rw.Add:Click() end)
end

function RGW.RefreshRaids()
  if not rw or not rw:IsShown() then return end
  local raids = {}
  for _, raid in ipairs(ns.GameRaidGroups.Raids().list) do raids[#raids + 1] = raid end
  table.sort(raids, function(a, b)
    if a.size ~= b.size then return a.size < b.size end
    return a.name < b.name
  end)
  rw.List:SetItems(raids)
  local can = ns.GameDKP.CanEdit()
  for _, control in ipairs({ rw.Name, rw.Size, rw.Add }) do control:SetShown(can) end
end

function RGW.Raids()
  if not rw then BuildRaids() end
  rw:Show()
  RGW.RefreshRaids()
end

ns.On("DKP", function() RGW.RefreshRaids() end)

-- Create a raid ---------------------------------------------------------------------------------------
-- A raid (raid group) set up and saved in one small window, without opening the raid planner or
-- starting it: name, size, raid, date. The players are added later (raid planner) or come with
-- the raid start. UI.RaidGroups.Create() (the DKP tab's "Create raid").
local cw

local function BuildCreate()
  local L = ns.L
  local G = ns.GameRaidGroups
  local RG = ns.RaidGroups
  cw = W.Box(UIParent, 0.06, 0.9)
  cw:SetFrameStrata("DIALOG")
  cw:SetSize(380, 214)
  cw:SetPoint("CENTER", 0, 80)
  cw:SetClampedToScreen(true)
  cw:EnableMouse(true)
  cw:SetMovable(true)
  cw:RegisterForDrag("LeftButton")
  cw:SetScript("OnDragStart", cw.StartMoving)
  cw:SetScript("OnDragStop", cw.StopMovingOrSizing)
  local title = W.Text(cw, "GameFontNormal", L.RG_CREATE_TITLE)
  title:SetPoint("TOPLEFT", 12, -10)
  local close = ns.CreateFrame("Button", nil, cw, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)

  local function Label(text, x, y)
    local label = W.Text(cw, "GameFontNormalSmall", text)
    label:SetPoint("TOPLEFT", x, y)
    return label
  end
  Label(L.RG_NAME, 14, -38)
  cw.Name = W.EditBox(cw, 200)
  cw.Name:SetPoint("TOPLEFT", 18, -52)
  Label(L.RG_SIZE, 232, -38)
  cw.Size = W.Segmented(cw, { { value = 10, text = "10" }, { value = 20, text = "20" }, { value = 40, text = "40" } }, function(size)
    cw.size = size
    -- a raid of the new size
    local raid = cw.raid and RG.RaidById(G.Raids(), cw.raid)
    if not raid or raid.size ~= size then
      local fits = RG.RaidsFor(G.Raids(), size)
      cw.raid = fits[1] and fits[1].id or nil
    end
    RGW.RefreshCreate()
  end)
  cw.Size:SetPoint("TOPLEFT", 230, -52)
  for _, button in ipairs(cw.Size.buttons) do button:SetWidth(40) end

  Label(L.RG_RAID, 14, -82)
  cw.Raid = W.MenuButton(cw, L.RG_RAID, function()
    local items = { { text = L.RG_RAID, isTitle = true } }
    for _, raid in ipairs(RG.RaidsFor(G.Raids(), cw.size)) do
      items[#items + 1] = { text = ns.LootTables.IconText(raid.id) .. raid.name, checked = cw.raid == raid.id,
        onClick = function() cw.raid = raid.id; RGW.RefreshCreate() end }
    end
    if #items == 1 then items[2] = { text = L.RG_NO_RAIDS, disabled = true } end
    return items
  end, 170, 170)
  cw.Raid:SetPoint("TOPLEFT", 16, -96)
  Label(L.RG_WHEN, 200, -82)
  cw.When = W.EditBox(cw, 150)
  cw.When:SetPoint("TOPLEFT", 204, -96)

  local hint = W.Text(cw, "GameFontDisableSmall", L.RG_CREATE_HINT)
  hint:SetPoint("TOPLEFT", 14, -128)
  hint:SetPoint("RIGHT", -14, 0)
  hint:SetJustifyH("LEFT")
  hint:SetWordWrap(true)

  cw.Save = W.Button(cw, L.DKP_SAVE, function()
    if not ns.GameDKP.CanEdit() then ns.Print(L.DKP_ERR_RIGHTS) return end
    local raid = cw.raid and RG.RaidById(G.Raids(), cw.raid)
    local name = (cw.Name:GetText() or ""):match("^%s*(.-)%s*$")
    if name == "" then name = raid and raid.name or (cw.size .. "er") end
    local group = G.New(cw.size, name)
    if not group then ns.Print(L.DKP_ERR_RIGHTS) return end
    local when = (cw.When:GetText() or ""):match("^%s*(.-)%s*$")
    if group.raid ~= cw.raid or when ~= "" then
      group = G.Change(group.id, function(copy)
        copy.raid = cw.raid
        if when ~= "" then copy.when = when end
      end) or group
    end
    ns.Print(L.RG_CREATED:format(group.name))
    cw:Hide()
  end, 120)
  cw.Save:SetPoint("BOTTOMRIGHT", -14, 14)
  local cancel = W.Button(cw, L.DKP_CANCEL, function() cw:Hide() end, 100, { small = true })
  cancel:SetPoint("BOTTOMLEFT", 14, 16)
  cw.Name:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  cw.When:SetScript("OnEnterPressed", function(self) self:ClearFocus(); cw.Save:Click() end)
end

function RGW.RefreshCreate()
  if not cw then return end
  local raid = cw.raid and ns.RaidGroups.RaidById(ns.GameRaidGroups.Raids(), cw.raid)
  cw.Raid:SetText(raid and (ns.LootTables.IconText(raid.id) .. raid.name) or ns.L.RG_RAID)
  cw.Size:SetValue(cw.size)
  cw.Save:SetEnabled(ns.GameDKP.CanEdit())
end

function RGW.Create()
  if not ns.GameDKP.CanEdit() then ns.Print(ns.L.DKP_ERR_RIGHTS) return end
  if not cw then BuildCreate() end
  cw.size = cw.size or 40
  local fits = ns.RaidGroups.RaidsFor(ns.GameRaidGroups.Raids(), cw.size)
  cw.raid = fits[1] and fits[1].id or nil
  cw.Name:SetText("")
  cw.When:SetText("")
  cw:Show()
  RGW.RefreshCreate()
  cw.Name:SetFocus()
end
