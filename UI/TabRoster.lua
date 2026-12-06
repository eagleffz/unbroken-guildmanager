-- The roster planner (Game/RosterPlan.lua), a tab for officers only: raid line-ups without a raid.
--   left:   the plans (new, copy, delete), below them the bench of the picked plan
--   middle: eight groups of five slots
--   right:  the guild's members to put in (search, level 60 / online / all)
-- Clicks: a member (or a bench name) goes into the marked slot, else into the first free one; shift-click
-- puts a member onto the bench. A click on a slot marks it; a click on another slot then swaps the two.
-- Right-click on a slot: role, to the bench, out. The bar: the plan's name, the counts of roles and classes,
-- invite the planned players, put the raid into the planned groups.
local _, ns = ...

local UI = ns.UI
local W = ns.Widgets

local LEFT_W, RIGHT_W, GAP = 210, 250, 8
local ROLE_ORDER = { tank = 1, heal = 2, dps = 3 }

local function Gray(text) return "|cff9a917f" .. text .. "|r" end

local function Member(name) return ns.Roster.Find(name) end

-- The role of a name in a plan: the one set there, else what UnbrokenGM knows of the member
local function RoleOf(name, role)
  if role then return role end
  local m = Member(name)
  if not m then return "dps" end
  return ns.RaidGroups.DefaultRole(m.classFile, ns.GameRaidGroups.SpecOf(m))
end

local function NameText(name)
  local m = Member(name)
  if not m then return "|cff999999" .. (tostring(name):match("^[^-]+")) .. "|r" end
  return W.ClassName(m.name, m.classFile) .. (m.online and "" or " |cff707070•|r")
end

local function ClassIcon(classFile, size)
  local coords = rawget(_G, "CLASS_ICON_TCOORDS")
  local c = coords and coords[classFile]
  if not c then return "" end
  return ("|TInterface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes:%d:%d:0:0:256:256:%d:%d:%d:%d|t")
    :format(size, size, c[1] * 256, c[2] * 256, c[3] * 256, c[4] * 256)
end

local function Say(ok, why)
  if ok or not why then return end
  local text = ns.L["ROS_ERR_" .. tostring(why):upper()]
  ns.Print(text or tostring(why))
end

