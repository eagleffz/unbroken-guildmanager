-- Raid groups window (/dkp groups, the "Raid groups" button of the DKP tab):
--   left:  the planned groups, new ones of 10, 20 or 40, the raid list
--   right: the picked group: name, size, raid, date; who is in it in which role (click: next role) and
--          who could join (click: in); invite the group, start the DKP raid with it, delete it.
-- Officers change, everyone else reads (and sees the groups they are planned in).
-- Rules in Core/RaidGroups.lua, game side Game/RaidGroups.lua.
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local RGW = {}
UI.RaidGroups = RGW
local win

local ROLE_COLOR = { tank = "|cff6fa8ff", heal = "|cff40e040", dps = "|cffff9a5a" }

local function RoleText(role)
  return ns.RaidGroups.RoleIcon(role) .. " " .. (ROLE_COLOR[role] or "") .. ns.L["RG_ROLE_" .. role:upper()] .. "|r"
end

local function NameText(name)
  local m = ns.GameDKP.Member(name)
  return m and W.ClassName(m.name, m.classFile) or ("|cff999999" .. name .. "|r")
end

-- The spec of a member as UnbrokenGM shows it (the main spec the player chose, else the talents'):
-- { icon, name } or nil
local function SpecOf(name)
  local m = ns.Roster.Find(name)
  if not m or not UI.TalentSpec then return nil end
  local ok, spec = pcall(UI.TalentSpec, m)
  return ok and spec or nil
end

local function SpecIcon(spec)
  return spec and spec.icon and ("|T" .. spec.icon .. ":14:14:0:0:64:64:5:59:5:59|t ") or ""
end

-- raid ready (set by the officers, Game/Profile.lua): a small check before the name
local function ReadyIcon(name)
  local r = ns.GameProfile and ns.GameProfile.Ready(name)
  return r == "y" and "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t " or ""
end

-- The line of a planned or possible member: raid ready, spec icon, class-colored name
local function MemberLine(name)
  return ReadyIcon(name) .. SpecIcon(SpecOf(name)) .. NameText(name)
end

-- Tooltip of a member row: the name, the spec (and whether the player chose it), raid ready
local function MemberTip(owner, name)
  local L = ns.L
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetText(NameText(name))
  local spec = SpecOf(name)
  if spec and spec.name then
    local chosen = ns.GameProfile and ns.GameProfile.Spec(name)
    GameTooltip:AddLine(SpecIcon(spec) .. spec.name .. (chosen and ("  |cffaaaaaa(" .. L.RG_MAIN_SPEC .. ")|r") or ""), 1, 1, 1)
  end
  local r = ns.GameProfile and ns.GameProfile.Ready(name)
  if r == "y" then GameTooltip:AddLine(L.READY_ICON_YES .. " " .. L.READY_YES, 0.3, 0.9, 0.3)
  elseif r == "n" then GameTooltip:AddLine(L.READY_ICON_NO .. " " .. L.READY_NO, 1, 0.35, 0.3) end
  GameTooltip:Show()
end

-- Everyone who could be planned: the guild's members (and the demo's raiders), online first, then by level
local function Candidates(group, query)
  local list, seen = {}, {}
  local function Add(m)
    if not m or seen[m.key] then return end
    seen[m.key] = true
    if group and ns.RaidGroups.Has(group, m.name) then return end
    if query ~= "" and not m.name:lower():find(query, 1, true) then return end
    list[#list + 1] = m
  end
  -- raids are for the level cap only
  for _, m in ipairs(ns.Roster.Members()) do
    if (tonumber(m.level) or 0) >= ns.Census.MAX_LEVEL then Add(m) end
  end
  for _, person in pairs(ns.GameDKP.demo and ns.GameDKP.demo.people or {}) do Add(person) end
  -- online first, then the raid ready, each part by name
  local function Ready(m) return ns.GameProfile and ns.GameProfile.Ready(m.name) == "y" or false end
  table.sort(list, function(a, b)
    if (a.online and true or false) ~= (b.online and true or false) then return a.online and true or false end
    local ra, rb = Ready(a), Ready(b)
    if ra ~= rb then return ra end
    return ns.Names.Lower(a.name) < ns.Names.Lower(b.name)
  end)
  return list
end

local function Build()
  local L = ns.L
  local G = ns.GameRaidGroups
  local RG = ns.RaidGroups
  win = W.Box(UIParent, 0.06, 0.9)
  -- (below DIALOG: UnbrokenGM's questions, UI.Confirm, must show above it)
  win:SetFrameStrata("HIGH")
  win:SetToplevel(true)
  win:HookScript("OnShow", function(self) self:Raise() end)
  win:SetSize(1040, 620)
  win:SetClampedToScreen(true)
  win:EnableMouse(true)
  win:SetMovable(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint(1)
    ns.Settings().raidGroupsPoint = { point, relPoint, x, y }
  end)
  local saved = ns.Settings().raidGroupsPoint
  if type(saved) == "table" and saved[1] then win:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4]) else win:SetPoint("CENTER") end
  win.Title = W.Text(win, "GameFontNormalLarge", L.RG_TITLE)
  win.Title:SetPoint("TOPLEFT", 14, -12)
  local close = ns.CreateFrame("Button", nil, win, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)

  -- left: the groups ---------------------------------------------------------------------------------
  local left = W.Box(win)
  left:SetPoint("TOPLEFT", 10, -40)
  left:SetPoint("BOTTOMLEFT", 10, 10)
  left:SetWidth(240)
  win.List = W.ScrollList(left, 38, function(row)
    row:EnableMouse(true)
    row.Name = W.Text(row, "GameFontHighlight")
    row.Name:SetPoint("TOPLEFT", 6, -3)
    row.Name:SetPoint("RIGHT", -6, 0)
    row.Name:SetWordWrap(false)
    row.Info = W.Text(row, "GameFontDisableSmall")
    row.Info:SetPoint("TOPLEFT", 6, -21)
    row.Info:SetPoint("RIGHT", -6, 0)
    row.Info:SetWordWrap(false)
    row.Pick = row:CreateTexture(nil, "BACKGROUND")
    row.Pick:SetAllPoints()
    row.Pick:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.25)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 0.82, 0, 0.1)
    row:SetScript("OnMouseUp", function(self, button)
      if not self.group then return end
      win.pick, win.raidsMode = self.group.id, false
      RGW.Refresh()
      if button ~= "RightButton" then return end
      -- right click: start the raid with it, invite it, delete it (twice: the confirmation)
      local group, can = self.group, ns.GameDKP.CanEdit()
      W.OpenMenu(self, {
        { text = group.name, isTitle = true },
        { text = L.RG_START, disabled = not can, onClick = function() UI.DKPStartRaid.Open(group.id) end },
        { text = L.RG_INVITE, disabled = not can, onClick = function()
          local invited, offline = G.Invite(group.id)
          ns.Print(L.RG_INVITED:format(invited, offline))
        end },
        { text = L.MENU_DKP_POOL, onClick = function()
          ns.Settings().dkpPool = group.id
          if UI.IsShown() then UI.SelectTab("dkp") end
        end },
        { text = "|cffff5a4a" .. L.RG_DELETE .. "|r", disabled = not can, onClick = function()
          UI.Confirm(L.RG_DELETE_CONFIRM:format(group.name), { run = function() G.Delete(group.id); win.pick = nil; RGW.Refresh() end },
            L.RG_DELETE, true)
        end },
      }, 250)
    end)
  end, function(row, group)
    row.group = group
    local mine = RG.Has(group, ns.PlayerName())
    row.Name:SetText(group.name .. (mine and ("  |cff40e040" .. L.RG_MINE .. "|r") or ""))
    local raid = G.RaidName(group)
    row.Info:SetText(L.RG_ROW_INFO:format(raid or "?", group.size, #group.members, group.size) .. (group.when and ("  · " .. group.when) or ""))
    row.Pick:SetShown(win.pick == group.id)
  end)
  win.List:SetPoint("TOPLEFT", 6, -8)
  win.List:SetPoint("BOTTOMRIGHT", -26, 64)
  win.Empty = W.Text(left, "GameFontDisableSmall", L.RG_EMPTY)
  win.Empty:SetPoint("TOPLEFT", 10, -12)
  win.Empty:SetPoint("RIGHT", -10, 0)
  local newLabel = W.Text(left, "GameFontNormalSmall", L.RG_NEW)
  newLabel:SetPoint("BOTTOMLEFT", 10, 40)
  win.NewButtons = {}
  local anchor = newLabel
  for _, size in ipairs(RG.SIZES) do
    local button = W.Button(left, tostring(size), function()
      local group = G.New(size)
      if group then win.pick, win.raidsMode = group.id, false end
      RGW.Refresh()
    end, 40, { small = true })
    button:SetPoint("LEFT", anchor, "RIGHT", 6, 0)
    anchor = button
    win.NewButtons[#win.NewButtons + 1] = button
  end
  win.RaidsButton = W.Button(left, L.RG_RAIDS, function()
    win.raidsMode = not win.raidsMode
    RGW.Refresh()
  end, 220, { small = true })
  win.RaidsButton:SetPoint("BOTTOMLEFT", 8, 8)

  -- right: the picked group --------------------------------------------------------------------------
  local right = W.Box(win)
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
  right:SetPoint("BOTTOMRIGHT", -10, 10)
  win.Editor = ns.CreateFrame("Frame", nil, right)
  win.Editor:SetAllPoints()
  local E = win.Editor

  local function Change(change)
    if win.pick then G.Change(win.pick, change) end
  end
  local function Commit(box, field)
    local function Save()
      local group = win.pick and G.Get(win.pick)
      local text = box:GetText() or ""
      if group and text ~= (group[field] or "") then Change(function(copy) copy[field] = text end) end
    end
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEditFocusLost", Save)
  end

  local nameLabel = W.Text(E, "GameFontNormalSmall", L.RG_NAME)
  nameLabel:SetPoint("TOPLEFT", 12, -12)
  E.Name = W.EditBox(E, 170)
  E.Name:SetPoint("TOPLEFT", 14, -26)
  Commit(E.Name, "name")
  local sizeLabel = W.Text(E, "GameFontNormalSmall", L.RG_SIZE)
  sizeLabel:SetPoint("TOPLEFT", 200, -12)
  E.Size = W.Segmented(E, { { value = 10, text = "10" }, { value = 20, text = "20" }, { value = 40, text = "40" } }, function(size)
    Change(function(copy) copy.size = size end)
  end)
  E.Size:SetPoint("TOPLEFT", 198, -26)
  for _, button in ipairs(E.Size.buttons) do button:SetWidth(40) end
  local raidLabel = W.Text(E, "GameFontNormalSmall", L.RG_RAID)
  raidLabel:SetPoint("TOPLEFT", 340, -12)
  E.Raid = W.MenuButton(E, L.RG_RAID, function()
    local group = win.pick and G.Get(win.pick)
    local items = { { text = L.RG_RAID, isTitle = true } }
    if not group then return items end
    for _, raid in ipairs(RG.RaidsFor(G.Raids(), group.size)) do
      items[#items + 1] = { text = raid.name, checked = group.raid == raid.id,
        onClick = function() Change(function(copy) copy.raid = raid.id end) end }
    end
    if #items == 1 then items[2] = { text = L.RG_NO_RAIDS, disabled = true } end
    return items
  end, 120, 160)
  E.Raid:SetPoint("TOPLEFT", 338, -26)
  local whenLabel = W.Text(E, "GameFontNormalSmall", L.RG_WHEN)
  whenLabel:SetPoint("TOPLEFT", 478, -12)
  E.When = W.EditBox(E, 140)
  E.When:SetPoint("TOPLEFT", 480, -26)
  Commit(E.When, "when")

  E.Make = W.Text(E, "GameFontHighlightSmall")
  E.Make:SetPoint("TOPLEFT", 12, -56)
  E.Make:SetPoint("RIGHT", -12, 0)
  E.Make:SetWordWrap(true)
  E.Make:SetSpacing(2)

  -- the members
  local inTitle = W.Text(E, "GameFontNormal", L.RG_MEMBERS)
  inTitle:SetPoint("TOPLEFT", 12, -92)
  E.Members = W.ScrollList(E, 18, function(row)
    row:EnableMouse(true)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 4, 0)
    row.Name:SetWidth(190)
    row.Name:SetWordWrap(false)
    row:SetScript("OnEnter", function(self) if self.entry then MemberTip(self, self.entry.n) end end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.Role = ns.CreateFrame("Button", nil, row)
    row.Role:SetPoint("LEFT", 200, 0)
    row.Role:SetSize(84, 18)
    row.Role.Text = W.Text(row.Role, "GameFontHighlightSmall")
    row.Role.Text:SetAllPoints()
    row.Role:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.Role:SetScript("OnClick", function()
      local entry = row.entry
      if not entry or not ns.GameDKP.CanEdit() then return end
      Change(function(copy)
        for _, other in ipairs(copy.members) do
          if other.n == entry.n then other.r = RG.NextRole(other.r) end
        end
      end)
    end)
    W.Tooltip(row.Role, L.RG_ROLE, L.RG_ROLE_TIP)
    row.Remove = W.Button(row, "x", function()
      local entry = row.entry
      if not entry then return end
      Change(function(copy)
        for i, other in ipairs(copy.members) do
          if other.n == entry.n then table.remove(copy.members, i) break end
        end
      end)
    end, 22, { small = true, pad = 6 })
    row.Remove:SetPoint("RIGHT", -2, 0)
    row.Remove:SetHeight(18)
    row.Online = W.Text(row, "GameFontDisableSmall")
    row.Online:SetPoint("RIGHT", row.Remove, "LEFT", -4, 0)
    -- right click: the role, invite, whisper, disenchanter, out of the group
    row:SetScript("OnMouseUp", function(self, button)
      local entry = self.entry
      if button ~= "RightButton" or not entry then return end
      local can = ns.GameDKP.CanEdit()
      local function SetRole(role)
        Change(function(copy)
          for _, other in ipairs(copy.members) do if other.n == entry.n then other.r = role end end
        end)
      end
      local m = ns.GameDKP.Member(entry.n)
      local items = { { text = m and W.ClassName(m.name, m.classFile) or entry.n, isTitle = true } }
      local mainSpec = m and m.key and G.SpecOf(m) or nil
      local main = mainSpec and RG.DefaultRole(m.classFile, mainSpec) or nil
      for _, role in ipairs({ "tank", "heal", "dps" }) do
        items[#items + 1] = { text = RoleText(role) .. (role == main and ("  |cffaaaaaa(" .. L.RG_MAIN_SPEC .. ")|r") or ""), checked = entry.r == role, disabled = not can, onClick = function() SetRole(role) end }
      end
      items[#items + 1] = { text = L.MENU_INVITE, disabled = not (m and m.online) or ns.GameDKP.demo ~= nil, onClick = function()
        local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or rawget(_G, "InviteUnit")
        if invite then pcall(invite, ns.Names.ToServer(entry.n)) end
      end }
      items[#items + 1] = { text = L.MENU_WHISPER, disabled = not ns.Roster.Find(entry.n), onClick = function() UI.DKPWhisper(entry.n) end }
      items[#items + 1] = { text = L.MENU_DE, disabled = not can, onClick = function()
        ns.Settings().dkpDisenchanter = entry.n
        ns.Print(L.DKP_DE_SET:format(entry.n))
      end }
      items[#items + 1] = { text = L.MENU_DKP_ADJUST, disabled = not can or not win.pick, onClick = function()
        UI.DKPAdjust.Open(entry.n, win.pick, "add")
      end }
      items[#items + 1] = { text = "|cffff5a4a" .. L.MENU_REMOVE .. "|r", disabled = not can, onClick = function()
        Change(function(copy)
          for i, other in ipairs(copy.members) do if other.n == entry.n then table.remove(copy.members, i) break end end
        end)
      end }
      W.OpenMenu(self, items, 210)
    end)
  end, function(row, entry)
    row.entry = entry
    local m = ns.GameDKP.Member(entry.n)
    row.Name:SetText(MemberLine(entry.n))
    row.Role.Text:SetText(RoleText(entry.r))
    row.Online:SetText(m and m.online and ("|cff40e040" .. L.RG_ONLINE .. "|r") or "")
    row.Remove:SetShown(ns.GameDKP.CanEdit())
  end)
  E.Members:SetPoint("TOPLEFT", 8, -110)
  E.Members:SetPoint("BOTTOMRIGHT", E, "BOTTOMLEFT", 350, 160)

  -- the raid buffs the planned classes bring, and those missing (Core/RaidGroups.lua RG.BUFFS)
  local buffTitle = W.Text(E, "GameFontNormal", L.RG_BUFFS)
  buffTitle:SetPoint("BOTTOMLEFT", 12, 136)
  E.BuffHint = W.Text(E, "GameFontDisableSmall")
  E.BuffHint:SetPoint("LEFT", buffTitle, "RIGHT", 8, 0)
  E.Buffs = {}
  for i, buff in ipairs(RG.BUFFS) do
    local cell = ns.CreateFrame("Frame", nil, E)
    cell:SetSize(148, 18)
    local col, line = (i - 1) % 5, math.floor((i - 1) / 5)
    cell:SetPoint("BOTTOMLEFT", 12 + col * 152, 112 - line * 22)
    cell.Icon = cell:CreateTexture(nil, "ARTWORK")
    cell.Icon:SetSize(16, 16)
    cell.Icon:SetPoint("LEFT", 0, 0)
    cell.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    cell.Text = W.Text(cell, "GameFontHighlightSmall")
    cell.Text:SetPoint("LEFT", cell.Icon, "RIGHT", 4, 0)
    cell.Text:SetPoint("RIGHT", 0, 0)
    cell.Text:SetWordWrap(false)
    -- the spell's name and icon in the client's language, else UnbrokenGM's own
    local name, _, icon = ns.Try(rawget(_G, "GetSpellInfo"), buff.spell)
    if type(name) ~= "string" and C_Spell and C_Spell.GetSpellInfo then
      local info = ns.Try(C_Spell.GetSpellInfo, buff.spell)
      if type(info) == "table" then name, icon = info.name, info.iconID end
    end
    cell.name = (type(name) == "string" and name or L["RG_BUFF_" .. buff.key]) .. (buff.talent and "*" or "")
    cell.Icon:SetTexture(icon or ("Interface\\Icons\\" .. buff.icon))
    cell.buff = buff
    cell:EnableMouse(true)
    cell:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(self.name)
      GameTooltip:AddLine(L.RG_BUFF_BY:format(UI.OverviewClassLabel(buff.class)), 1, 1, 1)
      if buff.talent then GameTooltip:AddLine(L.RG_BUFF_TALENT, 0.8, 0.8, 0.8, true) end
      GameTooltip:AddLine(self.count and self.count > 0 and L.RG_BUFF_HAVE:format(self.count) or L.RG_BUFF_MISSING,
        self.count and self.count > 0 and 0.3 or 1, self.count and self.count > 0 and 0.9 or 0.35, 0.3)
      GameTooltip:Show()
    end)
    cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
    E.Buffs[i] = cell
  end

  -- who could join
  local outTitle = W.Text(E, "GameFontNormal", L.RG_ADD)
  outTitle:SetPoint("TOPLEFT", 384, -92)
  E.Search = W.EditBox(E, 110)
  E.Search:SetPoint("LEFT", outTitle, "RIGHT", 10, 0)
  E.Search.Hint = W.Text(E.Search, "GameFontDisableSmall", L.DKP_SEARCH)
  E.Search.Hint:SetPoint("LEFT", 2, 0)
  E.Search:SetScript("OnTextChanged", function(self)
    self.Hint:SetShown((self:GetText() or "") == "")
    RGW.Refresh()
  end)
  E.Pool = W.ScrollList(E, 18, function(row)
    row:EnableMouse(true)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 4, 0)
    row.Name:SetPoint("RIGHT", -230, 0)
    row.Name:SetWordWrap(false)
    row.Info = W.Text(row, "GameFontDisableSmall")
    row.Info:SetPoint("RIGHT", -4, 0)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 0.82, 0, 0.1)
    row:SetScript("OnEnter", function(self) if self.member then MemberTip(self, self.member.name) end end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnMouseUp", function(self, button)
      local m = self.member
      local group = win.pick and G.Get(win.pick)
      if not m or not group then return end
      local function AddAs(role)
        if not ns.GameDKP.CanEdit() or #group.members >= group.size then return end
        Change(function(copy) copy.members[#copy.members + 1] = { n = m.name, r = role } end)
      end
      -- the role by the main spec the player chose, else by the talents, where UnbrokenGM knows them
      local spec = m.key and ns.Roster.Find(m.name) and G.SpecOf(m) or nil
      if button ~= "RightButton" then return AddAs(RG.DefaultRole(m.classFile, spec)) end
      -- right click: in as a role, whisper
      local can = ns.GameDKP.CanEdit() and #group.members < group.size
      -- the role of the main spec (or the talents) marked
      local main = spec and RG.DefaultRole(m.classFile, spec) or nil
      local function Mark(role) return role == main and ("  |cffaaaaaa(" .. L.RG_MAIN_SPEC .. ")|r") or "" end
      W.OpenMenu(self, {
        { text = W.ClassName(m.name, m.classFile), isTitle = true },
        { text = RG.RoleIcon("tank") .. " " .. L.MENU_ADD_AS:format(L.RG_ROLE_TANK) .. Mark("tank"), disabled = not can, onClick = function() AddAs("tank") end },
        { text = RG.RoleIcon("heal") .. " " .. L.MENU_ADD_AS:format(L.RG_ROLE_HEAL) .. Mark("heal"), disabled = not can, onClick = function() AddAs("heal") end },
        { text = RG.RoleIcon("dps") .. " " .. L.MENU_ADD_AS:format(L.RG_ROLE_DPS) .. Mark("dps"), disabled = not can, onClick = function() AddAs("dps") end },
        { text = L.MENU_WHISPER, disabled = not ns.Roster.Find(m.name), onClick = function() UI.DKPWhisper(m.name) end },
      }, 250)
    end)
  end, function(row, m)
    row.member = m
    row.Name:SetText(ReadyIcon(m.name) .. W.ClassName(m.name, m.classFile))
    row.Name:SetAlpha(m.online and 1 or 0.55)
    -- the spec (main spec where the player chose one), the level, online
    local spec = SpecOf(m.name)
    row.Info:SetText((spec and (SpecIcon(spec) .. "|cffcccccc" .. (spec.name or "") .. "|r  ") or "") .. (m.level or "")
      .. (m.online and ("  |cff40e040" .. L.RG_ONLINE .. "|r") or ""))
  end)
  E.Pool:SetPoint("TOPLEFT", 380, -110)
  E.Pool:SetPoint("BOTTOMRIGHT", -26, 160)

  -- the group's actions
  E.Invite = W.Button(E, L.RG_INVITE, function()
    if not win.pick then return end
    local invited, offline = G.Invite(win.pick)
    ns.Print(L.RG_INVITED:format(invited, offline))
  end, 100, { small = true })
  E.Invite:SetPoint("BOTTOMLEFT", 10, 10)
  W.Tooltip(E.Invite, L.RG_INVITE, L.RG_INVITE_TIP)
  -- the same start as everywhere (UI.DKPStartRaid), with this group picked
  E.Start = W.Button(E, L.RG_START, function()
    if win.pick then UI.DKPStartRaid.Open(win.pick) end
  end, 130, { small = true })
  E.Start:SetPoint("LEFT", E.Invite, "RIGHT", 6, 0)
  W.Tooltip(E.Start, L.RG_START, L.RG_START_TIP)
  E.Delete = W.Button(E, L.RG_DELETE, function()
    local group = win.pick and G.Get(win.pick)
    if not group then return end
    UI.Confirm(L.RG_DELETE_CONFIRM:format(group.name), { run = function()
      G.Delete(group.id)
      win.pick = nil
      RGW.Refresh()
    end }, L.RG_DELETE, true)
  end, 80, { small = true })
  E.Delete:SetPoint("BOTTOMRIGHT", -10, 10)
  -- save: what is typed in name and date now (they also save when the field is left), sent to the guild
  E.Save = W.Button(E, L.DKP_SAVE, function()
    local group = win.pick and G.Get(win.pick)
    if not group then return end
    if not ns.GameDKP.CanEdit() then ns.Print(L.DKP_ERR_RIGHTS) return end
    local name = (E.Name:GetText() or ""):match("^%s*(.-)%s*$")
    local when = (E.When:GetText() or ""):match("^%s*(.-)%s*$")
    E.Name:ClearFocus()
    E.When:ClearFocus()
    group = G.Get(win.pick) or group
    if (name ~= "" and name ~= group.name) or when ~= (group.when or "") then
      group = G.Change(group.id, function(copy)
        if name ~= "" then copy.name = name end
        copy.when = when ~= "" and when or nil
      end) or group
    end
    ns.Print(L.RG_SAVED:format(group.name))
    RGW.Refresh()
  end, 110)
  E.Save:SetPoint("RIGHT", E.Delete, "LEFT", -10, 0)
  W.Tooltip(E.Save, L.DKP_SAVE, L.RG_SAVE_TIP)
  E.Export = W.Button(E, L.EXPORT_BUTTON, function()
    local group = win.pick and G.Get(win.pick)
    if group then UI.Export.Group(group) end
  end, 50, { small = true })
  E.Export:SetPoint("RIGHT", E.Save, "LEFT", -6, 0)
  W.Tooltip(E.Export, L.EXPORT_BUTTON, L.EXPORT_BUTTON_TIP)
  E.None = W.Text(right, "GameFontDisable", L.RG_PICK_ONE)
  E.None:SetPoint("CENTER")

  -- right, instead: the raid list ---------------------------------------------------------------------
  win.RaidsPanel = ns.CreateFrame("Frame", nil, right)
  win.RaidsPanel:SetAllPoints()
  local R = win.RaidsPanel
  local raidsTitle = W.Text(R, "GameFontNormal", L.RG_RAIDS)
  raidsTitle:SetPoint("TOPLEFT", 12, -12)
  local raidsHint = W.Text(R, "GameFontDisableSmall", L.RG_RAIDS_HINT)
  raidsHint:SetPoint("TOPLEFT", 12, -30)
  raidsHint:SetPoint("RIGHT", -12, 0)
  R.List = W.ScrollList(R, 20, function(row)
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
    row.Name:SetText(raid.name)
    row.Size:SetText(L.RG_PLAYERS:format(raid.size))
    row.Remove:SetShown(ns.GameDKP.CanEdit())
  end)
  R.List:SetPoint("TOPLEFT", 8, -54)
  R.List:SetPoint("BOTTOMRIGHT", -26, 50)
  R.Name = W.EditBox(R, 200)
  R.Name:SetPoint("BOTTOMLEFT", 16, 16)
  R.Name.Hint = W.Text(R.Name, "GameFontDisableSmall", L.RG_RAID_NAME)
  R.Name.Hint:SetPoint("LEFT", 2, 0)
  R.Name:SetScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  R.newSize = 40
  R.Size = W.Segmented(R, { { value = 10, text = "10" }, { value = 20, text = "20" }, { value = 40, text = "40" } }, function(size)
    R.newSize = size
  end)
  R.Size:SetPoint("LEFT", R.Name, "RIGHT", 10, 0)
  for _, button in ipairs(R.Size.buttons) do button:SetWidth(40) end
  R.Size:SetValue(40)
  R.Add = W.Button(R, L.RG_RAID_ADD, function()
    local name = (R.Name:GetText() or ""):match("^%s*(.-)%s*$")
    if name == "" then return end
    local list = {}
    for _, raid in ipairs(G.Raids().list) do list[#list + 1] = raid end
    local id = name:lower():gsub("[^%w]", "")
    if id == "" then id = "raid" .. ns.Now() end
    list[#list + 1] = { id = id .. "-" .. math.random(100, 999), name = name, size = R.newSize }
    G.SaveRaids(list)
    R.Name:SetText("")
    R.Name:ClearFocus()
  end, 90, { small = true })
  R.Add:SetPoint("LEFT", R.Size, "RIGHT", 10, 0)
  R:Hide()

  win:Hide()
end

function RGW.Refresh()
  if not win or not win:IsShown() then return end
  local L = ns.L
  local G = ns.GameRaidGroups
  local RG = ns.RaidGroups
  local can = ns.GameDKP.CanEdit()
  win.Title:SetText((ns.GameDKP.demo and ("|cffff9933" .. L.DKP_DEMO_BANNER .. "|r  ") or "") .. L.RG_TITLE)
  local groups = G.Groups()
  win.List:SetItems(groups)
  win.Empty:SetShown(#groups == 0)
  for _, button in ipairs(win.NewButtons) do button:SetEnabled(can) end
  win.RaidsButton:SetText(win.raidsMode and L.RG_BACK or L.RG_RAIDS)

  -- the raid list instead of a group
  win.RaidsPanel:SetShown(win.raidsMode == true)
  if win.raidsMode then
    win.Editor:Hide()
    win.Editor.None:Hide()
    local raids = {}
    for _, raid in ipairs(G.Raids().list) do raids[#raids + 1] = raid end
    table.sort(raids, function(a, b)
      if a.size ~= b.size then return a.size < b.size end
      return a.name < b.name
    end)
    win.RaidsPanel.List:SetItems(raids)
    for _, control in ipairs({ win.RaidsPanel.Name, win.RaidsPanel.Size, win.RaidsPanel.Add }) do control:SetShown(can) end
    return
  end

  local group = win.pick and G.Get(win.pick)
  if not group then win.pick = nil end
  local E = win.Editor
  E:SetShown(group ~= nil)
  E.None:SetShown(group == nil)
  if not group then return end
  if not E.Name:HasFocus() then E.Name:SetText(group.name) end
  if not E.When:HasFocus() then E.When:SetText(group.when or "") end
  E.Size:SetValue(group.size)
  E.Raid:SetText(G.RaidName(group) or L.RG_RAID)
  for _, control in ipairs({ E.Name, E.When, E.Raid, E.Invite, E.Start, E.Delete, E.Save }) do control:SetEnabled(can) end
  for _, button in ipairs(E.Size.buttons) do if button.value ~= group.size then button:SetEnabled(can) end end

  -- how it is made up
  local make = RG.Composition(group, function(name)
    local m = ns.GameDKP.Member(name)
    return m and m.classFile
  end)
  local classes = {}
  for _, classFile in ipairs(UI.OVERVIEW_CLASSES or {}) do
    local count = make.classes[classFile]
    if count then classes[#classes + 1] = "|c" .. W.ClassHex(classFile) .. count .. " " .. UI.OverviewClassLabel(classFile) .. "|r" end
  end
  local full = #group.members >= group.size
  local RG_ = ns.RaidGroups
  E.Make:SetText(L.RG_MAKEUP_ICONS:format(RG_.RoleIcon("tank"), make.tank, RG_.RoleIcon("heal"), make.heal, RG_.RoleIcon("dps"), make.dps,
    (full and "|cff40e040" or "|cffffd100") .. #group.members .. "/" .. group.size .. "|r")
    .. (#classes > 0 and ("\n" .. table.concat(classes, "  ")) or ""))

  -- the raid buffs: green with how many bring it, red when missing
  local missing = 0
  for i, item in ipairs(RG.Buffs(make.classes)) do
    local cell = E.Buffs[i]
    cell.count = item.count
    if item.count > 0 then
      cell.Text:SetText("|cff40e040" .. cell.name .. "|r" .. (item.count > 1 and (" |cff999999×" .. item.count .. "|r") or ""))
      cell.Icon:SetDesaturated(false)
      cell.Icon:SetAlpha(1)
    else
      missing = missing + 1
      cell.Text:SetText("|cffff5a4a" .. cell.name .. "|r")
      cell.Icon:SetDesaturated(true)
      cell.Icon:SetAlpha(0.6)
    end
  end
  E.BuffHint:SetText(missing > 0 and ("|cffff5a4a" .. L.RG_BUFFS_MISSING:format(missing) .. "|r") or ("|cff40e040" .. L.RG_BUFFS_ALL .. "|r"))

  local members = {}
  for _, entry in ipairs(group.members) do members[#members + 1] = entry end
  -- always by name: a row stays where it is when its role is clicked
  table.sort(members, function(a, b) return ns.Names.Lower(a.n) < ns.Names.Lower(b.n) end)
  E.Members:SetItems(members)
  E.Pool:SetShown(can)
  E.Search:SetShown(can)
  if can then E.Pool:SetItems(Candidates(group, (E.Search:GetText() or ""):lower())) end
end

function RGW.Show()
  if not win then Build() end
  win:Show()
  -- the first group the player is in, else the first one
  if not win.pick then
    local mine = ns.GameRaidGroups.Mine()
    local all = ns.GameRaidGroups.Groups()
    win.pick = (mine[1] or all[1] or {}).id
  end
  RGW.Refresh()
end

function RGW.Toggle()
  if win and win:IsShown() then win:Hide() else RGW.Show() end
end

ns.On("DKP", function() RGW.Refresh() end)
ns.On("ROSTER", function() RGW.Refresh() end)
ns.On("PROFILE", function() RGW.Refresh() end)

-- Create a raid ---------------------------------------------------------------------------------------
-- A raid (raid group) set up and saved in one small window, without opening the raid groups window or
-- starting it: name, size, raid, date. The players are added later (raid groups window) or come with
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
      items[#items + 1] = { text = raid.name, checked = cw.raid == raid.id,
        onClick = function() cw.raid = raid.id; RGW.RefreshCreate() end }
    end
    if #items == 1 then items[2] = { text = L.RG_NO_RAIDS, disabled = true } end
    return items
  end, 170, 200)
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
  cw.Raid:SetText(raid and raid.name or ns.L.RG_RAID)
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
