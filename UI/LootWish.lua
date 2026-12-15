-- The loot lists of the Lootcouncil tab (Game/LootWish.lua, Core/LootTables.lua), three views the tab
-- (UI/LootCouncil.lua) shows in its bar:
--   wishes: the player's own wish list per roster and raid: the raid's loot by boss on the right, a click (or
--     dragging it over) puts an item on the list; on the list dragged into order, or with the arrows.
--   lists:  the raid's loot with the council's class priority per item and who wishes for it; the council
--     sets the priority (classes and talent trees in their order, dragged or with the arrows).
--   rosters: the officers' rosters (Roster A, B ...): their members, wishes per raid, the line-ups of the raid
--     planner that use them, and who sees what.
-- UI.LootWish.Tag(link, inGroup): the line the loot master's window shows for an item.
local _, ns = ...

local UI = ns.UI
local W = ns.Widgets

local LWU = {}
UI.LootWish = LWU

-- the game's own button art (each with -Up, -Down, -Disabled / -Highlight): big, clear and known from the chat
-- frame and the loot roll
local ARROW_UP = "Interface\\ChatFrame\\UI-ChatIcon-ScrollUp"
local ARROW_DOWN = "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown"
local REMOVE = "Interface\\Buttons\\UI-GroupLoot-Pass"

-- A button drawn wholly by the game's art (base .. "-Up" etc.), size x size; dims itself while disabled
local function ArtButton(parent, base, size, onClick, title)
  local b = ns.CreateFrame("Button", nil, parent)
  b:SetSize(size, size)
  b:SetNormalTexture(base .. "-Up")
  b:SetPushedTexture(base .. "-Down")
  if base == REMOVE then
    b:SetHighlightTexture(base .. "-Highlight", "ADD")
  else
    b:SetDisabledTexture(base .. "-Disabled")
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
  end
  b:SetScript("OnClick", onClick)
  hooksecurefunc(b, "SetEnabled", function(self, on) self:SetAlpha(on and 1 or 0.35) end)
  if title then W.Tooltip(b, title) end
  return b
end

local function Gray(text) return "|cff9a917f" .. text .. "|r" end
local function Gold(text) return "|cffffd100" .. text .. "|r" end
local function Colored(name)
  local m = ns.GameDKP.Member(name) or ns.Roster.Find(name)
  return m and W.ClassName(m.name, m.classFile) or (tostring(name):match("^[^-]+"))
end
local function Say(ok, why)
  if ok or not why then return end
  local text = ns.L["LW_ERR_" .. tostring(why):upper()] or ns.L["LC_ERR_" .. tostring(why):upper()]
  ns.Print(text or tostring(why))
end
local function Icon(id)
  local info = (C_Item and rawget(C_Item, "GetItemInfoInstant")) or rawget(_G, "GetItemInfoInstant")
  local icon = id and info and select(5, ns.Try(info, id))
  return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end
local function Name(id)
  local info = (C_Item and rawget(C_Item, "GetItemInfo")) or rawget(_G, "GetItemInfo")
  local ok, name = pcall(info, id)
  return ok and name or ""
end
local function ItemTip(owner, id, extra)
  if not id then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetHyperlink("item:" .. id)
  for _, line in ipairs(extra or {}) do GameTooltip:AddLine(line, 1, 1, 1, true) end
  local gw = ns.GameWishList and ns.GameWishList.Has(ns.PlayerName(), id)
  if gw then GameTooltip:AddLine(ns.L.WL_YOU_ON_LIST:format(gw.rank), 0.5, 0.75, 1) end
  GameTooltip:AddLine(ns.L.LW_CLICK_TIP, 0.6, 0.6, 0.6, true)
  GameTooltip:Show()
end

