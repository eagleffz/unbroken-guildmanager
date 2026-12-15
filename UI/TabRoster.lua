-- The raid planner (Game/RosterPlan.lua): drafts of raid line-ups (officers only), the published raids and the archive (UI/RaidArchive.lua)
-- (raid groups, Game/RaidGroups.lua: the whole guild sees them, read-only for everyone but the officers).
--   left:   drafts and published raids (new, copy, delete), below them the bench of the picked one
--   top:    date, DKP pool, publish (a draft), CSV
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
-- the raid mark star (the game's font has no ★): before the raids the player is planned in
local STAR = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12:0:0|t "

local function Gray(text) return "|cff9a917f" .. text .. "|r" end

local function Member(name) return ns.Roster.Find(name) end

-- The role of a name in a plan: the one set there, else what UnbrokenGM knows of the member
local function RoleOf(name, role)
  if role then return role end
  local m = Member(name)
  if not m then return "dps" end
  return ns.RaidGroups.DefaultRole(m.classFile, ns.GameRaidGroups.SpecOf(m))
end

-- extClass: the class given to a player from outside the guild (in the class colour then), nil: grey
local function NameText(name, extClass)
  local m = Member(name)
  if not m then
    local short = tostring(name):match("^[^-]+")
    return (extClass and W.ClassName(short, extClass) or ("|cff999999" .. short .. "|r"))
      .. " |cff707070" .. ns.L.ROS_EXTERNAL_TAG .. "|r"
  end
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
  -- the size (10, 20, 40) and the target: a raid of the raid list (the Raid groups window keeps it)
  local function RaidOf(id)
    return id and RG.RaidById(ns.GameRaidGroups.Raids(), id) or nil
  end
  view.RaidOf = RaidOf
  -- a line-up still named after its raid (or new) takes the new raid's name
  local function Rename(w, old, new)
    if new and (w.name == L.ROS_NEW_NAME or (old and w.name == old.name)) then w.name = new.name end
  end
  view.Size = page:Left(W.MenuButton(page.Bar, "", function()
    local plan = view.id and RP.Get(view.id)
    local items = { { text = L.ROS_SIZE, isTitle = true } }
    for _, size in ipairs(RG.SIZES) do
      items[#items + 1] = { text = L.ROS_SIZE_N:format(size), checked = plan and plan.size == size,
        onClick = function()
          view:Change(function(w)
            RP.Resize(w, size)
            local raid = RaidOf(w.raid)
            if raid and raid.size ~= size then
              local fits = RG.RaidsFor(ns.GameRaidGroups.Raids(), size)
              Rename(w, raid, fits[1])
              w.raid = fits[1] and fits[1].id or nil
            end
          end)
        end }
    end
    return items
  end, 70, 120))
  view.Target = page:Left(W.MenuButton(page.Bar, "", function()
    local plan = view.id and RP.Get(view.id)
    local items = { { text = L.ROS_TARGET, isTitle = true },
      { text = L.ROS_TARGET_NONE, checked = plan and not plan.raid, onClick = function()
        view:Change(function(w) w.raid = nil end)
      end } }
    for _, raid in ipairs(ns.GameRaidGroups.Raids().list) do
      items[#items + 1] = { text = ns.LootTables.IconText(raid.id) .. raid.name .. Gray("  " .. L.ROS_SIZE_N:format(raid.size)),
        checked = plan and plan.raid == raid.id,
        onClick = function()
          view:Change(function(w)
            Rename(w, RaidOf(w.raid), raid)
            w.raid = raid.id
            if w.size ~= raid.size then RP.Resize(w, raid.size) end
          end)
        end }
    end
    -- the raid list is kept in the Raid groups window (Molten Core, Blackwing Lair ... added there)
    items[#items + 1] = { text = Gray(L.ROS_EDIT_RAIDS), onClick = function() UI.RaidGroups.Raids() end }
    return items
  end, 130, 220), 4)
  W.Tooltip(view.Target, L.ROS_TARGET, L.ROS_TARGET_TIP)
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
  -- the line-up into the archive (UI/RaidArchive.lua) or back; also by right-click in the list
  view.Archive = page:Left(W.Button(page.Bar, L.RA_ARCHIVE_BTN, function()
    local plan = view.id and RP.Get(view.id)
    if not plan then return end
    ns.GameRaidLog.SetArchived(plan.id, not ns.GameRaidLog.Archived(plan.id))
    view:Refresh()
  end, 90, { small = true }))
  W.Tooltip(view.Archive, L.RA_ARCHIVE, L.RA_ARCHIVE_TIP)
  view.Arrange = W.Button(page.Bar, L.ROS_ARRANGE, function()
    if view.id then Say(RP.Arrange(view.id)) end
  end, 130, { small = true })
  W.Tooltip(view.Arrange, L.ROS_ARRANGE, L.ROS_ARRANGE_TIP)
  view.Invite = W.Button(page.Bar, L.ROS_INVITE, function()
    if not view.id then return end
    local sent, offline = RP.Invite(view.id)
    ns.Print(L.ROS_INVITED:format(sent, offline))
  end, 110, { small = true })
  W.Tooltip(view.Invite, L.ROS_INVITE, L.ROS_INVITE_TIP)
  -- the DKP raid for this line-up, in its DKP pool (the pool picked above the groups)
  view.StartRaid = W.Button(page.Bar, L.ROS_START_RAID, function(self)
    if not view.id then return end
    -- (loot system "both": the loot type picked above the groups, else asked here)
    local plan = RP.Get(view.id)
    UI.PickLoot(self, function(loot)
      if not view.id then return end
      Say(RP.StartRaid(view.id, loot))
      view:Refresh()
    end, plan and plan.loot)
  end, 110, { small = true })
  W.Tooltip(view.StartRaid, L.ROS_START_RAID, L.ROS_START_RAID_TIP)
  view.Counts = page:Fill(W.Text(page.Bar, "GameFontHighlightSmall"))

  -- changes of the picked plan, saved at once
  local function Change(fn)
    if not view.id then return end
    RP.Change(view.id, fn)
    view:Refresh()
  end
  function view:Change(fn) Change(fn) end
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
  -- one from the list of externals (RP.ExternalList) into the plan with its role and class; bench: onto it
  local function PutExternal(ext, bench)
    if not view.id then ns.Print(L.ROS_PICK_PLAN) return end
    Change(function(w)
      local slot = not bench and (view.sel or RP.FreeSlot(w)) or nil
      if not bench and not slot then ns.Print(L.ROS_FULL) return end
      RP.Place(w, ext.n, slot, ext.r)
      if ext.c and not RP.ClassOf(w, ext.n) then RP.SetClass(w, ext.n, ext.c) end
    end)
    view.sel = nil
    view:Refresh()
  end

  -- the class of a player from outside the guild: a menu of the classes (and "unknown"); done(classFile)
  local function ClassMenu(anchor, name, current, done)
    local names = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE") or {}
    local items = { { text = L.ROS_EXTERNAL_CLASS:format(tostring(name):match("^[^-]+")), isTitle = true } }
    for _, classFile in ipairs(RG.CLASSES) do
      items[#items + 1] = { text = ClassIcon(classFile, 14) .. " " .. W.ClassName(names[classFile] or classFile, classFile),
        checked = current == classFile, onClick = function() done(classFile) end }
    end
    items[#items + 1] = { text = L.ROS_EXTERNAL_NO_CLASS, checked = current == nil, onClick = function() done(nil) end }
    W.OpenMenu(anchor, items, 170)
  end
  -- the menu entry that changes it, for a name that is no guild member (nil for members)
  local function ClassItem(anchor, name)
    if Member(name) then return nil end
    local plan = view.id and RP.Get(view.id)
    local current = plan and RG.ExternalClass(plan.x, name)
    return { text = L.ROS_EXTERNAL_SET_CLASS, onClick = function()
      ClassMenu(anchor, name, current, function(classFile) Change(function(c) RP.SetClass(c, name, classFile) end) end)
    end }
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
    row:SetScript("OnMouseUp", function(self, button)
      local p = self.plan
      -- the archive (UI/RaidArchive.lua): its heading the history, a raid that ran, a line-up put away
      if p.archive then UI.RaidArchive.Show(view, "*") return end
      if p.log then UI.RaidArchive.Show(view, p.log.id) return end
      if not p.id then return end
      if button == "RightButton" then UI.RaidArchive.PlanMenu(self, p) return end
      view.id, view.sel, view.log = p.id, nil, nil
      view:Refresh()
    end)
    row:SetScript("OnEnter", function(self)
      local plan = self.plan
      if not plan.id then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(plan.name)
      GameTooltip:AddLine(plan.published and L.ROS_PUBLISHED_TIP or L.ROS_DRAFT_TIP, 0.8, 0.8, 0.8, true)
      if plan.when then GameTooltip:AddLine(L.ROS_WHEN .. ": " .. plan.when, 1, 1, 1) end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, plan)
    row.plan = plan
    if plan.log then
      row.Hl:SetShown(view.log == plan.log.id)
      local text, count = UI.RaidArchive.RowText(plan)
      row.Name:SetText(text)
      row.Count:SetText(count)
      return
    end
    if plan.head then
      -- a heading: the drafts, the published raids
      row.Hl:SetShown(plan.archive == true and view.log == "*")
      row.Name:SetText("|cffffd100" .. plan.head .. "|r")
      row.Count:SetText("")
      return
    end
    row.Hl:SetShown(plan.id == view.id and not view.log)
    local mine = false
    for _, e in ipairs(plan.s) do
      if ns.Names.Same(e[2], ns.PlayerName()) then mine = true end
    end
    for _, n in ipairs(plan.b) do
      if ns.Names.Same(n, ns.PlayerName()) then mine = true end
    end
    row.Name:SetText("  " .. (mine and STAR or "") .. plan.name .. (plan.when and Gray("  " .. plan.when) or ""))
    row.Count:SetText(#plan.s .. "/" .. (plan.size or RP.SLOTS))
  end)
  view.Plans:Place(6, -28, -6, 8)
  view.PlansEmpty = W.Text(left, "GameFontDisableSmall", L.ROS_NO_PLANS)
  view.PlansEmpty:SetPoint("TOPLEFT", 12, -32)
  view.PlansEmpty:SetPoint("RIGHT", -10, 0)
  view.PlansEmpty:SetWordWrap(true)

  -- the bench: a box to the right of the groups (placed by Layout below, in the middle part)
  local benchBox = W.Box(left)
  view.BenchBox = benchBox
  view.BenchTitle = W.Text(benchBox, "GameFontNormalSmall", L.ROS_BENCH)
  view.BenchTitle:SetPoint("TOPLEFT", 8, -6)
  local benchHolder = ns.CreateFrame("Frame", nil, benchBox)
  benchHolder:SetPoint("TOPLEFT", 4, -22)
  benchHolder:SetPoint("BOTTOMRIGHT", -4, 6)
  view.Bench = W.ScrollList(benchHolder, 18, function(row)
    row:EnableMouse(true)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 4, 0)
    row.Name:SetPoint("RIGHT", -4, 0)
    row.Name:SetWordWrap(false)
    row:SetScript("OnMouseUp", function(self, button)
      if not view.can then return end
      if button == "RightButton" then
        local name = self.name
        local items = { { text = name:match("^[^-]+"), isTitle = true } }
        items[#items + 1] = ClassItem(self, name)
        items[#items + 1] = { text = L.ROS_OUT, onClick = function() Change(function(w) RP.Remove(w, name) end) end }
        W.OpenMenu(self, items, 160)
      else
        PutIn(self.name)
      end
    end)
  end, function(row, name)
    row.name = name
    row.Name:SetText(ns.RaidGroups.RoleIcon(RoleOf(name)) .. " " .. NameText(name, RG.ExternalClass(view.x, name)))
  end)
  view.Bench:Place(0, 0, 0, 0)
  view.BenchHint = W.Text(benchBox, "GameFontDisableSmall", L.ROS_BENCH_HINT)
  view.BenchHint:SetPoint("TOPLEFT", view.BenchTitle, "BOTTOMLEFT", 0, -8)
  view.BenchHint:SetPoint("RIGHT", -8, 0)
  view.BenchHint:SetJustifyH("LEFT")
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
  view.Search = W.EditBox(right, RIGHT_W - 120)
  -- only the characters the officers marked raid ready (Game/Profile.lua), with any of the three above;
  -- kept in settings.rosReady
  view.Ready = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, right, "UICheckButtonTemplate"))
  view.Ready:SetSize(22, 22)
  view.Ready:SetPoint("LEFT", view.Search, "RIGHT", 6, 0)
  view.Ready:SetChecked(ns.Settings().rosReady == true)
  view.Ready:SetScript("OnClick", function(self)
    ns.Settings().rosReady = self:GetChecked() and true or nil
    view:Refresh()
  end)
  view.Ready.Label = W.Text(right, "GameFontHighlightSmall", L.READY_FACT)
  view.Ready.Label:SetPoint("LEFT", view.Ready, "RIGHT", 0, 0)
  W.Tooltip(view.Ready, L.READY_FACT, L.ROS_READY_TIP)
  view.Search:SetPoint("TOPLEFT", 14, -36)
  view.Search.Hint = W.Text(view.Search, "GameFontDisableSmall", L.AT_SEARCH)
  view.Search.Hint:SetPoint("LEFT", 2, 0)
  view.Search:HookScript("OnTextChanged", function(self)
    self.Hint:SetShown((self:GetText() or "") == "")
    view:Refresh()
  end)
  -- someone from outside the guild (a friend, another guild's player): the name typed into the search, a
  -- role picked from the menu; then a plain name in the plan like any other (shown grey, invited too)
  view.External = W.Button(right, L.ROS_EXTERNAL, function(self)
    if not view.can then return end
    if not view.id then ns.Print(L.ROS_PICK_PLAN) return end
    local name = (view.Search:GetText() or ""):gsub("[|%c%d]", ""):match("^%s*(.-)%s*$")
    if name == "" or #name > 40 then ns.Print(L.ROS_EXTERNAL_EMPTY) return end
    local m = ns.Roster.Find(name)
    if m then
      PutIn(m.name)
      view.Search:SetText("")
      return
    end
    -- the role, then the class (into the marked place, else the first free one)
    local button = self
    local items = { { text = name, isTitle = true } }
    for _, role in ipairs(RG.ROLES) do
      items[#items + 1] = { text = RG.RoleIcon(role) .. " " .. L["RG_ROLE_" .. role:upper()], onClick = function()
        ClassMenu(button, name, nil, function(classFile)
          Change(function(w)
            local slot = view.sel or RP.FreeSlot(w)
            if not slot then ns.Print(L.ROS_FULL) return end
            RP.Place(w, name, slot, role)
            RP.SetClass(w, name, classFile)
          end)
          RP.SaveExternal(name, classFile, role)
          view.sel = nil
          view.Search:SetText("")
          view:Refresh()
        end)
      end }
    end
    W.OpenMenu(self, items, 170)
  end, RIGHT_W - 28, { small = true })
  view.External:SetPoint("TOPLEFT", 14, -62)
  W.Tooltip(view.External, L.ROS_EXTERNAL, L.ROS_EXTERNAL_TIP)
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
      local m, ext = self.m, self.ext
      if ext and button == "RightButton" then
        -- one from the list of externals: onto the bench, or out of the list
        W.OpenMenu(self, { { text = NameText(ext.n, ext.c), isTitle = true },
          { text = L.ROS_TO_BENCH, onClick = function() PutExternal(ext, true) end },
          { text = "|cffff5a4a" .. L.ROS_EXT_FORGET .. "|r", onClick = function() RP.ForgetExternal(ext.n) end } }, 180)
        return
      end
      if not view.id then ns.Print(L.ROS_PICK_PLAN) return end
      if ext then PutExternal(ext, IsShiftKeyDown()) return end
      if button == "RightButton" or IsShiftKeyDown() then
        Change(function(w) RP.Place(w, m.name, nil) end)
      else
        PutIn(m.name)
      end
    end)
    row:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:SetText(self.ext and NameText(self.ext.n, self.ext.c) or W.ClassName(self.m.name, self.m.classFile))
      GameTooltip:AddLine(self.ext and L.ROS_EXT_LIST_TIP or L.ROS_POOL_TIP, 0.8, 0.8, 0.8, true)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, item)
    row.m, row.ext = item.m, item.ext
    row.Hl:SetShown(item.index % 2 == 0)
    row.Name:SetText(RG.RoleIcon(item.role) .. " " .. NameText(item.m.name, item.ext and item.ext.c) .. "  |cff8f8268" .. (item.m.level or "") .. "|r")
    row.Where:SetText(item.where or "")
  end)
  view.Pool:Place(6, -90, -6, 8)

  -- middle: eight groups of five -----------------------------------------------------------------------
  local mid = ns.CreateFrame("Frame", nil, body)
  mid:SetPoint("TOPLEFT", left, "TOPRIGHT", GAP, 0)
  mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", -GAP, 0)
  view.Mid, view.Right, view.Body = mid, right, body
  view.BenchBox:SetParent(mid)
  UI.RaidArchive.Attach(view, left)

  -- above the groups: the date, the DKP pool, publish (a draft), CSV ---------------------------------
  -- two rows: date, pool, publish, CSV; below them the loot (type and its settings)
  local STRIP_H = 78
  local strip = ns.CreateFrame("Frame", nil, mid)
  strip:SetPoint("TOPLEFT", 0, 0)
  strip:SetPoint("TOPRIGHT", 0, 0)
  strip:SetHeight(STRIP_H - 4)
  view.Strip = strip
  local row1 = ns.CreateFrame("Frame", nil, strip)
  row1:SetPoint("TOPLEFT", 0, 0)
  row1:SetPoint("TOPRIGHT", 0, 0)
  row1:SetHeight(22)
  local row2 = ns.CreateFrame("Frame", nil, strip)
  row2:SetPoint("TOPLEFT", 0, -25)
  row2:SetPoint("TOPRIGHT", 0, -25)
  row2:SetHeight(22)
  -- the third line: what is done with the line-up (in the bar above they ran into each other)
  local row3 = ns.CreateFrame("Frame", nil, strip)
  row3:SetPoint("TOPLEFT", 0, -50)
  row3:SetPoint("TOPRIGHT", 0, -50)
  row3:SetHeight(22)
  local before
  for _, button in ipairs({ view.StartRaid, view.Invite, view.Arrange }) do
    button:SetParent(row3)
    button:ClearAllPoints()
    if before then button:SetPoint("LEFT", before, "RIGHT", 6, 0) else button:SetPoint("LEFT", 0, 0) end
    before = button
  end
  -- the line-up's roster of the loot council (Game/LootWish.lua): its class priorities and wish lists count
  -- in the raid started from it
  local ROSTER_ICON = "Interface\\Icons\\INV_Misc_Note_02"
  -- (picked or made right here: a new roster takes the line-up's name, its players count as members)
  function view.RosterItems(withTitle)
    local LW = ns.GameLW
    local plan = view.id and RP.Get(view.id)
    if not plan or not LW then return {} end
    local now = LW.RosterOfPlan(plan.id)
    local items = {}
    if withTitle then items[1] = { text = L.LW_PLAN_ROSTER, isTitle = true } end
    items[#items + 1] = { text = Gray(L.LW_PLAN_ROSTER_NONE), checked = now == nil, onClick = function() Say(LW.SetPlanRoster(plan.id, nil)) end }
    for _, r in ipairs(LW.Rosters()) do
      items[#items + 1] = { text = W.IconText(ROSTER_ICON) .. r.n, checked = now ~= nil and now.k == r.k,
        onClick = function() Say(LW.SetPlanRoster(plan.id, r.k)) end }
    end
    items[#items + 1] = { text = "|cff4ce64c+ " .. L.LW_PLAN_ROSTER_NEW .. "|r", onClick = function()
      local ok, why, k = LW.NewRoster(plan.name)
      if not ok then Say(ok, why) return end
      Say(LW.SetPlanRoster(plan.id, k))
    end }
    items[#items + 1] = { text = Gray(L.LW_PLAN_ROSTER_EDIT), onClick = function() UI.SelectTab("lootcouncil") end }
    return items
  end
  view.LootRoster = W.MenuButton(row3, "", function() return view.RosterItems(true) end, 110, 200)
  view.LootRoster:SetPoint("RIGHT", 0, 0)
  W.Tooltip(view.LootRoster, L.LW_PLAN_ROSTER, L.LW_PLAN_ROSTER_TIP)
  view.LootRosterLabel = W.Text(row3, "GameFontNormalSmall", L.LW_PLAN_ROSTER)
  view.LootRosterLabel:SetPoint("RIGHT", view.LootRoster, "LEFT", -6, 0)
  view.State = W.Text(row1, "GameFontNormalSmall")
  view.State:SetPoint("LEFT", 2, 0)
  local whenLabel = W.Text(row1, "GameFontNormalSmall", L.ROS_WHEN)
  whenLabel:SetPoint("LEFT", view.State, "RIGHT", 12, 0)
  view.When = W.EditBox(row1, 80)
  view.When:SetPoint("LEFT", whenLabel, "RIGHT", 6, 0)
  view.When:SetMaxLetters(40)
  view.When:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    local text = (self:GetText() or ""):match("^%s*(.-)%s*$")
    if view.id then RP.Change(view.id, function(w) w.when = text ~= "" and text or nil end) end
  end)
  view.When:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
    view:Refresh()
  end)
  W.Tooltip(view.When, L.ROS_WHEN, L.ROS_WHEN_TIP)
  local poolLabel = W.Text(row1, "GameFontNormalSmall", L.ROS_POOL)
  poolLabel:SetPoint("LEFT", view.When, "RIGHT", 12, 0)
  -- the pool's text: its own (a draft: the general one until it is published), the general one, another's
  local function PoolText(plan)
    if not plan then return "" end
    if plan.pool == "~" then return L.ROS_POOL_GENERAL end
    if plan.pool and plan.pool ~= plan.id then
      local group = ns.GameRaidGroups.Get(plan.pool)
      return group and L.ROS_POOL_OF:format(group.name) or L.ROS_POOL_GENERAL
    end
    return L.ROS_POOL_OWN
  end
  view.PoolButton = W.MenuButton(row1, "", function()
    local plan = view.id and RP.Get(view.id)
    if not plan then return {} end
    local own = not plan.pool or plan.pool == plan.id
    local items = { { text = L.ROS_POOL, isTitle = true },
      { text = ns.LootTables.IconText(plan.raid or "") .. L.ROS_POOL_OWN .. (plan.published and "" or Gray("  " .. L.ROS_POOL_OWN_LATER)), checked = own,
        onClick = function() view:Change(function(w) w.pool = nil end) end },
      { text = W.IconText("Interface\\Icons\\INV_Misc_Coin_02") .. L.ROS_POOL_GENERAL, checked = plan.pool == "~",
        onClick = function() view:Change(function(w) w.pool = "~" end) end } }
    for _, group in ipairs(ns.GameRaidGroups.Pools()) do
      if group.id ~= plan.id then
        items[#items + 1] = { text = ns.LootTables.IconText(group.raid or "") .. L.ROS_POOL_OF:format(group.name), checked = plan.pool == group.id,
          onClick = function() view:Change(function(w) w.pool = group.id end) end }
      end
    end
    return items
  end, 125, 240)
  view.PoolButton:SetPoint("LEFT", poolLabel, "RIGHT", 6, 0)
  W.Tooltip(view.PoolButton, L.ROS_POOL, L.ROS_POOL_PICK_TIP)
  -- how the raid's loot goes (the loot system "both": picked per raid; else the guild's loot system)
  local LOOT_ICON = { dkp = "Interface\\Icons\\INV_Misc_Coin_02", sr = "Interface\\Icons\\INV_Scroll_03",
    lc = "Interface\\Icons\\INV_Misc_Book_09" }
  local LOOT_TEXT = { dkp = W.IconText(LOOT_ICON.dkp) .. L.LOOT_PICK_DKP, sr = W.IconText(LOOT_ICON.sr) .. L.LOOT_PICK_SR,
    lc = W.IconText(LOOT_ICON.lc) .. L.LOOT_PICK_LC }
  local lootLabel = W.Text(row2, "GameFontNormalSmall", L.ROS_LOOT)
  lootLabel:SetPoint("LEFT", 2, 0)
  view.LootButton = W.MenuButton(row2, "", function()
    local plan = view.id and RP.Get(view.id)
    if not plan then return {} end
    -- step 1: the loot type; soft reserves and the loot council go on with their settings (step 2)
    local items = { { text = L.ROS_STEP_TYPE, isTitle = true },
      { text = W.IconText("Interface\\Icons\\INV_Misc_QuestionMark") .. L.ROS_LOOT_ASK, checked = not plan.loot, onClick = function() view:Change(function(w) w.loot = nil end) end } }
    for _, key in ipairs({ "dkp", "sr", "lc" }) do
      items[#items + 1] = { text = LOOT_TEXT[key] .. ((key == "sr" or key == "lc") and Gray("  " .. L.ROS_STEP_MORE) or ""),
        checked = plan.loot == key,
        onClick = function()
          view:Change(function(w) w.loot = key end)
          if (key == "sr" or key == "lc") and view.OpenOpts then view.OpenOpts() end
        end }
    end
    return items
  end, 125, 240)
  view.LootButton:SetPoint("LEFT", lootLabel, "RIGHT", 6, 0)
  W.Tooltip(view.LootButton, L.ROS_LOOT, L.ROS_LOOT_TIP)
  -- the button's text: the raid's choice, or (another loot system than "both") the guild's, fixed
  function view.LootText(plan)
    local system = ns.GameDKP.Config().system
    if system ~= "both" then return Gray(LOOT_TEXT[system] or system) end
    return plan and plan.loot and LOOT_TEXT[plan.loot] or L.ROS_LOOT_ASK
  end

  -- the raid's own loot settings (Core/DKP.lua LootOpts), for the loot type picked (asked at the start:
  -- both kinds). Unset: the guild's (Management), shown grey. Click: the next value, right-click: back.
  local CYCLE = {
    srMax = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }, hrMax = { 0, 1, 2, 3, 4, 5 }, srQuality = { 2, 3, 4, 5 },
    lcTime = { 20, 30, 45, 60, 90, 120, 180, 300 }, lcVotes = { "open", "anon" },
  }
  local function QualityName(q)
    local colors = rawget(_G, "ITEM_QUALITY_COLORS")
    local c = colors and colors[q]
    local name = rawget(_G, "ITEM_QUALITY" .. q .. "_DESC") or tostring(q)
    return c and c.hex and (c.hex .. name .. "|r") or name
  end
  local function OptValue(key, value)
    if key == "hrMax" and value == 0 then return L.RES_HMAX_HOST end
    if key == "srQuality" then return QualityName(value) end
    if key == "lcTime" then return L.LOOT_VAL_SECONDS:format(value) end
    if key == "lcVotes" then return value == "open" and L.LOOT_VAL_OPEN or L.LOOT_VAL_ANON end
    return tostring(value)
  end
  -- the settings of the loot type picked (step 2): none for DKP (its rules) and "ask at the start"
  local function OptKeys(plan)
    local loot = plan and plan.loot
    local keys = {}
    if loot == "sr" then
      for _, key in ipairs({ "srMax", "hrMax", "srQuality" }) do keys[#keys + 1] = key end
    end
    if loot == "lc" then
      for _, key in ipairs({ "lcTime", "lcVotes" }) do keys[#keys + 1] = key end
    end
    return keys
  end
  local function Step(key, current, by)
    local list = CYCLE[key]
    local at = 1
    for i, value in ipairs(list) do if value == current then at = i end end
    return list[(at - 1 + by) % #list + 1]
  end
  -- grouped by system: a heading for soft reserves and one for the loot council, the settings below each
  -- (the raid's own value gold, the guild's grey); the hint at the top, back to the guild's at the end
  local OPT_SHORT = { srMax = "ROS_OPT_SRMAX", hrMax = "ROS_OPT_HRMAX", srQuality = "LOOT_OPT_QUALITY",
    lcTime = "LOOT_OPT_TIME", lcVotes = "LOOT_OPT_VOTES" }
  local GROUPS = { { title = "LOOT_PICK_SR", keys = { "srMax", "hrMax", "srQuality" } },
    { title = "LOOT_PICK_LC", keys = { "lcTime", "lcVotes" } } }
  local function OptItems()
    local plan = view.id and RP.Get(view.id)
    if not plan then return {} end
    local config = ns.GameDKP.Config()
    local wanted = {}
    for _, key in ipairs(OptKeys(plan)) do wanted[key] = true end
    local items = {}
    local anyOwn = false
    for _, group in ipairs(GROUPS) do
      if wanted[group.keys[1]] then
        items[#items + 1] = { text = L.ROS_STEP_OPTS:format(L[group.title]), isTitle = true }
        items[#items + 1] = { text = Gray(L.ROS_OPTS_HINT), disabled = true }
        for _, key in ipairs(group.keys) do
          local own = plan.opts and plan.opts[key]
          if own ~= nil then anyOwn = true end
          local value = own ~= nil and own or config[key]
          local function Set(by)
            view:Change(function(w)
              w.opts = w.opts or {}
              w.opts[key] = Step(key, value, by)
            end)
          end
          local shown = own ~= nil and ("|cffffd100" .. OptValue(key, value) .. "|r")
            or Gray(OptValue(key, value) .. "  · " .. L.ROS_OPTS_GUILD)
          items[#items + 1] = { text = "   " .. L[OPT_SHORT[key]] .. ":  " .. shown,
            onClick = function()
              Set(1)
              W.OpenMenu(view.OptsButton, OptItems(), 280, OptItems)
            end,
            onRightClick = function() Set(-1) end }
        end
      end
    end
    -- the loot council: its roster too (submenu: pick one or make one from the line-up)
    if wanted.lcTime and ns.GameLW and ns.GameLC.Available() then
      local r = ns.GameLW.RosterOfPlan(plan.id)
      items[#items + 1] = { text = "   " .. L.LW_PLAN_ROSTER .. ":  " .. (r and ("|cffffd100" .. r.n .. "|r") or Gray(L.LW_PLAN_ROSTER_NONE)),
        submenu = view.RosterItems(false) }
    end
    if anyOwn then
      items[#items + 1] = { text = " ", disabled = true }
      items[#items + 1] = { text = L.ROS_OPTS_RESET, onClick = function() view:Change(function(w) w.opts = nil end) end }
    end
    return items
  end
  view.OptsButton = W.Button(row2, L.ROS_OPTS, function(self) W.OpenMenu(self, OptItems(), 280, OptItems) end,
    130, { small = true })
  view.OptsButton:SetPoint("LEFT", view.LootButton, "RIGHT", 10, 0)
  function view.OpenOpts()
    if view.OptsButton:IsShown() then W.OpenMenu(view.OptsButton, OptItems(), 280, OptItems) end
  end
  W.Tooltip(view.OptsButton, L.ROS_OPTS, L.ROS_OPTS_TIP)
  view.OptsText = W.Text(row2, "GameFontDisableSmall")
  view.OptsText:SetPoint("LEFT", view.OptsButton, "RIGHT", 10, 0)
  view.OptsText:SetPoint("RIGHT", -2, 0)
  view.OptsText:SetJustifyH("LEFT")
  view.OptsText:SetWordWrap(false)
  -- the loot council's roster right beside the loot settings (only for a raid with the loot council)
  view.LootRoster:SetParent(row2)
  view.LootRosterLabel:SetParent(row2)
  view.PoolLabel = poolLabel
  -- in a line: the settings that count for the raid (its own white, the guild's grey)
  function view.OptsSummary(plan)
    local config = ns.GameDKP.Config()
    local parts = {}
    for _, key in ipairs(OptKeys(plan)) do
      local own = plan.opts and plan.opts[key]
      local value = own ~= nil and own or config[key]
      local text = key == "srMax" and L.ROS_SUM_SR:format(value) or key == "hrMax" and L.ROS_SUM_HR:format(value)
        or key == "srQuality" and L.ROS_SUM_FROM:format(QualityName(value)) or OptValue(key, value)
      parts[#parts + 1] = own ~= nil and ("|cffffffff" .. text .. "|r") or text
    end
    return table.concat(parts, "  ·  ")
  end
  view.Csv = W.Button(row1, L.EXPORT_BUTTON, function()
    local plan = view.id and RP.Get(view.id)
    if not plan then return end
    -- the export of a raid group (UI/Export.lua): the planned players with role and their DKP in the pool
    local pool = RP.PoolOf(plan)
    local members = {}
    for _, e in ipairs(plan.s) do members[#members + 1] = { n = e[2], r = RoleOf(e[2], e[3]) } end
    UI.Export.Group({ id = pool ~= "" and pool or nil, name = plan.name, when = plan.when, members = members })
  end, 50, { small = true })
  view.Csv:SetPoint("RIGHT", 0, 0)
  W.Tooltip(view.Csv, L.EXPORT_BUTTON, L.EXPORT_BUTTON_TIP)
  view.Publish = W.Button(row1, L.ROS_PUBLISH, function()
    local plan = view.id and RP.Get(view.id)
    if not plan or plan.published then return end
    UI.Confirm(L.ROS_PUBLISH_CONFIRM:format(plan.name), { run = function()
      local group, why = RP.Publish(plan.id)
      Say(group ~= nil, why)
      if group then
        view.id = group.id
        ns.Print(L.ROS_PUBLISHED_DONE:format(group.name))
        -- in guild chat (inside the click, where Forever lets an addon write there): name, raid, date, places
        local title = group.name
        local raidName = ns.GameRaidGroups.RaidName(group)
        if raidName and raidName ~= group.name then title = title .. " (" .. raidName .. ")" end
        if group.when then title = title .. ", " .. group.when end
        ns.Chat.Send("guild", L.ROS_PUBLISHED_CHAT:format(title, #(group.s or {}), group.size or RP.SLOTS))
      end
      view:Refresh()
    end }, L.ROS_PUBLISH)
  end, 100, { small = true })
  view.Publish:SetPoint("RIGHT", view.Csv, "LEFT", -6, 0)
  W.Tooltip(view.Publish, L.ROS_PUBLISH, L.ROS_PUBLISH_TIP)
  view.PoolText = PoolText

  view.Groups = {}
  view.Slots = {}
  local function SlotClick(slot, button)
    if not view.can then return end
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
      items[#items + 1] = ClassItem(slot, name)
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
  -- the raid buffs the planned classes bring (Core/RaidGroups.lua RG.BUFFS): green with how many, red missing
  local BUFF_COLS, BUFF_ROW = 5, 20
  local buffRows = math.ceil(#RG.BUFFS / BUFF_COLS)
  local BUFF_H = 30 + buffRows * BUFF_ROW
  local buffBox = W.Box(mid)
  buffBox:SetPoint("BOTTOMLEFT", 0, 0)
  buffBox:SetPoint("BOTTOMRIGHT", 0, 0)
  buffBox:SetHeight(BUFF_H)
  view.BuffBox = buffBox
  local buffTitle = W.Text(buffBox, "GameFontNormalSmall", L.RG_BUFFS)
  buffTitle:SetPoint("TOPLEFT", 8, -7)
  view.BuffHint = W.Text(buffBox, "GameFontDisableSmall")
  view.BuffHint:SetPoint("LEFT", buffTitle, "RIGHT", 8, 0)
  view.Buffs = {}
  for i, buff in ipairs(RG.BUFFS) do
    local cell = ns.CreateFrame("Frame", nil, buffBox)
    cell:SetHeight(18)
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
    view.Buffs[i] = cell
  end

  -- above the buffs: the officers' note of the line-up (Game/RosterPlan.lua RP.SetNote; officers only,
  -- never in the published raid group). Saved when the box loses the focus; Escape puts the old text back.
  local NOTE_H = 78
  local noteBox = W.Box(mid)
  noteBox:SetPoint("BOTTOMLEFT", buffBox, "TOPLEFT", 0, GAP)
  noteBox:SetPoint("BOTTOMRIGHT", buffBox, "TOPRIGHT", 0, GAP)
  noteBox:SetHeight(NOTE_H)
  view.NoteBox = noteBox
  local noteTitle = W.Text(noteBox, "GameFontNormalSmall", L.ROS_NOTE)
  noteTitle:SetPoint("TOPLEFT", 8, -7)
  view.NoteInfo = W.Text(noteBox, "GameFontDisableSmall")
  view.NoteInfo:SetPoint("LEFT", noteTitle, "RIGHT", 8, 0)
  view.NoteInfo:SetPoint("RIGHT", noteBox, "RIGHT", -8, 0)
  view.NoteInfo:SetJustifyH("LEFT")
  view.NoteInfo:SetWordWrap(false)
  view.Note = W.InputArea(noteBox)
  view.Note:SetPoint("TOPLEFT", 8, -22)
  view.Note:SetPoint("BOTTOMRIGHT", -28, 6)
  local noteEdit = view.Note.EditBox
  noteEdit:SetFontObject("GameFontHighlightSmall")
  noteEdit:SetMaxLetters(RP.NOTE)
  view.Note:SetScript("OnSizeChanged", function(self, width) noteEdit:SetWidth(math.max(50, width or 300)) end)
  noteEdit:SetScript("OnEscapePressed", function(self)
    self.cancel = true
    self:ClearFocus()
  end)
  noteEdit:SetScript("OnEditFocusLost", function(self)
    local id = view.noteId
    if self.cancel then
      self.cancel = nil
      self:SetText(id and RP.Note(id) or "")
      return
    end
    if id then RP.SetNote(id, self:GetText()) end
  end)
  -- also saved two seconds after the last key (a click elsewhere does not always take the focus away)
  local typed = 0
  noteEdit:SetScript("OnTextChanged", function(self, user)
    if not user then return end
    typed = typed + 1
    local mine, id = typed, view.noteId
    C_Timer.After(2, function()
      if mine == typed and id and id == view.noteId and self:HasFocus() then RP.SetNote(id, self:GetText()) end
    end)
  end)
  W.Tooltip(view.Note, L.ROS_NOTE, L.ROS_NOTE_TIP)

  -- the groups (as many as the size has) in two rows of up to four, filled top to bottom, then left to
  -- right (1 3 5 7 / 2 4 6 8), each a quarter of the width; the bench right of the last column
  local function Layout()
    local width, height = mid:GetWidth(), mid:GetHeight()
    if not width or width < 50 or not height or height < 50 then return end
    local cellW = (width - 16) / BUFF_COLS
    for i, cell in ipairs(view.Buffs) do
      local col, line = (i - 1) % BUFF_COLS, math.floor((i - 1) / BUFF_COLS)
      cell:ClearAllPoints()
      cell:SetPoint("TOPLEFT", buffBox, "TOPLEFT", 8 + col * cellW, -26 - line * BUFF_ROW)
      cell:SetWidth(cellW - 6)
    end
    local groups = math.floor((view.size or RP.SLOTS) / 5)
    local rows = math.min(2, groups)
    local cols = math.ceil(groups / 2)
    local room = height - BUFF_H - GAP - STRIP_H - (view.can and (NOTE_H + GAP) or 0)
    -- the bench to the right of the groups, as high as they are
    local BENCH_W = math.max(150, math.min(200, width * 0.18))
    local boxW = (width - BENCH_W - 4 * GAP) / 4
    local boxH = math.min(30 + 5 * 25, (room - (rows - 1) * GAP) / rows)
    local slotH = math.max(14, math.min(24, (boxH - 30) / 5))
    for g, box in ipairs(view.Groups) do
      local col, row = math.floor((g - 1) / 2), (g - 1) % 2
      box:ClearAllPoints()
      box:SetPoint("TOPLEFT", col * (boxW + GAP), -STRIP_H - row * (boxH + GAP))
      box:SetSize(boxW, boxH)
      for i = 1, 5 do
        box[i]:ClearAllPoints()
        box[i]:SetPoint("TOPLEFT", 6, -24 - (i - 1) * (slotH + 1))
        box[i]:SetPoint("RIGHT", -6, 0)
        box[i]:SetHeight(slotH)
      end
    end
    -- at least as high as the groups, and room for the whole bench (15) where there is space for it
    local bench = view.BenchBox
    bench:ClearAllPoints()
    bench:SetPoint("TOPLEFT", cols * (boxW + GAP), -STRIP_H)
    bench:SetSize(BENCH_W, math.max(60, math.min(room, math.max(rows * boxH + (rows - 1) * GAP, 30 + RP.BENCH * 18))))
  end
  mid:SetScript("OnSizeChanged", Layout)
  view.NoPlan = W.Text(mid, "GameFontDisable", L.ROS_NO_PLAN)
  view.NoPlan:SetPoint("CENTER")

  function view:Refresh()
    if not panel:IsVisible() then return end
    local can = ns.GameDKP.CanEdit()
    self.can = can
    RP.SeedExternals() -- (once: the externals already in line-ups into the list)
    local plans = RP.List()
    if RP.pick then
      -- asked for from elsewhere (UI.RaidGroups.Show(id))
      if RP.Get(RP.pick) then self.id, self.sel = RP.pick, nil end
      RP.pick = nil
    end
    if self.id and not RP.Get(self.id) then self.id, self.sel = nil, nil end
    local shown = UI.RaidArchive.Visible(plans)
    if not self.id and shown[1] then self.id = shown[1].id end
    local plan = self.id and RP.Get(self.id)
    self.size = plan and plan.size or RP.SLOTS
    if self.sel and self.sel > self.size then self.sel = nil end
    -- the members to put in only for the officers; everyone else reads the published raids
    self.Right:SetShown(can)
    self.Mid:SetPoint("BOTTOMRIGHT", can and self.Right or self.Body, can and "BOTTOMLEFT" or "BOTTOMRIGHT", can and -GAP or 0, 0)
    Layout()
    -- the list: the drafts, then the published raids, each under a heading
    local items, lastKind = {}, nil
    for _, p in ipairs(shown) do
      local kind = p.published and "pub" or "draft"
      if kind ~= lastKind then
        items[#items + 1] = { head = p.published and L.ROS_HEAD_PUBLISHED or L.ROS_HEAD_DRAFTS, s = {}, b = {} }
        lastKind = kind
      end
      items[#items + 1] = p
    end
    -- (no line-up: room for the hint above the archive)
    if #shown == 0 then for _ = 1, 3 do items[#items + 1] = { head = "", s = {}, b = {} } end end
    UI.RaidArchive.ListItems(items, plans)
    for i, p in ipairs(items) do p.index = i end
    self.Plans:SetItems(items)
    self.PlansEmpty:SetText(can and L.ROS_NO_PLANS or L.ROS_NO_PUBLISHED)
    self.PlansEmpty:SetShown(#shown == 0)
    if not self.Name:HasFocus() then self.Name:SetText(plan and plan.name or "") end
    for _, control in ipairs({ self.Name, self.Size, self.Target, self.Copy, self.Delete, self.Invite, self.Arrange,
      self.When, self.PoolButton }) do
      control:SetEnabled(can and plan ~= nil)
    end
    self.New:SetEnabled(can)
    self.Archive:SetShown(can)
    self.Archive:SetEnabled(can and plan ~= nil)
    self.Archive:SetText(plan and ns.GameRaidLog.Archived(plan.id) and L.RA_UNARCHIVE_BTN or L.RA_ARCHIVE_BTN)
    self.External:SetEnabled(can and plan ~= nil)
    for _, control in ipairs({ self.New, self.Copy, self.Delete, self.Invite, self.Arrange, self.StartRaid }) do
      control:SetShown(can)
    end
    self.StartRaid:SetEnabled(can and plan ~= nil and not ns.GameDKP.Raid())
    self.Strip:SetShown(plan ~= nil)
    if plan then
      self.State:SetText(plan.published and ("|cff40e040" .. L.ROS_STATE_PUBLISHED .. "|r")
        or ("|cffffd100" .. L.ROS_STATE_DRAFT .. "|r"))
      if not self.When:HasFocus() then self.When:SetText(plan.when or "") end
      self.PoolButton:SetText(self.PoolText(plan))
      self.LootButton:SetText(self.LootText(plan))
      self.LootButton:SetEnabled(can and ns.GameDKP.Config().system == "both")
      -- the raid's own loot settings only with "per raid" (else the Management tab has them) and not for DKP
      local perRaid = ns.GameDKP.Config().system == "both" and (plan.loot == "sr" or plan.loot == "lc")
      self.OptsButton:SetShown(perRaid)
      self.OptsButton:SetEnabled(can)
      self.OptsText:SetShown(perRaid)
      if perRaid then self.OptsText:SetText(self.OptsSummary(plan)) end
      self.Publish:SetShown(can and not plan.published)
      -- the roster only where the loot council gives the loot; the DKP pool only where DKP count
      local system = ns.GameDKP.Config().system
      local loot = system == "both" and plan.loot or system
      local lw = ns.GameLW and ns.GameLC.Available() and loot == "lc"
      self.LootRoster:SetShown(lw)
      self.LootRosterLabel:SetShown(lw)
      self.LootRosterLabel:ClearAllPoints()
      self.LootRosterLabel:SetPoint("LEFT", perRaid and self.OptsButton or self.LootButton, "RIGHT", 12, 0)
      self.LootRoster:ClearAllPoints()
      self.LootRoster:SetPoint("LEFT", self.LootRosterLabel, "RIGHT", 6, 0)
      self.OptsText:ClearAllPoints()
      self.OptsText:SetPoint("LEFT", lw and self.LootRoster or self.OptsButton, "RIGHT", 10, 0)
      self.OptsText:SetPoint("RIGHT", -2, 0)
      local dkp = loot == nil or loot == "dkp" or (loot == "lc" and system == "lc" and ns.GameDKP.Points())
      self.PoolButton:SetShown(dkp)
      self.PoolLabel:SetShown(dkp)
      if lw then
        local r = ns.GameLW.RosterOfPlan(plan.id)
        self.LootRoster:SetText(r and r.n or Gray(L.LW_PLAN_ROSTER_NONE))
        self.LootRoster:SetEnabled(can)
      end
    end
    local raid = plan and self.RaidOf(plan.raid)
    self.Size:SetText(L.ROS_SIZE_N:format(self.size))
    self.Target:SetText(raid and (ns.LootTables.IconText(raid.id) .. raid.name) or L.ROS_TARGET_NONE)
    self.BuffBox:SetShown(plan ~= nil)
    self.BenchBox:SetShown(plan ~= nil)
    -- the officers' note: another line-up picked while typing keeps the text for the one it was typed for
    local noteEdit = self.Note.EditBox
    local noteId = plan and can and plan.id or nil
    if self.noteId ~= noteId and noteEdit:HasFocus() then
      local old, text = self.noteId, noteEdit:GetText()
      self.noteId = noteId
      noteEdit.cancel = true -- (losing the focus then shows the new line-up's note, saves nothing)
      noteEdit:ClearFocus()
      if old then RP.SetNote(old, text) end
    end
    self.noteId = noteId
    self.NoteBox:SetShown(noteId ~= nil)
    if noteId then
      local text, by, ts = RP.Note(noteId)
      if not noteEdit:HasFocus() then noteEdit:SetText(text or "") end
      self.NoteInfo:SetText(text and by and ts and L.ROS_NOTE_BY:format(NameText(by), date("%d.%m. %H:%M", ts))
        or L.ROS_NOTE_EMPTY)
    end
    self.NoPlan:SetText(can and L.ROS_NO_PLAN or L.ROS_NO_PUBLISHED)
    self.NoPlan:SetShown(plan == nil)

    -- the slots, the counts
    local w = plan and RP.Open(plan) or { slots = {}, bench = {} }
    self.x = w.x -- the classes of players from outside the guild, for the bench rows
    local roles, classes, classOrder = { tank = 0, heal = 0, dps = 0 }, {}, {}
    local planned = 0
    for g, box in ipairs(self.Groups) do
      box:SetShown(plan ~= nil and g * 5 <= self.size)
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
          local extClass = not m and RG.ExternalClass(w.x, e.n) or nil
          local classFile = m and m.classFile or extClass
          if classFile then
            if not classes[classFile] then classOrder[#classOrder + 1] = classFile end
            classes[classFile] = (classes[classFile] or 0) + 1
          end
          slot.Name:SetText(RG.RoleIcon(role) .. " " .. NameText(e.n, extClass))
        else
          slot.Name:SetText(Gray(self.sel == slot.slot and L.ROS_MARKED or "–"))
        end
      end
      planned = planned + n
      box.Count:SetText(Gray(n .. "/5"))
      box.Title:SetText(L.ROS_GROUP:format(g))
    end
    table.sort(classOrder)
    local parts = { (planned .. "/" .. self.size),
      RG.RoleIcon("tank") .. roles.tank .. "  " .. RG.RoleIcon("heal") .. roles.heal .. "  " .. RG.RoleIcon("dps") .. roles.dps }
    local cls = {}
    for _, classFile in ipairs(classOrder) do cls[#cls + 1] = ClassIcon(classFile, 14) .. classes[classFile] end
    if #cls > 0 then parts[#parts + 1] = table.concat(cls, " ") end
    self.Counts:SetText(plan and table.concat(parts, "   ·   ") or "")

    -- the buffs of the planned classes
    local missing = 0
    for i, item in ipairs(RG.Buffs(classes)) do
      local cell = self.Buffs[i]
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
    self.BuffHint:SetText(missing > 0 and ("|cffff5a4a" .. L.RG_BUFFS_MISSING:format(missing) .. "|r")
      or ("|cff40e040" .. L.RG_BUFFS_ALL .. "|r"))

    -- the bench
    self.BenchTitle:SetText(L.ROS_BENCH .. Gray(" (" .. #w.bench .. ")"))
    self.Bench:SetItems(plan and w.bench or {})
    self.BenchHint:SetShown(can and plan ~= nil and #w.bench == 0)

    -- the members: where each is in the plan
    local query = ns.Names.Lower(self.Search:GetText() or "")
    local items = {}
    for _, m in ipairs(ns.Roster.Members()) do
      local fits = (self.show == "all") or (self.show == "60" and (m.level or 0) >= 60) or (self.show == "online" and m.online)
      if fits and ns.Settings().rosReady and not (ns.GameProfile and ns.GameProfile.Ready(m.name) == "y") then fits = false end
      if fits and (query == "" or ns.Names.Lower(m.name):find(query, 1, true)) then
        local where, at = RP.Locate(w, m.name)
        items[#items + 1] = { m = m, role = RoleOf(m.name), placed = where ~= nil,
          where = where == "slot" and ("|cff40e040" .. L.ROS_IN_GROUP:format(math.floor((at - 1) / 5) + 1) .. "|r")
            or where == "bench" and ("|cffffd100" .. L.ROS_ON_BENCH .. "|r") or nil }
      end
    end
    -- the list of players from outside the guild (officers), whatever the filters above, by the search
    for _, e in ipairs(RP.ExternalList()) do
      if not ns.Roster.Find(e.n) and (query == "" or ns.Names.Lower(e.n):find(query, 1, true)) then
        local where, at = RP.Locate(w, e.n)
        items[#items + 1] = { m = { name = e.n, classFile = e.c }, ext = e, role = e.r or "dps", placed = where ~= nil,
          where = where == "slot" and ("|cff40e040" .. L.ROS_IN_GROUP:format(math.floor((at - 1) / 5) + 1) .. "|r")
            or where == "bench" and ("|cffffd100" .. L.ROS_ON_BENCH .. "|r") or nil }
      end
    end
    table.sort(items, function(a, b)
      if a.placed ~= b.placed then return not a.placed end
      if (a.ext and true or false) ~= (b.ext and true or false) then return not a.ext end
      if a.role ~= b.role then return (ROLE_ORDER[a.role] or 9) < (ROLE_ORDER[b.role] or 9) end
      if (a.m.classFile or "") ~= (b.m.classFile or "") then return (a.m.classFile or "") < (b.m.classFile or "") end
      return a.m.name < b.m.name
    end)
    for i, item in ipairs(items) do item.index = i end
    self.Pool:SetItems(items)
    UI.RaidArchive.Refresh()
  end

  function view:OnShow() self:Refresh() end
  ns.On("ROSTERPLAN", function() view:Refresh() end)
  ns.On("ROSTER", function() view:Refresh() end)
  ns.On("DKP_RAID", function() view:Refresh() end) -- (Refresh does nothing while the tab is hidden)
  ns.On("DKP", function() view:Refresh() end) -- (the published raids: raid groups)
  ns.On("RAIDLOG", function() view:Refresh() end) -- (the archive in the list)
  ns.On("LC", function() view:Refresh() end) -- (the loot council's rosters, Game/LootWish.lua)
  return view
end

UI.RegisterTab("roster", 10.82, "TAB_ROSTER", Build, nil, function()
  return ns.GameDKP.CanEdit() or #ns.GameRaidGroups.Groups() > 0
end)