local function Build(panel)
  local L = ns.L
  local RP = ns.RosterPlan
  local RG = ns.RaidGroups
  local view = { show = "60" }
  local page = W.Page(panel)
  local body = page.Body

  -- the bar ---------------------------------------------------------------------------------------------
  view.Name = page:Left(W.EditBox(page.Bar, 170))
  view.Name:SetMaxLetters(40)
  view.Name:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    local text = (self:GetText() or ""):match("^%s*(.-)%s*$")
    if text ~= "" and view.id then RP.Change(view.id, function(w) w.name = text end) end
  end)
  view.Name:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
    view:Refresh()
  end)
  W.Tooltip(view.Name, L.ROS_NAME, L.ROS_NAME_TIP)
  view.New = page:Left(W.Button(page.Bar, L.ROS_NEW, function()
    local plan = RP.New()
    if plan then view.id, view.sel = plan.id, nil end
    view:Refresh()
  end, 80, { small = true }))
  view.Copy = page:Left(W.Button(page.Bar, L.ROS_COPY, function()
    local plan = view.id and RP.Copy(view.id)
    if plan then view.id, view.sel = plan.id, nil end
    view:Refresh()
  end, 80, { small = true }))
  view.Delete = page:Left(W.Button(page.Bar, "|cffff5a4a" .. L.ROS_DELETE .. "|r", function()
    local plan = view.id and RP.Get(view.id)
    if not plan then return end
    UI.Confirm(L.ROS_DELETE_CONFIRM:format(plan.name), { run = function()
      RP.Delete(plan.id)
      view.id, view.sel = nil, nil
      view:Refresh()
    end }, L.ROS_DELETE, true)
  end, 80, { small = true }))
  view.Arrange = page:Right(W.Button(page.Bar, L.ROS_ARRANGE, function()
    if view.id then Say(RP.Arrange(view.id)) end
  end, 130, { small = true }))
  W.Tooltip(view.Arrange, L.ROS_ARRANGE, L.ROS_ARRANGE_TIP)
  view.Invite = page:Right(W.Button(page.Bar, L.ROS_INVITE, function()
    if not view.id then return end
    local sent, offline = RP.Invite(view.id)
    ns.Print(L.ROS_INVITED:format(sent, offline))
  end, 110, { small = true }))
  W.Tooltip(view.Invite, L.ROS_INVITE, L.ROS_INVITE_TIP)
  view.Counts = page:Fill(W.Text(page.Bar, "GameFontHighlightSmall"))

  -- changes of the picked plan, saved at once
  local function Change(fn)
    if not view.id then return end
    RP.Change(view.id, fn)
    view:Refresh()
  end
  -- a name into the marked slot (else the first free one); the mark is used up
  local function PutIn(name, role)
    Change(function(w)
      local slot = view.sel or RP.FreeSlot(w)
      if not slot then ns.Print(L.ROS_FULL) return end
      RP.Place(w, name, slot, role)
    end)
    view.sel = nil
    view:Refresh()
  end

  -- left: the plans, the bench ---------------------------------------------------------------------------
  local left = W.Box(body)
  left:SetPoint("TOPLEFT", 0, 0)
  left:SetPoint("BOTTOMLEFT", 0, 0)
  left:SetWidth(LEFT_W)
  local plansTitle = W.Text(left, "GameFontNormal", L.ROS_PLANS)
  plansTitle:SetPoint("TOPLEFT", 10, -8)
  view.Plans = W.ScrollList(left, 20, function(row)
    row:EnableMouse(true)
    row.Hl = row:CreateTexture(nil, "BACKGROUND")
    row.Hl:SetAllPoints()
    row.Hl:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.18)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 4, 0)
    row.Name:SetPoint("RIGHT", -44, 0)
    row.Name:SetWordWrap(false)
    row.Count = W.Text(row, "GameFontDisableSmall")
    row.Count:SetPoint("RIGHT", -4, 0)
    row:SetScript("OnMouseUp", function(self)
      view.id, view.sel = self.plan.id, nil
      view:Refresh()
    end)
  end, function(row, plan)
    row.plan = plan
    row.Hl:SetShown(plan.id == view.id)
    row.Name:SetText(plan.name)
    row.Count:SetText(#plan.s .. "/" .. RP.SLOTS)
  end)
  view.Plans:Place(6, -28, -6, 230)
  view.PlansEmpty = W.Text(left, "GameFontDisableSmall", L.ROS_NO_PLANS)
  view.PlansEmpty:SetPoint("TOPLEFT", 12, -32)
  view.PlansEmpty:SetPoint("RIGHT", -10, 0)
  view.PlansEmpty:SetWordWrap(true)

  view.BenchTitle = W.Text(left, "GameFontNormal", L.ROS_BENCH)
  view.BenchTitle:SetPoint("BOTTOMLEFT", 10, 210)
  local benchHolder = ns.CreateFrame("Frame", nil, left)
  benchHolder:SetPoint("TOPLEFT", view.BenchTitle, "BOTTOMLEFT", -4, -6)
  benchHolder:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -6, 8)
  view.Bench = W.ScrollList(benchHolder, 18, function(row)
    row:EnableMouse(true)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 4, 0)
    row.Name:SetPoint("RIGHT", -4, 0)
    row.Name:SetWordWrap(false)
    row:SetScript("OnMouseUp", function(self, button)
      if button == "RightButton" then
        local name = self.name
        W.OpenMenu(self, { { text = name:match("^[^-]+"), isTitle = true },
          { text = L.ROS_OUT, onClick = function() Change(function(w) RP.Remove(w, name) end) end } }, 160)
      else
        PutIn(self.name)
      end
    end)
  end, function(row, name)
    row.name = name
    row.Name:SetText(ns.RaidGroups.RoleIcon(RoleOf(name)) .. " " .. NameText(name))
  end)
  view.Bench:Place(0, 0, 0, 0)
  view.BenchHint = W.Text(left, "GameFontDisableSmall", L.ROS_BENCH_HINT)
  view.BenchHint:SetPoint("TOPLEFT", view.BenchTitle, "BOTTOMLEFT", 2, -8)
  view.BenchHint:SetPoint("RIGHT", -10, 0)
  view.BenchHint:SetWordWrap(true)

  -- right: the members ---------------------------------------------------------------------------------
  local right = W.Box(body)
  right:SetPoint("TOPRIGHT", 0, 0)
  right:SetPoint("BOTTOMRIGHT", 0, 0)
  right:SetWidth(RIGHT_W)
  view.Show = W.Segmented(right, {
    { value = "60", text = L.AT_SHOW_60 }, { value = "online", text = L.AT_SHOW_ONLINE }, { value = "all", text = L.AT_SHOW_ALL },
  }, function(value)
    view.show = value
    view:Refresh()
  end)
  view.Show:SetPoint("TOPLEFT", 8, -8)
  view.Show:SetValue(view.show)
  view.Search = W.EditBox(right, RIGHT_W - 28)
  view.Search:SetPoint("TOPLEFT", 14, -36)
  view.Search.Hint = W.Text(view.Search, "GameFontDisableSmall", L.AT_SEARCH)
  view.Search.Hint:SetPoint("LEFT", 2, 0)
  view.Search:HookScript("OnTextChanged", function(self)
    self.Hint:SetShown((self:GetText() or "") == "")
    view:Refresh()
  end)
  view.Pool = W.ScrollList(right, 18, function(row)
    row:EnableMouse(true)
    row.Hl = row:CreateTexture(nil, "BACKGROUND")
    row.Hl:SetAllPoints()
    row.Hl:SetColorTexture(1, 1, 1, 0.04)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 4, 0)
    row.Name:SetPoint("RIGHT", -40, 0)
    row.Name:SetWordWrap(false)
    row.Where = W.Text(row, "GameFontDisableSmall")
    row.Where:SetPoint("RIGHT", -4, 0)
    row:SetScript("OnMouseUp", function(self, button)
      local m = self.m
      if not view.id then ns.Print(L.ROS_PICK_PLAN) return end
      if button == "RightButton" or IsShiftKeyDown() then
        Change(function(w) RP.Place(w, m.name, nil) end)
      else
        PutIn(m.name)
      end
    end)
    row:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:SetText(W.ClassName(self.m.name, self.m.classFile))
      GameTooltip:AddLine(L.ROS_POOL_TIP, 0.8, 0.8, 0.8, true)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, item)
    row.m = item.m
    row.Hl:SetShown(item.index % 2 == 0)
    row.Name:SetText(RG.RoleIcon(item.role) .. " " .. NameText(item.m.name) .. "  |cff8f8268" .. (item.m.level or "") .. "|r")
    row.Where:SetText(item.where or "")
  end)
  view.Pool:Place(6, -62, -6, 8)

  -- middle: eight groups of five -----------------------------------------------------------------------
  local mid = ns.CreateFrame("Frame", nil, body)
  mid:SetPoint("TOPLEFT", left, "TOPRIGHT", GAP, 0)
  mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", -GAP, 0)
  view.Groups = {}
  view.Slots = {}
  local function SlotClick(slot, button)
    if not view.id then ns.Print(L.ROS_PICK_PLAN) return end
    local plan = RP.Get(view.id)
    local w = plan and RP.Open(plan)
    if not w then return end
    local entry = w.slots[slot.slot]
    if button == "RightButton" then
      if not entry then return end
      local name = entry.n
      local items = { { text = NameText(name), isTitle = true } }
      for _, role in ipairs(RG.ROLES) do
        items[#items + 1] = { text = RG.RoleIcon(role) .. " " .. L["RG_ROLE_" .. role:upper()],
          checked = RoleOf(name, entry.r) == role,
          onClick = function() Change(function(c) if c.slots[slot.slot] then c.slots[slot.slot].r = role end end) end }
      end
      items[#items + 1] = { text = L.ROS_TO_BENCH, onClick = function() Change(function(c) RP.Place(c, name, nil) end) end }
      items[#items + 1] = { text = "|cffff5a4a" .. L.ROS_OUT .. "|r", onClick = function() Change(function(c) RP.Remove(c, name) end) end }
      W.OpenMenu(slot, items, 170)
      return
    end
    local marked = view.sel and w.slots[view.sel]
    if view.sel and view.sel ~= slot.slot and marked then
      -- a marked name into this slot (swapped with whoever is here)
      local name = marked.n
      view.sel = nil
      Change(function(c) RP.Place(c, name, slot.slot) end)
      return
    end
    view.sel = view.sel ~= slot.slot and slot.slot or nil
    view:Refresh()
  end
  for g = 1, 8 do
    local box = W.Box(mid)
    box.Title = W.Text(box, "GameFontNormalSmall", L.ROS_GROUP:format(g))
    box.Title:SetPoint("TOPLEFT", 8, -6)
    box.Count = W.Text(box, "GameFontDisableSmall")
    box.Count:SetPoint("TOPRIGHT", -8, -6)
    for i = 1, 5 do
      local slot = ns.CreateFrame("Button", nil, box)
      slot.slot = (g - 1) * 5 + i
      slot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      slot.Bg = slot:CreateTexture(nil, "BACKGROUND")
      slot.Bg:SetAllPoints()
      slot.Bg:SetColorTexture(1, 1, 1, 0.03)
      slot.Mark = slot:CreateTexture(nil, "BORDER")
      slot.Mark:SetAllPoints()
      slot.Mark:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.3)
      slot.Mark:Hide()
      slot.Name = W.Text(slot, "GameFontHighlightSmall")
      slot.Name:SetPoint("LEFT", 4, 0)
      slot.Name:SetPoint("RIGHT", -4, 0)
      slot.Name:SetWordWrap(false)
      slot:SetScript("OnClick", SlotClick)
      slot:SetScript("OnEnter", function(self)
        self.Bg:SetColorTexture(1, 1, 1, 0.09)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.name and NameText(self.name) or L.ROS_EMPTY)
        GameTooltip:AddLine(L.ROS_SLOT_TIP, 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
      end)
      slot:SetScript("OnLeave", function(self)
        self.Bg:SetColorTexture(1, 1, 1, 0.03)
        GameTooltip:Hide()
      end)
      box[i] = slot
      view.Slots[slot.slot] = slot
    end
    view.Groups[g] = box
  end
  -- two columns of four groups, as large as the room allows
  local function Layout()
    local width, height = mid:GetWidth(), mid:GetHeight()
    if not width or width < 50 or not height or height < 50 then return end
    local boxW = (width - GAP) / 2
    local boxH = (height - 3 * GAP) / 4
    local slotH = math.max(14, math.min(24, (boxH - 30) / 5))
    for g, box in ipairs(view.Groups) do
      local col, row = (g - 1) % 2, math.floor((g - 1) / 2)
      box:ClearAllPoints()
      box:SetPoint("TOPLEFT", col * (boxW + GAP), -row * (boxH + GAP))
      box:SetSize(boxW, boxH)
      for i = 1, 5 do
        box[i]:ClearAllPoints()
        box[i]:SetPoint("TOPLEFT", 6, -24 - (i - 1) * (slotH + 1))
        box[i]:SetPoint("RIGHT", -6, 0)
        box[i]:SetHeight(slotH)
      end
    end
  end
  mid:SetScript("OnSizeChanged", Layout)
  view.NoPlan = W.Text(mid, "GameFontDisable", L.ROS_NO_PLAN)
  view.NoPlan:SetPoint("CENTER")

  function view:Refresh()
    if not panel:IsVisible() then return end
    Layout()
    local plans = RP.List()
    if self.id and not RP.Get(self.id) then self.id, self.sel = nil, nil end
    if not self.id and plans[1] then self.id = plans[1].id end
    local plan = self.id and RP.Get(self.id)
    for i, p in ipairs(plans) do p.index = i end
    self.Plans:SetItems(plans)
    self.PlansEmpty:SetShown(#plans == 0)
    if not self.Name:HasFocus() then self.Name:SetText(plan and plan.name or "") end
    for _, control in ipairs({ self.Name, self.Copy, self.Delete, self.Invite, self.Arrange }) do control:SetEnabled(plan ~= nil) end
    self.NoPlan:SetShown(plan == nil)

    -- the slots, the counts
    local w = plan and RP.Open(plan) or { slots = {}, bench = {} }
    local roles, classes, classOrder = { tank = 0, heal = 0, dps = 0 }, {}, {}
    local planned = 0
    for g, box in ipairs(self.Groups) do
      box:SetShown(plan ~= nil)
      local n = 0
      for i = 1, 5 do
        local slot = box[i]
        local e = w.slots[slot.slot]
        slot.name = e and e.n or nil
        slot.Mark:SetShown(self.sel == slot.slot)
        if e then
          n = n + 1
          local role = RoleOf(e.n, e.r)
          roles[role] = (roles[role] or 0) + 1
          local m = Member(e.n)
          if m and m.classFile then
            if not classes[m.classFile] then classOrder[#classOrder + 1] = m.classFile end
            classes[m.classFile] = (classes[m.classFile] or 0) + 1
          end
          slot.Name:SetText(RG.RoleIcon(role) .. " " .. NameText(e.n))
        else
          slot.Name:SetText(Gray(self.sel == slot.slot and L.ROS_MARKED or "–"))
        end
      end
      planned = planned + n
      box.Count:SetText(Gray(n .. "/5"))
      box.Title:SetText(L.ROS_GROUP:format(g))
    end
    table.sort(classOrder)
    local parts = { (planned .. "/" .. RP.SLOTS),
      RG.RoleIcon("tank") .. roles.tank .. "  " .. RG.RoleIcon("heal") .. roles.heal .. "  " .. RG.RoleIcon("dps") .. roles.dps }
    local cls = {}
    for _, classFile in ipairs(classOrder) do cls[#cls + 1] = ClassIcon(classFile, 14) .. classes[classFile] end
    if #cls > 0 then parts[#parts + 1] = table.concat(cls, " ") end
    self.Counts:SetText(plan and table.concat(parts, "   ·   ") or "")

    -- the bench
    self.BenchTitle:SetText(L.ROS_BENCH .. Gray(" (" .. #w.bench .. ")"))
    self.Bench:SetItems(plan and w.bench or {})
    self.BenchHint:SetShown(plan ~= nil and #w.bench == 0)

    -- the members: where each is in the plan
    local query = ns.Names.Lower(self.Search:GetText() or "")
    local items = {}
    for _, m in ipairs(ns.Roster.Members()) do
      local fits = (self.show == "all") or (self.show == "60" and (m.level or 0) >= 60) or (self.show == "online" and m.online)
      if fits and (query == "" or ns.Names.Lower(m.name):find(query, 1, true)) then
        local where, at = RP.Locate(w, m.name)
        items[#items + 1] = { m = m, role = RoleOf(m.name), placed = where ~= nil,
          where = where == "slot" and ("|cff40e040" .. L.ROS_IN_GROUP:format(math.floor((at - 1) / 5) + 1) .. "|r")
            or where == "bench" and ("|cffffd100" .. L.ROS_ON_BENCH .. "|r") or nil }
      end
    end
    table.sort(items, function(a, b)
      if a.placed ~= b.placed then return not a.placed end
      if a.role ~= b.role then return (ROLE_ORDER[a.role] or 9) < (ROLE_ORDER[b.role] or 9) end
      if (a.m.classFile or "") ~= (b.m.classFile or "") then return (a.m.classFile or "") < (b.m.classFile or "") end
      return a.m.name < b.m.name
    end)
    for i, item in ipairs(items) do item.index = i end
    self.Pool:SetItems(items)
  end

  function view:OnShow() self:Refresh() end
  ns.On("ROSTERPLAN", function() view:Refresh() end)
  ns.On("ROSTER", function() view:Refresh() end)
  return view
end

UI.RegisterTab("roster", 10.82, "TAB_ROSTER", Build, nil, function() return ns.GameDKP.CanEdit() end)