-- The dressing room docks at the window the click came from: on its left, or on its right when there is no
-- room (again a moment later: the game places its panels when they show)
local dockTo, dockHooked
local function PlaceDressUp()
  local top = dockTo
  if not (top and DressUpFrame and DressUpFrame:IsShown() and top:IsShown()) then return end
  -- above the window (ours sit higher than the game's panels)
  local strata = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
  if (strata[top:GetFrameStrata()] or 0) >= (strata[DressUpFrame:GetFrameStrata()] or 0) then
    DressUpFrame:SetFrameStrata(top:GetFrameStrata())
  end
  DressUpFrame:SetFrameLevel(top:GetFrameLevel() + 20)
  DressUpFrame:Raise()
  local width = DressUpFrame:GetWidth() * DressUpFrame:GetEffectiveScale() / top:GetEffectiveScale()
  DressUpFrame:ClearAllPoints()
  if (top:GetLeft() or 0) >= width + 4 then
    DressUpFrame:SetPoint("TOPRIGHT", top, "TOPLEFT", -2, 0)
  else
    DressUpFrame:SetPoint("TOPLEFT", top, "TOPRIGHT", 2, 0)
  end
end
local function DockDressUp()
  if not DressUpFrame then return end
  local focus = GetMouseFocus and GetMouseFocus() or (GetMouseFoci and GetMouseFoci()[1])
  local top = focus
  while top and top.GetParent and top:GetParent() and top:GetParent() ~= UIParent do top = top:GetParent() end
  if not top or top == UIParent or top == DressUpFrame then return end
  dockTo = top
  if not dockHooked then
    dockHooked = DressUpFrame:GetFrameStrata()
    -- the game places its panels again when one opens or closes: keep it docked
    if UpdateUIPanelPositions then hooksecurefunc("UpdateUIPanelPositions", PlaceDressUp) end
    DressUpFrame:HookScript("OnShow", function() C_Timer.After(0, PlaceDressUp) end)
    DressUpFrame:HookScript("OnHide", function()
      dockTo = nil
      DressUpFrame:SetFrameStrata(dockHooked)
    end)
  end
  PlaceDressUp()
  C_Timer.After(0, PlaceDressUp)
end

-- An item clicked with a modifier, as everywhere in the game: shift links it in the chat (opening the chat
-- box when none is open), ctrl shows it in the dressing room. true when the click was used. (item: an ID or link)
function LWU.ItemClick(item)
  local id = ns.GameSR.ItemID(item)
  if not id or not IsModifiedClick then return false end
  local link = type(item) == "string" and item:find("|H", 1, true) and item or ns.GameSR.Link(id)
  if IsModifiedClick("CHATLINK") then
    if not link:find("|H", 1, true) then return true end -- (not loaded yet: a moment later)
    if not (ChatEdit_InsertLink and ChatEdit_InsertLink(link)) and ChatFrame_OpenChat then ChatFrame_OpenChat(link) end
    return true
  end
  if IsModifiedClick("DRESSUP") then
    if DressUpItemLink then
      DressUpItemLink(link:find("|H", 1, true) and link or ("item:" .. id))
      DockDressUp()
    end
    return true
  end
  return false
end
local ItemClick = LWU.ItemClick

-- right-click on an item of the loot lists: on or off the general wish list (Game/WishList.lua)
local function GeneralMenu(owner, id)
  local GWL = ns.GameWishList
  if not GWL or not id then return end
  local have = GWL.Has(ns.PlayerName(), id)
  W.OpenMenu(owner, {
    { text = ns.GameSR.Link(id), isTitle = true },
    { text = have and ns.L.WL_MENU_REMOVE or ns.L.WL_MENU_ADD, onClick = function()
      local ok, why
      if have then ok, why = GWL.Remove(id) else ok, why = GWL.Add(id) end
      if not ok and why then ns.Print(ns.L["WL_ERR_" .. tostring(why):upper()] or tostring(why)) end
    end },
  }, 220)
end
local function Move(list, from, to)
  if not list[from] or from == to then return end
  local v = table.remove(list, from)
  table.insert(list, math.max(1, math.min(#list + 1, to)), v)
end

-- the drag in progress: { kind = "row" | "item", list = the ScrollList, from = index, id = itemID }
local drag

-- The row of list under the mouse (its index), nil when none
local function RowUnderMouse(list)
  for _, row in pairs(list and list.rows or {}) do
    if row:IsShown() and row.index and row:IsMouseOver() then return row.index end
  end
  return nil
end

-- A row that is dragged to sort its list (onMove(from, to)) and shows where a dragged one would land
local function Sortable(list, row, onMove, allowed)
  row:RegisterForDrag("LeftButton")
  row.Mark = row:CreateTexture(nil, "OVERLAY")
  row.Mark:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.9)
  row.Mark:SetPoint("TOPLEFT", 0, 1)
  row.Mark:SetPoint("TOPRIGHT", 0, 1)
  row.Mark:SetHeight(2)
  row.Mark:Hide()
  row:SetScript("OnDragStart", function(self)
    if not self.index or (allowed and not allowed()) then return end
    drag = { kind = "row", list = list(), from = self.index }
    self:SetAlpha(0.45)
  end)
  row:SetScript("OnDragStop", function(self)
    self:SetAlpha(1)
    local d = drag
    drag = nil
    for _, r in pairs(list().rows) do if r.Mark then r.Mark:Hide() end end
    if not d or d.kind ~= "row" then return end
    local to = RowUnderMouse(d.list)
    if to and to ~= d.from then onMove(d.from, to) end
  end)
  row:HookScript("OnEnter", function(self) if drag and drag.list == list() then self.Mark:Show() end end)
  row:HookScript("OnLeave", function(self) self.Mark:Hide() end)
end

-- small arrow buttons and the remove button of a row
local function RowButtons(row, onUp, onDown, onRemove)
  local L = ns.L
  row.Remove = ArtButton(row, REMOVE, 24, function(self) onRemove(self:GetParent()) end, L.LW_REMOVE)
  row.Remove:SetPoint("RIGHT", -2, 0)
  row.Down = ArtButton(row, ARROW_DOWN, 24, function(self) onDown(self:GetParent()) end, L.LW_DOWN)
  row.Down:SetPoint("RIGHT", row.Remove, "LEFT", 0, 0)
  row.Up = ArtButton(row, ARROW_UP, 24, function(self) onUp(self:GetParent()) end, L.LW_UP)
  row.Up:SetPoint("RIGHT", row.Down, "LEFT", 0, 0)
end
local function ShowButtons(row, shown, first, last)
  row.Up:SetShown(shown)
  row.Down:SetShown(shown)
  row.Remove:SetShown(shown)
  row.Up:SetEnabled(not first)
  row.Down:SetEnabled(not last)
end

-- A pane: half of a view (side "left" or "right"; split: the left part's share of the width)
local function Pane(parent, side, split, top)
  local pane = ns.CreateFrame("Frame", nil, parent)
  pane:SetPoint("TOP", 0, top or -32)
  pane:SetPoint("BOTTOM", 0, 0)
  local function Layout()
    local w = parent:GetWidth() or 800
    local x = math.floor(w * split)
    pane:ClearAllPoints()
    if side == "left" then
      pane:SetPoint("TOPLEFT", 0, top or -32)
      pane:SetPoint("BOTTOMRIGHT", parent, "BOTTOMLEFT", x - 6, 0)
    else
      pane:SetPoint("TOPLEFT", x + 6, top or -32)
      pane:SetPoint("BOTTOMRIGHT", 0, 0)
    end
  end
  parent:HookScript("OnSizeChanged", Layout)
  Layout()
  local back = pane:CreateTexture(nil, "BACKGROUND")
  back:SetAllPoints()
  back:SetColorTexture(1, 1, 1, 0.025)
  return pane
end

-- selection ---------------------------------------------------------------------------------------------

local sel = { raid = "bd" }

local function Saved()
  local s = ns.Settings()
  if type(s.lootWish) ~= "table" then s.lootWish = {} end
  return s.lootWish
end

-- the roster picked: for the wishes one of the player's, else any; nil when there is none
local function PickedRoster(mine)
  local LW = ns.GameLW
  local list = mine and LW.RostersOf(ns.PlayerName()) or LW.Rosters()
  sel.roster = sel.roster or Saved().roster
  for _, r in ipairs(list) do if r.k == sel.roster then return r end end
  return list[1]
end

local function PickedRaid()
  sel.raid = ns.LootTables.Raid(sel.raid) and sel.raid or Saved().raid or "bd"
  return ns.LootTables.Raid(sel.raid) or ns.LootTables.RAIDS[1]
end

-- item types: the filter of the loot lists ------------------------------------------------------------------
-- An item's type as the game knows it (GetItemInfoInstant): its slot (the equip slots in groups), and for
-- weapons and armor their kind (subclass). Names are the game's own, in the client's language.
local SLOTS = { "INVTYPE_HEAD", "INVTYPE_NECK", "INVTYPE_SHOULDER", "INVTYPE_CLOAK", "INVTYPE_CHEST", "INVTYPE_WRIST",
  "INVTYPE_HAND", "INVTYPE_WAIST", "INVTYPE_LEGS", "INVTYPE_FEET", "INVTYPE_FINGER", "INVTYPE_TRINKET", "INVTYPE_WEAPON",
  "INVTYPE_2HWEAPON", "INVTYPE_SHIELD", "INVTYPE_HOLDABLE", "INVTYPE_RANGED", "INVTYPE_RELIC" }
local SLOT_GROUP = { INVTYPE_ROBE = "INVTYPE_CHEST", INVTYPE_WEAPONMAINHAND = "INVTYPE_WEAPON",
  INVTYPE_WEAPONOFFHAND = "INVTYPE_WEAPON", INVTYPE_RANGEDRIGHT = "INVTYPE_RANGED", INVTYPE_THROWN = "INVTYPE_RANGED" }
local WEAPON, ARMOR = 2, 4

-- icons for the type menu: the character sheet's empty slots, an item of each weapon and armor type
local PAPERDOLL = "Interface\\PaperDoll\\UI-PaperDoll-Slot-"
local SLOT_ICON = { INVTYPE_HEAD = "Head", INVTYPE_NECK = "Neck", INVTYPE_SHOULDER = "Shoulder", INVTYPE_CLOAK = "Chest",
  INVTYPE_CHEST = "Chest", INVTYPE_WRIST = "Wrists", INVTYPE_HAND = "Hands", INVTYPE_WAIST = "Waist", INVTYPE_LEGS = "Legs",
  INVTYPE_FEET = "Feet", INVTYPE_FINGER = "Finger", INVTYPE_TRINKET = "Trinket", INVTYPE_WEAPON = "MainHand",
  INVTYPE_2HWEAPON = "MainHand", INVTYPE_SHIELD = "SecondaryHand", INVTYPE_HOLDABLE = "SecondaryHand",
  INVTYPE_RANGED = "Ranged", INVTYPE_RELIC = "Relic" }
local ICONS = "Interface\\Icons\\"
local SUB_ICON = {
  [WEAPON] = { [0] = "INV_Axe_01", "INV_Axe_09", "INV_Weapon_Bow_01", "INV_Weapon_Rifle_01", "INV_Mace_01", "INV_Hammer_04",
    "INV_Spear_04", "INV_Sword_04", "INV_Sword_06", nil, "INV_Staff_08", nil, nil, "INV_Gauntlets_04", nil, "INV_Weapon_ShortBlade_01",
    "INV_ThrowingAxe_01", nil, "INV_Weapon_Crossbow_01", "INV_Wand_01", "INV_Fishingpole_02" },
  [ARMOR] = { "INV_Chest_Cloth_21", "INV_Chest_Leather_09", "INV_Chest_Chain_05", "INV_Chest_Plate01", nil, "INV_Shield_04",
    "INV_Misc_Book_11", "INV_Misc_Herb_07", "Spell_Nature_StoneSkinTotem" },
}
local GROUP_ICON = { slot = ICONS .. "INV_Chest_Chain_05", [WEAPON] = ICONS .. "INV_Sword_04", [ARMOR] = ICONS .. "INV_Shield_04" }
local function SubIcon(classID, subID)
  local name = SUB_ICON[classID] and SUB_ICON[classID][subID]
  return name and W.IconText(ICONS .. name) or ""
end

-- slot (a key of SLOTS), class (2 weapon, 4 armor, else nil) and subclass of an item; nil when the game does not
-- know it (yet)
local function TypeOf(id)
  local info = (C_Item and rawget(C_Item, "GetItemInfoInstant")) or rawget(_G, "GetItemInfoInstant")
  if not info then return nil end
  local ok, _, _, _, equip, _, classID, subID = pcall(info, id)
  if not ok or not equip or not classID then
    -- (Forever's own items: from the item cache once the game has them)
    local full = (C_Item and rawget(C_Item, "GetItemInfo")) or rawget(_G, "GetItemInfo")
    local got, name, _, _, _, _, _, _, _, loc, _, _, cls, sub = pcall(full, id)
    if not got or not name then return nil end
    equip, classID, subID = loc, cls, sub
  end
  if not equip then return nil end
  local slot = equip ~= "" and (SLOT_GROUP[equip] or equip) or nil
  return slot, classID, subID
end

local function SubName(classID, subID)
  local get = (C_Item and rawget(C_Item, "GetItemSubClassInfo")) or rawget(_G, "GetItemSubClassInfo")
  local ok, name = false, nil
  if get then ok, name = pcall(get, classID, subID) end
  return ok and name or tostring(subID)
end

-- whether an item passes the type filter (nil: everything)
local function TypeMatches(id, filter)
  if not filter then return true end
  local slot, classID, subID = TypeOf(id)
  if filter.kind == "slot" then return slot == filter.v end
  if filter.kind == "other" then return slot == nil end
  return classID == filter.class and subID == filter.v
end

-- The filter's menu: the slots, weapon and armor kinds that drop in the raid
local function TypeMenu(raid, onPick)
  local L = ns.L
  local slots, weapons, armors = {}, {}, {}
  local other = false
  for _, boss in ipairs(raid.bosses) do
    for _, id in ipairs(boss.items) do
      local slot, classID, subID = TypeOf(id)
      if slot then slots[slot] = true else other = true end
      if classID == WEAPON and subID then weapons[subID] = true end
      if classID == ARMOR and subID and subID > 0 then armors[subID] = true end
    end
  end
  local function Item(text, filter)
    local now = sel.type
    local on = (not now and not filter) or (now and filter and now.kind == filter.kind and now.v == filter.v
      and now.class == filter.class)
    return { text = text, checked = on and true or false, onClick = function() onPick(filter) end }
  end
  -- slot, weapon and armor each as a submenu: their row is checked when the type picked lies in it
  local items = { { text = L.LW_TYPE, isTitle = true }, Item(L.LW_TYPE_ALL, nil) }
  local function Group(title, list, on)
    if #list == 0 then return end
    items[#items + 1] = { text = title, submenu = list, checked = on }
  end
  local now = sel.type
  local slotList = {}
  for _, slot in ipairs(SLOTS) do
    if slots[slot] then slotList[#slotList + 1] = Item(W.IconText(PAPERDOLL .. SLOT_ICON[slot]) .. (rawget(_G, slot) or slot), { kind = "slot", v = slot }) end
  end
  Group(W.IconText(GROUP_ICON.slot) .. L.LW_TYPE_SLOT, slotList, now and now.kind == "slot" or false)
  local function Kinds(set, classID, title)
    local list = {}
    for subID in pairs(set) do list[#list + 1] = { id = subID, name = SubName(classID, subID) } end
    if #list == 0 then return end
    -- (armor from light to heavy: cloth, leather, mail, plate, shield; weapons by name)
    table.sort(list, function(a, b)
      if classID == ARMOR then return a.id < b.id end
      return a.name < b.name
    end)
    local out = {}
    for _, e in ipairs(list) do out[#out + 1] = Item(SubIcon(classID, e.id) .. e.name, { kind = "sub", class = classID, v = e.id }) end
    Group(W.IconText(GROUP_ICON[classID]) .. title, out, now and now.kind == "sub" and now.class == classID or false)
  end
  Kinds(weapons, WEAPON, L.LW_TYPE_WEAPON)
  -- the armor types always (cloth, leather, mail, plate), shields when there are some
  for subID = 1, 4 do armors[subID] = true end
  Kinds(armors, ARMOR, L.LW_TYPE_ARMOR)
  if other then items[#items + 1] = Item(Gray(L.LW_TYPE_OTHER), { kind = "other" }) end
  return items
end

-- the filter's text on its button
local function TypeText()
  local f = sel.type
  if not f then return ns.L.LW_TYPE_ALL end
  if f.kind == "slot" then return rawget(_G, f.v) or f.v end
  if f.kind == "other" then return ns.L.LW_TYPE_OTHER end
  return SubName(f.class, f.v)
end

-- The roster's lock as an orange line, nil when it is open
local function LockText(rk)
  local locked, why = ns.GameLW.Locked(rk)
  if not locked then return nil end
  return "|cffff9933" .. (why == "roster" and ns.L.LW_LOCKED_ROSTER or ns.L.LW_LOCKED) .. "|r"
end

-- The bar above the wishes and the lists: the roster and the raid
-- A dropdown of the loot lists' raids with their icons (allRaids: "All raids" first); onPick(key);
-- :SetValue(key) shows the one picked
function LWU.RaidMenu(parent, onPick, allRaids, width)
  local L = ns.L
  local LT = ns.LootTables
  local function Label(key)
    if key == "all" then return LT.IconText("all") .. L.LW_ALL_RAIDS end
    local raid = LT.Raid(key)
    return raid and (LT.IconText(key) .. raid.name) or "?"
  end
  local button
  button = W.MenuButton(parent, "", function()
    local items = { { text = L.LW_RAID, isTitle = true } }
    local keys = {}
    if allRaids then keys[1] = "all" end
    for _, raid in ipairs(LT.RAIDS) do keys[#keys + 1] = raid.key end
    for _, key in ipairs(keys) do
      items[#items + 1] = { text = Label(key), checked = button.value == key, onClick = function() onPick(key) end }
    end
    return items
  end, width or 160, 220)
  function button:SetValue(key)
    self.value = key
    self:SetText(Label(key))
  end
  return button
end

-- every raid of the loot lists at once (the log: "all raids")
local ALL_RAIDS = { key = "all", bosses = {} }
for _, raid in ipairs(ns.LootTables.RAIDS) do
  for _, boss in ipairs(raid.bosses) do ALL_RAIDS.bosses[#ALL_RAIDS.bosses + 1] = boss end
end

-- allRaids: the log's bar, with "All raids" first and a raid of its own (sel.logRaid; head:PickedRaid())
local function Header(frame, mine, onChange, allRaids)
  local L = ns.L
  local LW = ns.GameLW
  local head = {}
  function head.PickedRaid()
    if not allRaids then return PickedRaid() end
    return ns.LootTables.Raid(sel.logRaid) or ALL_RAIDS
  end
  head.Label = W.Text(frame, "GameFontNormalSmall", L.LW_ROSTER)
  head.Label:SetPoint("TOPLEFT", 8, -9)
  head.Roster = W.MenuButton(frame, "", function()
    local items = { { text = L.LW_ROSTER, isTitle = true } }
    local list = mine and LW.RostersOf(ns.PlayerName()) or LW.Rosters()
    local now = PickedRoster(mine)
    for _, r in ipairs(list) do
      items[#items + 1] = { text = r.n .. Gray("  " .. L.LW_MAX_N:format(r.max)), checked = now and now.k == r.k,
        onClick = function()
          sel.roster = r.k
          Saved().roster = r.k
          onChange()
        end }
    end
    if #list == 0 then items[#items + 1] = { text = Gray(L.LW_NO_ROSTER), disabled = true } end
    return items
  end, 120, 200)
  head.Roster:SetPoint("LEFT", head.Label, "RIGHT", 6, 0)
  head.Raid = LWU.RaidMenu(frame, function(value)
    if allRaids then
      sel.logRaid = value
    else
      sel.raid = value
      Saved().raid = value
    end
    sel.item = nil
    sel.type = nil
    onChange()
  end, allRaids)
  head.Raid:SetPoint("LEFT", head.Roster, "RIGHT", 14, 0)
  head.Type = W.MenuButton(frame, "", function()
    return TypeMenu(head.PickedRaid(), function(filter)
      sel.type = filter
      onChange()
    end)
  end, 120, 180)
  head.Type:SetPoint("LEFT", head.Raid, "RIGHT", 14, 0)
  W.Tooltip(head.Type, L.LW_TYPE, L.LW_TYPE_TIP)
  head.State = W.Text(frame, "GameFontDisableSmall")
  head.State:SetPoint("LEFT", head.Type, "RIGHT", 12, 0)
  head.State:SetPoint("RIGHT", -8, 0)
  head.State:SetJustifyH("LEFT")
  head.State:SetWordWrap(false)
  function head:Refresh()
    local r = PickedRoster(mine)
    self.Roster:SetText(r and r.n or Gray(L.LW_NO_ROSTER))
    self.Raid:SetValue(self.PickedRaid().key)
    self.Type:SetText(TypeText())
    return r
  end
  return head
end

-- The raid's loot as rows: { boss = name } and { id, boss }; filter: a word of the item's name (and the type
-- picked, sel.type)
local function LootRows(raid, filter)
  local out = {}
  filter = (filter or ""):lower()
  for _, boss in ipairs(raid.bosses) do
    local items = {}
    for _, id in ipairs(boss.items) do
      if (filter == "" or Name(id):lower():find(filter, 1, true)) and TypeMatches(id, sel.type) then items[#items + 1] = { id = id, boss = boss.name } end
    end
    if #items > 0 then
      out[#out + 1] = { boss = boss.name }
      for _, e in ipairs(items) do out[#out + 1] = e end
    end
  end
  return out
end

-- Forever Leveling BiS (when installed): what an item gains each of the player's spec lines, from its public
-- API (ForeverLevelingBiS_API, version 4 or newer; the author allows calling it). Without it nothing shows.
local SPEC_TREE = {
  WARRIOR = { arms = 1, fury = 2, protection = 3 },
  PALADIN = { holy = 1, protection = 2, retribution = 3, shockadin = 3 },
  HUNTER = { beastmastery = 1, marksmanship = 2, survival = 3, survivalweave = 3, survivalmelee = 3 },
  ROGUE = { assassination = 1, combat = 2, combatvenom = 2, subtlety = 3 },
  PRIEST = { discipline = 1, holy = 2, shadow = 3 },
  SHAMAN = { elemental = 1, enhancement = 2, restoration = 3 },
  MAGE = { arcane = 1, arcanefire = 1, fire = 2, frost = 3 },
  WARLOCK = { affliction = 1, demonology = 2, firebrand = 2, destruction = 3 },
  DRUID = { balance = 1, feral = 2, bear = 2, restoration = 3 },
}
local GAIN_COLS = 4
local GAIN_W = 62

local function FLB()
  local api = rawget(_G, "ForeverLevelingBiS_API")
  if type(api) == "table" and (tonumber(api.version) or 1) >= 4 and type(api.GetSpecLines) == "function"
    and type(api.GetGain) == "function" then
    return api
  end
  return nil
end

-- The player's spec lines: { { n = line number, name, icon, label }, ... } (at most GAIN_COLS); {} without it
local function SpecLines()
  local api = FLB()
  if not api then return {} end
  local ok, lines = pcall(api.GetSpecLines)
  if not ok or type(lines) ~= "table" then return {} end
  local _, class = UnitClass("player")
  local out = {}
  for i, line in ipairs(lines) do
    if #out >= GAIN_COLS then break end
    if type(line) == "table" and line.spec then
      local tree = SPEC_TREE[class] and SPEC_TREE[class][line.spec]
      local name = tree and ns.L["LW_TREE_" .. class .. "_" .. tree]
        or (tostring(line.spec):gsub("^%l", string.upper))
      out[#out + 1] = { n = i, name = name, icon = line.icon, label = line.label }
    end
  end
  return out
end

-- an item's gain for a spec line, as a colored cell
local function GainText(id, line)
  local api = FLB()
  if not api then return "" end
  local ok, gain, loading = pcall(api.GetGain, ns.GameSR.Link(id), line)
  if not ok then return "" end
  if loading then return Gray("...") end
  if type(gain) ~= "number" then return Gray("-") end
  local up = tonumber(api.UPGRADE_GAIN) or 0.05
  if gain >= up then return ("|cff4ce64c+%.1f|r"):format(gain) end
  if gain <= -up then return ("|cffff5a4a%.1f|r"):format(gain) end
  return Gray("0")
end

-- the view: my wishes -------------------------------------------------------------------------------------

local function BuildWishes(body, view)
  local L = ns.L
  local LW = ns.GameLW
  local frame = ns.CreateFrame("Frame", nil, body)
  frame:SetAllPoints()
  local v = {}
  v.Head = Header(frame, true, function() view:Refresh() end)
  local left = Pane(frame, "left", 0.42)
  local right = Pane(frame, "right", 0.42)

  v.Title = W.Text(left, "GameFontNormal")
  v.Title:SetPoint("TOPLEFT", 8, -6)
  v.Hint = W.Text(left, "GameFontDisableSmall", L.LW_WISH_HINT)
  v.Hint:SetPoint("TOPLEFT", 8, -24)
  v.Hint:SetPoint("RIGHT", -8, 0)
  v.Hint:SetJustifyH("LEFT")
  v.Hint:SetWordWrap(true)

  local function Change(change)
    local r, raid = PickedRoster(true), PickedRaid()
    if not r then return end
    Say(LW.ChangeWish(r.k, raid.key, change))
  end
  -- from the general wish list (Game/WishList.lua): its items of this raid, not got yet, one or all (in its
  -- order, as far as the roster's number of wishes goes)
  -- and from the council's priorities: the raid's items where the player's class (and tree) is on the list,
  -- the best place first
  local function Section(items, title, list, have, max, none)
    items[#items + 1] = { text = title, isTitle = true }
    local missing = {}
    for _, e in ipairs(list) do if not have[e.id] then missing[#missing + 1] = e.id end end
    if #missing > 1 then
      items[#items + 1] = { text = L.LW_FROM_GENERAL_ALL:format(#missing), onClick = function()
        Change(function(l)
          for _, id in ipairs(missing) do if #l < max then l[#l + 1] = id end end
        end)
      end }
    end
    for _, e in ipairs(list) do
      local id = e.id
      items[#items + 1] = { text = ns.GameSR.Link(id) .. Gray("  " .. e.tag), checked = have[id] == true,
        disabled = have[id] == true, onClick = function()
          if v.count >= max then ns.Print(L.LW_ERR_FULL:format(max)) return end
          Change(function(l) l[#l + 1] = id end)
        end }
    end
    if #list == 0 then items[#items + 1] = { text = Gray(none), disabled = true } end
  end
  v.FromList = W.MenuButton(left, L.LW_TAKE, function()
    local r, raid = PickedRoster(true), PickedRaid()
    local items = {}
    if not r then return { { text = L.LW_TAKE, isTitle = true } } end
    local have = {}
    for _, id in ipairs(LW.Wish(r.k, raid.key, ns.PlayerName())) do have[id] = true end
    if ns.GameWishList then
      local open = {}
      for _, e in ipairs(ns.GameWishList.List(ns.PlayerName())) do
        if not e.got and ns.LootTables.Where(e.id) == raid.key then open[#open + 1] = { id = e.id, tag = "#" .. e.rank } end
      end
      Section(items, L.LW_FROM_GENERAL_TITLE, open, have, r.max, L.LW_FROM_GENERAL_NONE)
    end
    if LW.SeesPrio() then
      local mine = {}
      for _, boss in ipairs(raid.bosses) do
        for _, id in ipairs(boss.items) do
          local p = LW.Prio(r.k, id)
          local place = p and LW.PrioRank(p, ns.PlayerName())
          if place then mine[#mine + 1] = { id = id, place = place, n = #mine, tag = L.LW_PRIO_N:format(place) } end
        end
      end
      table.sort(mine, function(a, b)
        if a.place ~= b.place then return a.place < b.place end
        return a.n < b.n
      end)
      Section(items, L.LW_FROM_PRIO_TITLE, mine, have, r.max, L.LW_FROM_PRIO_NONE)
    end
    return items
  end, 120, 320)
  v.FromList:SetPoint("TOPRIGHT", -8, -2)
  W.Tooltip(v.FromList, L.LW_TAKE, L.LW_TAKE_TIP)
  v.Title:SetPoint("RIGHT", v.FromList, "LEFT", -8, 0)
  v.Title:SetWordWrap(false)
  v.List = W.ScrollList(left, 26, function(row)
    row:EnableMouse(true)
    row.Rank = W.Text(row, "GameFontNormal")
    row.Rank:SetPoint("LEFT", 4, 0)
    row.Rank:SetWidth(22)
    row.Rank:SetJustifyH("RIGHT")
    row.Icon = W.Icon(row, 20)
    row.Icon.Border:SetPoint("LEFT", 30, 0)
    row.Link = W.Text(row, "GameFontHighlightSmall")
    row.Link:SetPoint("LEFT", 56, 0)
    row.Link:SetPoint("RIGHT", -80, 0)
    row.Link:SetWordWrap(false)
    RowButtons(row, function(self) Change(function(l) Move(l, self.index, self.index - 1) end) end,
      function(self) Change(function(l) Move(l, self.index, self.index + 1) end) end,
      function(self) Change(function(l) table.remove(l, self.index) end) end)
    row:SetScript("OnEnter", function(self)
      if drag then return end
      ItemTip(self, self.id, { Gray(L.LW_DRAG_TIP) })
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnMouseUp", function(self)
      if self.id then ItemClick(self.id) end
    end)
    Sortable(function() return v.List end, row, function(from, to) Change(function(l) Move(l, from, to) end) end,
      function() return v.editable end)
  end, function(row, e, index)
    row.index, row.id = index, e.id
    row.Rank:SetText(index .. ".")
    row.Icon:SetTexture(Icon(e.id))
    local _, boss = ns.LootTables.Where(e.id)
    row.Link:SetText(ns.GameSR.Link(e.id) .. Gray("  " .. (boss or "")))
    ShowButtons(row, v.editable, index == 1, index == v.count)
  end)
  v.List:Place(4, -58, -4, 30)
  v.Empty = W.Text(left, "GameFontDisableSmall", L.LW_WISH_EMPTY)
  v.Empty:SetPoint("TOPLEFT", 12, -66)
  v.Empty:SetPoint("RIGHT", -12, 0)
  v.Empty:SetJustifyH("LEFT")
  v.Empty:SetWordWrap(true)
  v.Who = W.Text(left, "GameFontDisableSmall")
  v.Who:SetPoint("BOTTOMLEFT", 8, 10)
  v.Who:SetPoint("RIGHT", -8, 0)
  v.Who:SetJustifyH("LEFT")
  v.Who:SetWordWrap(false)

  -- right: the raid's loot
  v.LootTitle = W.Text(right, "GameFontNormal", L.LW_LOOT_TITLE)
  v.LootTitle:SetPoint("TOPLEFT", 8, -6)
  v.Search = W.EditBox(right, 160)
  v.Search:SetPoint("TOPRIGHT", -10, -4)
  v.Search.Hint = W.Text(v.Search, "GameFontDisableSmall", L.LW_SEARCH)
  v.Search.Hint:SetPoint("LEFT", 2, 0)
  v.Search:HookScript("OnTextChanged", function(self)
    self.Hint:SetShown((self:GetText() or "") == "")
    view:Refresh()
  end)
  local function Toggle(id)
    local r = PickedRoster(true)
    if not r or not v.editable then return end
    local at
    for i, have in ipairs(LW.Wish(r.k, PickedRaid().key, ns.PlayerName())) do if have == id then at = i end end
    if not at and v.count >= r.max then ns.Print(L.LW_ERR_FULL:format(r.max)) return end
    Change(function(l) if at then table.remove(l, at) else l[#l + 1] = id end end)
  end
  v.Loot = W.ScrollList(right, 22, function(row)
    row:EnableMouse(true)
    row:RegisterForDrag("LeftButton")
    row.Hl = row:CreateTexture(nil, "BACKGROUND")
    row.Hl:SetAllPoints()
    row.Hl:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.14)
    row.Boss = W.Text(row, "GameFontNormal")
    row.Boss:SetPoint("LEFT", 6, 0)
    row.Icon = W.Icon(row, 16)
    row.Icon.Border:SetPoint("LEFT", 8, 0)
    row.Link = W.Text(row, "GameFontHighlightSmall")
    row.Link:SetPoint("LEFT", 30, 0)
    row.Link:SetPoint("RIGHT", -170, 0)
    row.Link:SetWordWrap(false)
    row.Info = W.Text(row, "GameFontHighlightSmall")
    row.Info:SetPoint("RIGHT", -6, 0)
    row.Info:SetWidth(160)
    row.Info:SetJustifyH("RIGHT")
    row.Info:SetWordWrap(false)
    row.Gains = {}
    for i = 1, GAIN_COLS do
      local cell = W.Text(row, "GameFontHighlightSmall")
      cell:SetWidth(GAIN_W - 4)
      cell:SetJustifyH("RIGHT")
      cell:SetWordWrap(false)
      row.Gains[i] = cell
    end
    row:SetScript("OnMouseUp", function(self, button)
      if not self.id then return end
      if ItemClick(self.id) then return end
      if button == "LeftButton" then Toggle(self.id) elseif button == "RightButton" then GeneralMenu(self, self.id) end
    end)
    row:SetScript("OnDragStart", function(self)
      if not self.id or not v.editable then return end
      drag = { kind = "item", id = self.id }
      self:SetAlpha(0.45)
    end)
    row:SetScript("OnDragStop", function(self)
      self:SetAlpha(1)
      local d = drag
      drag = nil
      if not d or d.kind ~= "item" or not left:IsMouseOver() then return end
      local r = PickedRoster(true)
      if not r then return end
      local to = RowUnderMouse(v.List)
      Change(function(l)
        for i, have in ipairs(l) do if have == d.id then table.remove(l, i) break end end
        if #l >= r.max then return end
        table.insert(l, math.min(to or (#l + 1), #l + 1), d.id)
      end)
    end)
    row:SetScript("OnEnter", function(self)
      if not self.id then return end
      local lines = {}
      local r = PickedRoster(true)
      local p = r and LW.SeesPrio() and LW.Prio(r.k, self.id)
      if p then lines[#lines + 1] = Gold(L.LW_PRIO) .. "  " .. LW.PrioText(p) end
      lines[#lines + 1] = Gray(L.LW_LOOT_TIP)
      ItemTip(self, self.id, lines)
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, e)
    row.id = e.id
    row.Boss:SetShown(e.boss ~= nil and not e.id)
    -- the spec lines' gains (Forever Leveling BiS), right of the link
    local lines = v.lines or {}
    row.Link:SetPoint("RIGHT", -(170 + #lines * GAIN_W), 0)
    for i, cell in ipairs(row.Gains) do
      local line = lines[i]
      cell:SetShown(line ~= nil and e.id ~= nil)
      if line then
        cell:ClearAllPoints()
        cell:SetPoint("RIGHT", -(170 + (#lines - i) * GAIN_W), 0)
        if e.id then cell:SetText(GainText(e.id, line.n)) end
      end
    end
    row.Icon:SetShown(e.id ~= nil)
    row.Icon.Border:SetShown(e.id ~= nil)
    row.Link:SetShown(e.id ~= nil)
    row.Info:SetShown(e.id ~= nil)
    if not e.id then
      row.Boss:SetText(e.boss)
      row.Hl:Hide()
      return
    end
    row.Icon:SetTexture(Icon(e.id))
    row.Link:SetText(ns.GameSR.Link(e.id))
    local rank = v.ranks[e.id]
    row.Hl:SetShown(rank ~= nil)
    local parts = {}
    if rank then parts[#parts + 1] = Gold(L.LW_MY_RANK:format(rank)) end
    local r = v.roster
    if r and LW.SeesPrio() then
      local p = LW.Prio(r.k, e.id)
      local place = p and LW.PrioRank(p, ns.PlayerName())
      if place then parts[#parts + 1] = "|cff4ce64c" .. L.LW_PRIO_N:format(place) .. "|r"
      elseif p then parts[#parts + 1] = Gray(L.LW_PRIO_OTHERS) end
    end
    if r and LW.SeesWishes() then
      local n = #LW.Wishers(r.k, e.id)
      if n > 0 then parts[#parts + 1] = Gray(L.LW_WISHERS_N:format(n)) end
    end
    -- on the own general wish list (and not in the roster wishes yet)
    local gw = not rank and ns.GameWishList and ns.GameWishList.Has(ns.PlayerName(), e.id)
    if gw and not gw.got then table.insert(parts, 1, "|cff7fbfff" .. L.WL_LIST_N:format(gw.rank) .. "|r") end
    row.Info:SetText(table.concat(parts, "  "))
  end)
  v.Loot:Place(4, -30, -4, 4)
  -- the heads of the gain columns (the spec lines of Forever Leveling BiS)
  v.GainHeads = {}
  for i = 1, GAIN_COLS do
    local head = ns.CreateFrame("Frame", nil, right)
    head:SetSize(GAIN_W - 2, 16)
    head:EnableMouse(true)
    head.Text = W.Text(head, "GameFontNormalSmall")
    head.Text:SetAllPoints()
    head.Text:SetJustifyH("RIGHT")
    head.Text:SetWordWrap(false)
    head:SetScript("OnEnter", function(self)
      if not self.line then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(self.line.label or self.line.name)
      GameTooltip:AddLine(L.LW_GAIN_TIP, 0.8, 0.8, 0.8, true)
      GameTooltip:Show()
    end)
    head:SetScript("OnLeave", function() GameTooltip:Hide() end)
    v.GainHeads[i] = head
  end
  -- (the answers change with gear, level, spec lines: redraw)
  local api = FLB()
  if api and type(api.OnChanged) == "function" then
    pcall(api.OnChanged, function() if frame:IsVisible() then view:Refresh() end end)
  end

  function v:Refresh()
    local r = self.Head:Refresh()
    self.roster = r
    local raid = PickedRaid()
    local me = ns.PlayerName()
    local list = r and LW.Wish(r.k, raid.key, me) or {}
    self.count = #list
    self.ranks = {}
    for i, id in ipairs(list) do self.ranks[id] = i end
    local locked = r and LW.Locked(r.k)
    self.editable = r ~= nil and not locked and not ns.GameDKP.demo
    self.Title:SetText(r and L.LW_WISH_TITLE:format(ns.LootTables.IconText(raid.key) .. raid.name, #list, r.max) or L.LW_WISH_TITLE_NONE)
    self.FromList:SetShown(self.editable == true and ns.GameWishList ~= nil)
    local items = {}
    for i, id in ipairs(list) do items[i] = { id = id } end
    self.List:SetItems(items)
    self.Empty:SetShown(#list == 0)
    self.Empty:SetText(r and L.LW_WISH_EMPTY or (#LW.Rosters() > 0 and L.LW_NOT_IN_ROSTER or L.LW_NO_ROSTER_YET))
    self.Head.State:SetText(r and LockText(r.k) or Gray(L.LW_WISH_STATE))
    local rec = r and (ns.GameDKP.Data() or {}).lcouncil
    rec = rec and rec.wishes and rec.wishes[r.k .. "#" .. raid.key .. "#" .. ns.Names.Key(me)]
    self.Who:SetText(rec and rec.ts and Gray(L.LW_SAVED_AT:format(date("%d.%m. %H:%M", rec.ts))) or "")
    self.lines = SpecLines()
    self.Loot:Place(4, #self.lines > 0 and -46 or -30, -4, 4)
    for i, head in ipairs(self.GainHeads) do
      local line = self.lines[i]
      head.line = line
      head:SetShown(line ~= nil)
      if line then
        head:ClearAllPoints()
        head:SetPoint("BOTTOMRIGHT", self.Loot, "TOPRIGHT", -(170 + (#self.lines - i) * GAIN_W), 2)
        head.Text:SetText((line.icon and ("|T" .. line.icon .. ":14:14|t ") or "") .. line.name)
      end
    end
    self.Loot:SetItems(LootRows(raid, self.Search:GetText()))
  end
  v.frame = frame
  return v
end

-- the view: the loot lists with the council's priorities -----------------------------------------------

local function BuildLists(body, view)
  local L = ns.L
  local LW = ns.GameLW
  local frame = ns.CreateFrame("Frame", nil, body)
  frame:SetAllPoints()
  local v = {}
  v.Head = Header(frame, false, function() view:Refresh() end)
  local left = Pane(frame, "left", 0.55)
  local right = Pane(frame, "right", 0.55)

  v.Search = W.EditBox(left, 160)
  v.Search:SetPoint("TOPRIGHT", -10, -4)
  v.Search.Hint = W.Text(v.Search, "GameFontDisableSmall", L.LW_SEARCH)
  v.Search.Hint:SetPoint("LEFT", 2, 0)
  v.Search:HookScript("OnTextChanged", function(self)
    self.Hint:SetShown((self:GetText() or "") == "")
    view:Refresh()
  end)
  v.LootTitle = W.Text(left, "GameFontNormal", L.LW_LISTS_TITLE)
  v.LootTitle:SetPoint("TOPLEFT", 8, -6)
  v.Loot = W.ScrollList(left, 22, function(row)
    row:EnableMouse(true)
    row.Hl = row:CreateTexture(nil, "BACKGROUND")
    row.Hl:SetAllPoints()
    row.Hl:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.18)
    row.Boss = W.Text(row, "GameFontNormal")
    row.Boss:SetPoint("LEFT", 6, 0)
    row.Icon = W.Icon(row, 16)
    row.Icon.Border:SetPoint("LEFT", 8, 0)
    row.Link = W.Text(row, "GameFontHighlightSmall")
    row.Link:SetPoint("LEFT", 30, 0)
    row.Link:SetWidth(200)
    row.Link:SetWordWrap(false)
    row.Prio = W.Text(row, "GameFontHighlightSmall")
    row.Prio:SetPoint("LEFT", 236, 0)
    row.Prio:SetPoint("RIGHT", -64, 0)
    row.Prio:SetWordWrap(false)
    row.Wish = W.Text(row, "GameFontDisableSmall")
    row.Wish:SetPoint("RIGHT", -6, 0)
    row:SetScript("OnMouseUp", function(self, button)
      if not self.id then return end
      if ItemClick(self.id) then return end
      if button == "RightButton" then GeneralMenu(self, self.id) return end
      sel.item = self.id
      view:Refresh()
    end)
    row:SetScript("OnEnter", function(self) ItemTip(self, self.id) end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, e)
    row.id = e.id
    row.Boss:SetShown(not e.id)
    for _, part in ipairs({ row.Icon, row.Icon.Border, row.Link, row.Prio, row.Wish }) do part:SetShown(e.id ~= nil) end
    if not e.id then
      row.Boss:SetText(e.boss)
      row.Hl:Hide()
      return
    end
    row.Hl:SetShown(sel.item == e.id)
    row.Icon:SetTexture(Icon(e.id))
    row.Link:SetText(ns.GameSR.Link(e.id))
    local r = v.roster
    local p = r and LW.SeesPrio() and LW.Prio(r.k, e.id)
    local note = not p and LW.SeesPrio() and ns.GameLC.Prio(e.id)
    row.Prio:SetText(p and LW.PrioText(p) or note and Gray(note.t) or "")
    local n = r and LW.SeesWishes() and #LW.Wishers(r.k, e.id) or 0
    row.Wish:SetText(n > 0 and L.LW_WISHERS_N:format(n) or "")
  end)
  v.Loot:Place(4, -30, -4, 4)

  -- right: the item picked
  v.Icon = W.Icon(right, 26)
  v.Icon.Border:SetPoint("TOPLEFT", 10, -8)
  v.Link = W.Text(right, "GameFontHighlight")
  v.Link:SetPoint("TOPLEFT", 44, -8)
  v.Link:SetPoint("RIGHT", -8, 0)
  v.Link:SetWordWrap(false)
  -- the item picked: its tooltip, and a link or the dressing room with shift or ctrl
  local area = ns.CreateFrame("Frame", nil, right)
  area:SetPoint("TOPLEFT", 6, -4)
  area:SetPoint("RIGHT", -8, 0)
  area:SetHeight(36)
  area:EnableMouse(true)
  area:SetScript("OnEnter", function(self) ItemTip(self, sel.item) end)
  area:SetScript("OnLeave", function() GameTooltip:Hide() end)
  area:SetScript("OnMouseUp", function() if sel.item then ItemClick(sel.item) end end)
  v.By = W.Text(right, "GameFontDisableSmall")
  v.By:SetPoint("TOPLEFT", 44, -24)
  v.By:SetPoint("RIGHT", -8, 0)
  v.By:SetJustifyH("LEFT")
  v.By:SetWordWrap(false)
  v.PrioTitle = W.Text(right, "GameFontNormal", L.LW_PRIO)
  v.PrioTitle:SetPoint("TOPLEFT", 10, -46)

  local function Change(change)
    local r = v.roster
    if not r or not sel.item then return end
    Say(LW.ChangePrio(r.k, sel.item, change))
  end
  v.Prio = W.ScrollList(right, 26, function(row)
    row:EnableMouse(true)
    row.Rank = W.Text(row, "GameFontNormal")
    row.Rank:SetPoint("LEFT", 4, 0)
    row.Rank:SetWidth(20)
    row.Rank:SetJustifyH("RIGHT")
    row.Class = W.Text(row, "GameFontHighlightSmall")
    row.Class:SetPoint("LEFT", 30, 0)
    row.Class:SetPoint("RIGHT", -80, 0)
    row.Class:SetJustifyH("LEFT")
    RowButtons(row, function(self) Change(function(l) Move(l, self.index, self.index - 1) end) end,
      function(self) Change(function(l) Move(l, self.index, self.index + 1) end) end,
      function(self) Change(function(l) table.remove(l, self.index) end) end)
    Sortable(function() return v.Prio end, row, function(from, to) Change(function(l) Move(l, from, to) end) end,
      function() return v.editable end)
  end, function(row, e, index)
    row.index = index
    row.Rank:SetText(index .. ".")
    row.Class:SetText(LW.ClassText(e[1], e[2], true, true))
    ShowButtons(row, v.editable, index == 1, index == v.count)
  end)
  v.Prio:Place(4, -64, -4, 216)
  -- the council's note on the item (the old priority list, Game/LootCouncil.lua LC.SetPrio): free text, for
  -- every raid; shown in the council's and the answer window
  v.NoteLabel = W.Text(right, "GameFontNormalSmall", L.LW_NOTE)
  v.NoteLabel:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 10, 194)
  v.Note = W.EditBox(right, 200)
  v.Note:SetPoint("LEFT", v.NoteLabel, "RIGHT", 8, 0)
  v.Note:SetPoint("RIGHT", right, "RIGHT", -12, 0)
  v.Note:SetMaxLetters(80)
  v.Note.Hint = W.Text(v.Note, "GameFontDisableSmall", L.LW_NOTE_HINT)
  v.Note.Hint:SetPoint("LEFT", 2, 0)
  v.Note:HookScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  v.Note:SetScript("OnEnterPressed", function(self)
    if sel.item then Say(ns.GameLC.SetPrio(sel.item, self:GetText())) end
    self:ClearFocus()
  end)
  v.Note:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
    view:Refresh()
  end)
  W.Tooltip(v.Note, L.LW_NOTE, L.LW_NOTE_TIP)
  v.NoteText = W.Text(right, "GameFontHighlightSmall")
  v.NoteText:SetPoint("LEFT", v.NoteLabel, "RIGHT", 8, 0)
  v.NoteText:SetPoint("RIGHT", right, "RIGHT", -12, 0)
  v.NoteText:SetJustifyH("LEFT")
  v.NoteText:SetWordWrap(false)
  v.PrioEmpty = W.Text(right, "GameFontDisableSmall")
  v.PrioEmpty:SetPoint("TOPLEFT", 14, -70)
  v.PrioEmpty:SetPoint("RIGHT", -12, 0)
  v.PrioEmpty:SetJustifyH("LEFT")
  v.PrioEmpty:SetWordWrap(true)

  -- the council adds a class (and a tree) at the end
  v.add = { class = "WARRIOR", tree = 0 }
  v.AddClass = W.MenuButton(right, "", function()
    local items = { { text = L.LW_CLASS, isTitle = true } }
    for _, classFile in ipairs(LW.CLASSES) do
      items[#items + 1] = { text = LW.ClassText(classFile, nil, true, true), checked = v.add.class == classFile,
        onClick = function()
          v.add.class, v.add.tree = classFile, 0
          view:Refresh()
        end }
    end
    return items
  end, 110, 160)
  v.AddTree = W.MenuButton(right, "", function()
    local items = { { text = L.LW_TREE, isTitle = true },
      { text = LW.Icon(v.add.class, 0) .. " " .. L.LW_TREE_ANY, checked = v.add.tree == 0, onClick = function() v.add.tree = 0; view:Refresh() end } }
    for t = 1, 3 do
      items[#items + 1] = { text = LW.Icon(v.add.class, t) .. " " .. L["LW_TREE_" .. v.add.class .. "_" .. t], checked = v.add.tree == t,
        onClick = function() v.add.tree = t; view:Refresh() end }
    end
    return items
  end, 110, 160)
  v.AddButton = W.Button(right, L.LW_ADD, function()
    Change(function(l)
      for _, e in ipairs(l) do if e[1] == v.add.class and e[2] == v.add.tree then return end end
      l[#l + 1] = { v.add.class, v.add.tree }
    end)
  end, 70, { small = true })
  v.AddClass:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 10, 160)
  v.AddTree:SetPoint("LEFT", v.AddClass, "RIGHT", 4, 0)
  v.AddButton:SetPoint("LEFT", v.AddTree, "RIGHT", 4, 0)
  W.Tooltip(v.AddButton, L.LW_ADD, L.LW_ADD_TIP)

  -- who wishes for it
  v.WishTitle = W.Text(right, "GameFontNormal", L.LW_WISHERS)
  v.WishTitle:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 10, 132)
  v.Wishers = W.ScrollList(right, 18, function(row)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 6, 0)
    row.Name:SetWidth(140)
    row.Name:SetWordWrap(false)
    row.Rank = W.Text(row, "GameFontHighlightSmall")
    row.Rank:SetPoint("LEFT", 150, 0)
    row.Prio = W.Text(row, "GameFontDisableSmall")
    row.Prio:SetPoint("LEFT", 220, 0)
    row.Prio:SetPoint("RIGHT", -6, 0)
    row.Prio:SetWordWrap(false)
  end, function(row, w)
    row.Name:SetText(Colored(w.name))
    row.Rank:SetText(w.general and ("|cff7fbfff" .. L.WL_LIST_N:format(w.rank) .. "|r") or Gold(L.LW_MY_RANK:format(w.rank)))
    local place = v.prio and LW.PrioRank(v.prio, w.name)
    row.Prio:SetText(place and ("|cff4ce64c" .. L.LW_PRIO_N:format(place) .. "|r") or "")
  end)
  v.Wishers:Place(4, -1000, -4, 4)
  v.WishEmpty = W.Text(right, "GameFontDisableSmall")
  v.WishEmpty:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 14, 110)
  v.WishEmpty:SetPoint("RIGHT", -12, 0)
  v.WishEmpty:SetJustifyH("LEFT")
  right:HookScript("OnSizeChanged", function(self)
    local h = self:GetHeight() or 400
    v.Wishers:Place(4, -(h - 124), -4, 4)
  end)

  function v:Refresh()
    local r = self.Head:Refresh()
    self.roster = r
    local raid = PickedRaid()
    if sel.item and ns.LootTables.Where(sel.item) ~= raid.key then sel.item = nil end
    local rows = LootRows(raid, self.Search:GetText())
    if not sel.item then for _, e in ipairs(rows) do if e.id then sel.item = e.id break end end end
    self.Loot:SetItems(rows)
    local council = ns.GameLC.CanVote()
    self.Head.State:SetText(r and LockText(r.k) or Gray(council and L.LW_LISTS_STATE_COUNCIL or L.LW_LISTS_STATE))
    local id = sel.item
    local seesPrio, seesWishes = LW.SeesPrio(), LW.SeesWishes()
    local p = r and id and LW.Prio(r.k, id)
    self.prio = seesPrio and p or nil
    self.editable = council and r ~= nil and id ~= nil and not ns.GameDKP.demo and not LW.Locked(r.k)
    self.Icon:SetTexture(id and Icon(id) or "Interface\\Icons\\INV_Misc_QuestionMark")
    self.Link:SetText(id and ns.GameSR.Link(id) or Gray(L.LW_PICK_ITEM))
    local _, boss = ns.LootTables.Where(id or 0)
    self.By:SetText(p and seesPrio and Gray(L.LW_SET_BY:format(Colored(p.by), date("%d.%m.%y %H:%M", p.ts)))
      or Gray(boss or ""))
    local list = self.prio and self.prio.l or {}
    self.count = #list
    self.Prio:SetItems(list)
    self.PrioEmpty:SetShown(#list == 0)
    -- the note: the council writes it, the others read it
    local note = id and seesPrio and ns.GameLC.Prio(id)
    local writes = council and id ~= nil and not ns.GameDKP.demo
    self.Note:SetShown(writes)
    self.NoteText:SetShown(not writes)
    self.NoteLabel:SetShown(writes or note ~= nil)
    if writes and not self.Note:HasFocus() then self.Note:SetText(note and note.t or "") end
    self.NoteText:SetText(note and ("|cffffd100" .. note.t .. "|r" .. Gray("  " .. L.LW_SET_BY:format(Colored(note.by), date("%d.%m.", note.ts)))) or "")
    self.PrioEmpty:SetText(not r and L.LW_NO_ROSTER_YET or not seesPrio and L.LW_PRIO_HIDDEN
      or council and L.LW_PRIO_EMPTY_COUNCIL or L.LW_PRIO_EMPTY)
    for _, control in ipairs({ self.AddClass, self.AddTree, self.AddButton }) do control:SetShown(self.editable) end
    self.AddClass:SetText(LW.ClassText(self.add.class, nil, true, true))
    self.AddTree:SetText(LW.Icon(self.add.class, self.add.tree) .. " " .. (self.add.tree > 0 and L["LW_TREE_" .. self.add.class .. "_" .. self.add.tree] or L.LW_TREE_ANY))
    local wishers = {}
    local seen = {}
    for _, w in ipairs((r and id and seesWishes) and LW.Wishers(r.k, id) or {}) do
      wishers[#wishers + 1] = w
      seen[ns.Names.Key(w.name)] = true
    end
    -- then the general wish list (Game/WishList.lua), not got yet
    for _, w in ipairs((id and ns.GameWishList) and ns.GameWishList.Wishers(id) or {}) do
      if not w.got and not seen[ns.Names.Key(w.name)] then wishers[#wishers + 1] = { name = w.name, rank = w.rank, general = true } end
    end
    self.Wishers:SetItems(wishers)
    self.WishEmpty:SetShown(#wishers == 0)
    self.WishEmpty:SetText(seesWishes and L.LW_WISHERS_NONE or L.LW_WISHERS_HIDDEN)
  end
  v.frame = frame
  return v
end

-- the view: the rosters (officers) ------------------------------------------------------------------------

local function BuildRosters(body, view)
  local L = ns.L
  local LW = ns.GameLW
  local frame = ns.CreateFrame("Frame", nil, body)
  frame:SetAllPoints()
  local v = {}
  local left = Pane(frame, "left", 0.36, -4)
  local right = Pane(frame, "right", 0.36, -4)
  local function Picked() return LW.Roster(sel.edit) end

  v.Title = W.Text(left, "GameFontNormal", L.LW_ROSTERS)
  v.Title:SetPoint("TOPLEFT", 8, -8)
  v.New = W.Button(left, L.LW_NEW_ROSTER, function()
    local r, why = LW.NewRoster()
    Say(r ~= nil, why)
    if r then sel.edit = r.k end
    view:Refresh()
  end, 90, { small = true })
  v.New:SetPoint("TOPRIGHT", -8, -4)
  v.List = W.ScrollList(left, 34, function(row)
    row:EnableMouse(true)
    row.Hl = row:CreateTexture(nil, "BACKGROUND")
    row.Hl:SetAllPoints()
    row.Hl:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.18)
    row.Name = W.Text(row, "GameFontHighlight")
    row.Name:SetPoint("TOPLEFT", 8, -3)
    row.Info = W.Text(row, "GameFontDisableSmall")
    row.Info:SetPoint("TOPLEFT", 8, -18)
    row.Info:SetPoint("RIGHT", -6, 0)
    row.Info:SetJustifyH("LEFT")
    row.Info:SetWordWrap(false)
    row:SetScript("OnMouseUp", function(self)
      sel.edit = self.k
      view:Refresh()
    end)
  end, function(row, r)
    row.k = r.k
    row.Hl:SetShown(sel.edit == r.k)
    row.Name:SetText(r.n)
    row.Info:SetText(L.LW_ROSTER_INFO:format(#LW.Members(r) > 0 and tostring(#LW.Members(r)) or L.LW_EVERYONE, r.max, #r.pl)
      .. (r.lk and ("  |cffff9933" .. L.LW_LOCK_MARK .. "|r") or ""))
  end)
  v.List:Place(4, -32, -4, 112)
  v.Empty = W.Text(left, "GameFontDisableSmall", L.LW_NO_ROSTER_YET)
  v.Empty:SetPoint("TOPLEFT", 12, -40)
  v.Empty:SetPoint("RIGHT", -12, 0)
  v.Empty:SetJustifyH("LEFT")
  v.Empty:SetWordWrap(true)

  -- the options for every roster: who sees what
  v.OptTitle = W.Text(left, "GameFontNormal", L.LW_OPTIONS)
  v.OptTitle:SetPoint("BOTTOMLEFT", 8, 86)
  local function Opt(key, label, values, y)
    local text = W.Text(left, "GameFontHighlightSmall", label)
    text:SetPoint("BOTTOMLEFT", 10, y)
    local button = W.MenuButton(left, "", function()
      local items = { { text = label, isTitle = true } }
      for _, e in ipairs(values) do
        items[#items + 1] = { text = e[2], checked = LW.Options()[key] == e[1],
          onClick = function() Say(LW.SetOption(key, e[1])) end }
      end
      return items
    end, 110, 170)
    button:SetPoint("BOTTOMRIGHT", -8, y - 4)
    button.values = values
    button.key = key
    return button
  end
  v.Opts = {
    Opt("pv", L.LW_OPT_PRIO, { { "all", L.LW_OPT_ALL }, { "council", L.LW_OPT_COUNCIL } }, 62),
    Opt("wv", L.LW_OPT_WISHES, { { "council", L.LW_OPT_COUNCIL }, { "all", L.LW_OPT_ALL } }, 36),
    Opt("lock", L.LW_OPT_LOCK, { { true, L.LW_OPT_YES }, { false, L.LW_OPT_NO } }, 10),
  }

  -- right: the roster picked
  v.NameLabel = W.Text(right, "GameFontNormalSmall", L.LW_NAME)
  v.NameLabel:SetPoint("TOPLEFT", 10, -12)
  v.Name = W.EditBox(right, 160)
  v.Name:SetPoint("LEFT", v.NameLabel, "RIGHT", 8, 0)
  v.Name:SetMaxLetters(24)
  v.Name:SetScript("OnEnterPressed", function(self)
    local r = Picked()
    if r then Say(LW.Rename(r.k, self:GetText())) end
    self:ClearFocus()
  end)
  v.Name:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
    view:Refresh()
  end)
  v.MaxLabel = W.Text(right, "GameFontNormalSmall", L.LW_MAX)
  v.MaxLabel:SetPoint("LEFT", v.Name, "RIGHT", 18, 0)
  v.Minus = W.Button(right, "-", function()
    local r = Picked()
    if r then Say(LW.SetMax(r.k, r.max - 1)) end
  end, 24, { small = true, pad = 8 })
  v.Minus:SetPoint("LEFT", v.MaxLabel, "RIGHT", 6, 0)
  v.Max = W.Text(right, "GameFontHighlight")
  v.Max:SetPoint("LEFT", v.Minus, "RIGHT", 6, 0)
  v.Max:SetWidth(22)
  v.Plus = W.Button(right, "+", function()
    local r = Picked()
    if r then Say(LW.SetMax(r.k, r.max + 1)) end
  end, 24, { small = true, pad = 8 })
  v.Plus:SetPoint("LEFT", v.Max, "RIGHT", 4, 0)
  W.Tooltip(v.Plus, L.LW_MAX, L.LW_MAX_TIP)
  v.Delete = W.Button(right, "|cffff5a4a" .. L.LW_DELETE .. "|r", function()
    local r = Picked()
    if not r then return end
    UI.Confirm(L.LW_DELETE_CONFIRM:format(r.n), { run = function()
      Say(LW.DeleteRoster(r.k))
      sel.edit = nil
      view:Refresh()
    end }, L.LW_DELETE, true)
  end, 80, { small = true })
  v.Delete:SetPoint("TOPRIGHT", -8, -8)
  -- the lock: wishes and priorities of the roster closed for everyone, until an officer opens them again
  v.Lock = W.Button(right, "", function()
    local r = Picked()
    if r then Say(LW.SetLock(r.k, not r.lk)) end
  end, 90, { small = true })
  v.Lock:SetPoint("RIGHT", v.Delete, "LEFT", -6, 0)
  W.Tooltip(v.Lock, L.LW_LOCK, L.LW_LOCK_TIP)

  -- the line-ups of the raid planner that use it
  v.PlansLabel = W.Text(right, "GameFontNormalSmall", L.LW_PLANS)
  v.PlansLabel:SetPoint("TOPLEFT", 10, -44)
  v.Plans = W.MenuButton(right, L.LW_PLANS_PICK, function()
    local r = Picked()
    if not r then return {} end
    local items = { { text = L.LW_PLANS, isTitle = true } }
    for _, plan in ipairs(ns.RosterPlan.List()) do
      if not ns.GameRaidLog.Archived(plan.id) then
        local in_ = false
        for _, id in ipairs(r.pl) do if id == plan.id then in_ = true end end
        local other = not in_ and LW.RosterOfPlan(plan.id)
        items[#items + 1] = { text = plan.name .. (other and Gray("  (" .. other.n .. ")") or ""), checked = in_,
          onClick = function() Say(LW.SetPlanRoster(plan.id, (not in_) and r.k or nil)) end }
      end
    end
    if #items == 1 then items[2] = { text = Gray(L.LW_PLANS_NONE), disabled = true } end
    return items
  end, 150, 260)
  v.Plans:SetPoint("LEFT", v.PlansLabel, "RIGHT", 8, 0)
  W.Tooltip(v.Plans, L.LW_PLANS, L.LW_PLANS_TIP)
  v.PlanNames = W.Text(right, "GameFontHighlightSmall")
  v.PlanNames:SetPoint("LEFT", v.Plans, "RIGHT", 10, 0)
  v.PlanNames:SetPoint("RIGHT", -8, 0)
  v.PlanNames:SetJustifyH("LEFT")
  v.PlanNames:SetWordWrap(false)

  -- the members
  v.MembersTitle = W.Text(right, "GameFontNormal", L.LW_MEMBERS)
  v.MembersTitle:SetPoint("TOPLEFT", 10, -78)
  v.AddName = W.EditBox(right, 160)
  v.AddName:SetPoint("TOPLEFT", 14, -98)
  v.AddName.Hint = W.Text(v.AddName, "GameFontDisableSmall", L.LW_ADD_MEMBER_HINT)
  v.AddName.Hint:SetPoint("LEFT", 2, 0)
  v.AddName:HookScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  local function AddMember()
    local r = Picked()
    if not r then return end
    local name = v.AddName:GetText() or ""
    if name == "" and UnitExists("target") and UnitIsPlayer("target") then name = UnitName("target") end
    local ok, why = LW.AddMember(r.k, name)
    if ok then
      v.AddName:SetText("")
      v.AddName:ClearFocus()
    end
    Say(ok, why)
  end
  v.AddName:SetScript("OnEnterPressed", AddMember)
  v.Add = W.Button(right, L.LW_ADD, AddMember, 70, { small = true })
  v.Add:SetPoint("LEFT", v.AddName, "RIGHT", 8, 0)
  v.Members = W.ScrollList(right, 20, function(row)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 6, 0)
    row.Name:SetPoint("RIGHT", -40, 0)
    row.Name:SetJustifyH("LEFT")
    row.Remove = ArtButton(row, REMOVE, 20, function(self)
      local r = Picked()
      if r then Say(LW.RemoveMember(r.k, self:GetParent().name)) end
    end, L.LW_REMOVE)
    row.Remove:SetPoint("RIGHT", -2, 0)
  end, function(row, m)
    row.name = m.name
    local classFile, tree = LW.SpecOf(m.name)
    row.Name:SetText(Colored(m.name) .. (classFile and tree and ("  " .. LW.Icon(classFile, tree) .. " " .. Gray(L["LW_TREE_" .. classFile .. "_" .. tree])) or "")
      .. (m.plan and ("  " .. Gray(L.LW_FROM_LINEUP)) or ""))
    -- (a line-up's player leaves with the line-up, in the raid planner)
    row.Remove:SetShown(ns.GameDKP.CanEdit() and not m.plan)
  end)
  v.Members:Place(4, -126, -4, 4)
  v.MembersEmpty = W.Text(right, "GameFontDisableSmall", L.LW_MEMBERS_EMPTY)
  v.MembersEmpty:SetPoint("TOPLEFT", 14, -132)
  v.MembersEmpty:SetPoint("RIGHT", -12, 0)
  v.MembersEmpty:SetJustifyH("LEFT")
  v.MembersEmpty:SetWordWrap(true)
  v.NonePicked = W.Text(right, "GameFontDisableSmall", L.LW_PICK_ROSTER)
  v.NonePicked:SetPoint("TOPLEFT", 14, -14)

  local detail = { v.NameLabel, v.Name, v.MaxLabel, v.Minus, v.Max, v.Plus, v.Delete, v.Lock, v.PlansLabel, v.Plans, v.PlanNames,
    v.MembersTitle, v.AddName, v.Add, v.Members, v.MembersEmpty }

  function v:Refresh()
    local can = ns.GameDKP.CanEdit() and not ns.GameDKP.demo
    local rosters = LW.Rosters()
    if not Picked() then sel.edit = rosters[1] and rosters[1].k or nil end
    self.List:SetItems(rosters)
    self.Empty:SetShown(#rosters == 0)
    self.New:SetShown(can)
    local o = LW.Options()
    for _, button in ipairs(self.Opts) do
      for _, e in ipairs(button.values) do
        if o[button.key] == e[1] then button:SetText(e[2]) end
      end
      button:SetEnabled(can)
    end
    local r = Picked()
    for _, control in ipairs(detail) do control:SetShown(r ~= nil) end
    self.NonePicked:SetShown(r == nil)
    if not r then return end
    if not self.Name:HasFocus() then self.Name:SetText(r.n) end
    self.Max:SetText(tostring(r.max))
    for _, control in ipairs({ self.Name, self.Minus, self.Plus, self.Delete, self.Plans, self.AddName, self.Add }) do
      control:SetEnabled(can)
    end
    self.Minus:SetEnabled(can and r.max > 1)
    self.Plus:SetEnabled(can and r.max < LW.MAX_TOP)
    self.Delete:SetShown(can)
    self.Lock:SetShown(can)
    self.Lock:SetText(r.lk and ("|cff4ce64c" .. L.LW_UNLOCK .. "|r") or ("|cffff9933" .. L.LW_LOCK .. "|r"))
    self.Add:SetShown(can)
    self.AddName:SetShown(can)
    local names = {}
    for _, id in ipairs(r.pl) do
      local plan = ns.RosterPlan.Get(id)
      if plan then names[#names + 1] = plan.name end
    end
    self.PlanNames:SetText(#names > 0 and table.concat(names, ", ") or Gray(L.LW_PLANS_NONE_SET))
    local members = LW.Members(r)
    self.MembersTitle:SetText(L.LW_MEMBERS .. Gray("  " .. (#members > 0 and #members or L.LW_EVERYONE)))
    self.Members:SetItems(members)
    self.MembersEmpty:SetShown(#members == 0)
  end
  v.frame = frame
  return v
end

-- the view: the log (who changed what, when) --------------------------------------------------------------

local function BuildLog(body, view)
  local L = ns.L
  local LW = ns.GameLW
  local frame = ns.CreateFrame("Frame", nil, body)
  frame:SetAllPoints()
  local v = {}
  v.Head = Header(frame, false, function() view:Refresh() end, true)
  local pane = Pane(frame, "left", 1, -32)
  v.Search = W.EditBox(pane, 180)
  v.Search:SetPoint("TOPRIGHT", -10, -4)
  v.Search.Hint = W.Text(v.Search, "GameFontDisableSmall", L.LW_LOG_SEARCH)
  v.Search.Hint:SetPoint("LEFT", 2, 0)
  v.Search:HookScript("OnTextChanged", function(self)
    self.Hint:SetShown((self:GetText() or "") == "")
    view:Refresh()
  end)
  v.Title = W.Text(pane, "GameFontNormal", L.LW_LOG_TITLE)
  v.Title:SetPoint("TOPLEFT", 8, -6)
  -- what it shows: everything, the items given (the loot history), the wishes, the priorities
  v.kind = "all"
  local KINDS = { { "all", L.LW_LOG_KIND_ALL }, { "won", L.LW_LOG_KIND_WON }, { "wish", L.LW_LOG_KIND_WISH },
    { "prio", L.LW_LOG_KIND_PRIO } }
  v.Kind = W.MenuButton(pane, "", function()
    local items = { { text = L.LW_LOG_KIND, isTitle = true } }
    for _, k in ipairs(KINDS) do
      items[#items + 1] = { text = k[2], checked = v.kind == k[1], onClick = function()
        v.kind = k[1]
        view:Refresh()
      end }
    end
    return items
  end, 110, 160)
  v.Kind:SetPoint("LEFT", v.Title, "RIGHT", 12, 0)
  v.KindText = function()
    for _, k in ipairs(KINDS) do if k[1] == v.kind then return k[2] end end
    return ""
  end
  local heads = { { L.LW_LOG_WHEN, 6 }, { L.LW_LOG_WHO, 100 }, { L.LW_LOG_WHAT, 230 }, { L.LW_LOG_ITEM, 420 } }
  for _, h in ipairs(heads) do
    local t = W.Text(pane, "GameFontDisableSmall", h[1])
    t:SetPoint("TOPLEFT", h[2] + 4, -30)
  end
  v.List = W.ScrollList(pane, 20, function(row)
    row:EnableMouse(true)
    row.When = W.Text(row, "GameFontDisableSmall")
    row.When:SetPoint("LEFT", 6, 0)
    row.When:SetWidth(90)
    row.Who = W.Text(row, "GameFontHighlightSmall")
    row.Who:SetPoint("LEFT", 100, 0)
    row.Who:SetWidth(124)
    row.Who:SetWordWrap(false)
    row.What = W.Text(row, "GameFontHighlightSmall")
    row.What:SetPoint("LEFT", 230, 0)
    row.What:SetWidth(184)
    row.What:SetWordWrap(false)
    row.Item = W.Text(row, "GameFontHighlightSmall")
    row.Item:SetPoint("LEFT", 420, 0)
    row.Item:SetPoint("RIGHT", -6, 0)
    row.Item:SetWordWrap(false)
    row:SetScript("OnEnter", function(self)
      local e = self.e
      if not e then return end
      local lines = {}
      if e.a == "prio" then lines[1] = Gold(L.LW_PRIO) .. "  " .. (#e.l > 0 and LW.PrioText(e) or L.LW_LOG_PRIO_CLEARED) end
      if e.a == "won" and e.reason ~= "" then lines[1] = e.reason end
      ItemTip(self, e.i, lines)
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnMouseUp", function(self)
      if self.e then ItemClick(self.e.link or self.e.i) end
    end)
  end, function(row, e)
    row.e = e
    row.When:SetText(date("%d.%m. %H:%M", e.ts))
    row.Who:SetText(Colored(e.by))
    local what
    if e.a == "add" then what = "|cff4ce64c" .. L.LW_LOG_ADD:format(e.p or 0) .. "|r"
    elseif e.a == "del" then what = "|cffff5a4a" .. L.LW_LOG_DEL .. "|r"
    elseif e.a == "move" then what = Gold(L.LW_LOG_MOVE:format(e.p or 0))
    elseif e.a == "won" then
      local how = (e.how == "de" and L.DKP_REASON_DE) or (e.how == "self" and L.DKP_REASON_SELF) or e.reason
      what = "|cffa335ee" .. L.LW_LOG_WON .. "|r" .. ((how and how ~= "") and Gray("  " .. how) or "")
    else
      local first = e.l[1]
      what = "|cff6fb8ff" .. (#e.l == 0 and L.LW_LOG_PRIO_CLEARED
        or L.LW_LOG_PRIO:format(LW.ClassText(first[1], first[2], false) .. (#e.l > 1 and (" +" .. (#e.l - 1)) or ""))) .. "|r"
    end
    row.What:SetText(what)
    -- (with "all raids" its raid's icon in front)
    local allRaids = v.Head.PickedRaid().key == "all"
    row.Item:SetText((allRaids and ns.LootTables.IconText(e.d or ns.LootTables.Where(e.i) or "", 14) or "")
      .. (e.link or ns.GameSR.Link(e.i)))
  end)
  v.List:Place(4, -46, -4, 4)
  v.Empty = W.Text(pane, "GameFontDisableSmall", L.LW_LOG_EMPTY)
  v.Empty:SetPoint("TOPLEFT", 12, -54)

  function v:Refresh()
    local r = self.Head:Refresh()
    local raid = self.Head.PickedRaid()
    local filter = (self.Search:GetText() or ""):lower()
    self.Kind:SetText(self.KindText())
    local kind = self.kind
    local function Take(e, raidKey, text)
      if raid.key ~= "all" and raidKey ~= raid.key then return false end
      if not TypeMatches(e.i, sel.type) then return false end
      return filter == "" or text:lower():find(filter, 1, true) ~= nil
    end
    local list = {}
    -- the roster's wishes and priorities
    for _, e in ipairs((r and kind ~= "won") and LW.Log(r.k) or {}) do
      local wanted = kind == "all" or (kind == "prio") == (e.a == "prio")
      if wanted and Take(e, e.d or ns.LootTables.Where(e.i), tostring(e.by) .. " " .. Name(e.i)) then
        list[#list + 1] = e
      end
    end
    -- the items given (the ledger's loot; every raid, not only those with a loot list)
    if kind == "all" or kind == "won" then
      for _, h in ipairs(ns.GameLC.History(LW.LOG_DAYS)) do
        local id = ns.GameSR.ItemID(h.link)
        if id then
          local e = { a = "won", ts = h.ts, by = h.name, i = id, link = h.link, reason = h.reason or "", how = h.how,
            k = "won" .. h.ts .. tostring(h.name) }
          if Take(e, ns.LootTables.Where(id), tostring(h.name) .. " " .. Name(id) .. " " .. e.reason) then
            list[#list + 1] = e
          end
        end
      end
    end
    table.sort(list, function(a, b)
      if a.ts ~= b.ts then return a.ts > b.ts end
      return a.k > b.k
    end)
    self.List:SetItems(list)
    self.Empty:SetShown(#list == 0)
    self.Head.State:SetText(r and LockText(r.k) or Gray(L.LW_LOG_STATE:format(#list)))
  end
  v.frame = frame
  return v
end

-- for the tab ---------------------------------------------------------------------------------------------

-- the three views into body; view: the tab's (view:Refresh redraws)
function LWU.Build(body, view)
  return { wishes = BuildWishes(body, view), lists = BuildLists(body, view), log = BuildLog(body, view),
    rosters = BuildRosters(body, view) }
end

-- The line of the loot master's window for an item: its priority and who of the group wishes for it
-- (inGroup(name): whether they are here), "" when there is none
function LWU.Tag(link, inGroup)
  local LW = ns.GameLW
  if not LW then return "" end
  local id = ns.GameSR.ItemID(link)
  if not id then return "" end
  local r = LW.Roster(LW.RaidRoster())
  local L = ns.L
  local parts = {}
  -- who of the group has it on the general wish list (Game/WishList.lua), not got yet
  local function General()
    local names = {}
    for _, w in ipairs(ns.GameWishList and ns.GameWishList.Wishers(id) or {}) do
      if not w.got and (not inGroup or inGroup(w.name)) then names[#names + 1] = Colored(w.name) .. Gray(" #" .. w.rank) end
      if #names >= 4 then break end
    end
    if #names > 0 then parts[#parts + 1] = "|cff7fbfff" .. L.WL_LIST .. "|r " .. table.concat(names, ", ") end
  end
  if not r then
    General()
    return table.concat(parts, "  ")
  end
  local p = LW.Prio(r.k, id)
  if p then
    local classes = {}
    for i, e in ipairs(p.l) do
      if i > 3 then classes[#classes + 1] = "…" break end
      classes[#classes + 1] = LW.ClassText(e[1], e[2], true, true)
    end
    parts[#parts + 1] = Gold(L.LW_PRIO) .. " " .. table.concat(classes, " > ")
  end
  local wished = {}
  for _, w in ipairs(LW.Wishers(r.k, id)) do
    if not inGroup or inGroup(w.name) then wished[#wished + 1] = Colored(w.name) .. Gray(" #" .. w.rank) end
    if #wished >= 4 then break end
  end
  if #wished > 0 then parts[#parts + 1] = Gold(L.LW_WISHES) .. " " .. table.concat(wished, ", ") end
  if #wished == 0 then General() end
  return table.concat(parts, "  ")
end

-- the helpers the general wish list (UI/WishList.lua) shares
LWU.H = { ArtButton = ArtButton, Sortable = Sortable, RowButtons = RowButtons, ShowButtons = ShowButtons, Pane = Pane,
  ItemTip = ItemTip, Icon = Icon, Name = Name, Colored = Colored, Gray = Gray, Gold = Gold, Move = Move,
  RowUnderMouse = RowUnderMouse, Dragging = function() return drag end,
  -- the loot lists: their rows (boss headings, items; by the type filter, shared with the tab), the type menu,
  -- the Forever Leveling gains
  LootRows = LootRows, TypeMenu = TypeMenu, TypeText = TypeText, SetType = function(filter) sel.type = filter end,
  SpecLines = SpecLines, GainText = GainText, GAIN_COLS = GAIN_COLS, GAIN_W = GAIN_W,
  SetDrag = function(d) drag = d end }
