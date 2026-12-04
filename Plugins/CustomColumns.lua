-- The officers' own columns of the member list (Game/CustomFields.lua): four text fields of up to 256
-- characters per member, named by the officers (Management tab), filled by them (right-click a member,
-- "Edit <column>"). Each column shows to the officers, and to every player once the officers make it
-- public. Built on the member column API of Core/API.lua; title and visibility follow the guild's data.
local _, ns = ...

local API = UnbrokenGMAPI
if type(API) ~= "table" or type(API.RegisterMemberColumn) ~= "function" then return end

local L = ns.L
local F = ns.GameFields
local W = ns.Widgets
local UI = ns.UI

local entries = {}

local function TitleOf(i) return F.Title(i) or L.FIELD_N:format(i) end

for i = 1, F.COUNT do
  local key = API.RegisterMemberColumn("CustomColumns", {
    key = "field" .. i,
    title = L.FIELD_N:format(i),
    width = 110,
    optional = false,
    tip = L.FIELD_TIP,
    text = function(m)
      if not F.Visible(i) then return "" end
      return F.Value(m.name, i) or ""
    end,
    sort = function(m)
      local v = F.Visible(i) and F.Value(m.name, i)
      return v and v:lower() or "\255"
    end,
  })
  for _, entry in ipairs(ns.memberColumns) do
    if entry.key == key then
      entries[i] = entry
      -- (UI/TabMembers.lua: a column whose visible() is false does not show at all)
      entry.visible = function() return F.Visible(i) end
      -- (and its heading the name the officers gave it, asked each time the list draws)
      entry.titleFn = function() return TitleOf(i) end
    end
  end
end


-- the edit box --------------------------------------------------------------------------------------------

local box
local function Box()
  if box then return box end
  box = ns.Pad.Popup(W.Box(UIParent, 0.06, 0.95))
  box:SetFrameStrata("DIALOG")
  box:SetSize(460, 120)
  box:SetPoint("CENTER", 0, 140)
  box:EnableMouse(true)
  box.Title = W.Text(box, "GameFontNormal")
  box.Title:SetPoint("TOPLEFT", 14, -12)
  box.Title:SetPoint("RIGHT", -14, 0)
  box.Title:SetJustifyH("LEFT")
  box.Edit = W.EditBox(box, 420)
  box.Edit:SetMaxLetters(F.VALUE_MAX)
  box.Edit:SetPoint("TOPLEFT", 18, -38)
  box.Count = W.Text(box, "GameFontDisableSmall")
  box.Count:SetPoint("TOPRIGHT", box.Edit, "BOTTOMRIGHT", 0, -4)
  box.Edit:HookScript("OnTextChanged", function(self)
    box.Count:SetText(#(self:GetText() or "") .. " / " .. F.VALUE_MAX)
  end)
  local function Save()
    local ok, why = box.save(box.Edit:GetText() or "")
    if ok then box:Hide() else ns.Print(L["TWINK_ERR_" .. tostring(why):upper()] or tostring(why)) end
  end
  box.Edit:SetScript("OnEnterPressed", Save)
  box.Edit:SetScript("OnEscapePressed", function() box:Hide() end)
  box.Save = W.Button(box, L.DKP_SAVE, Save, 100, { small = true })
  box.Save:SetPoint("BOTTOMRIGHT", box, "BOTTOM", -4, 12)
  box.Cancel = W.Button(box, L.CANCEL, function() box:Hide() end, 100, { small = true })
  box.Cancel:SetPoint("BOTTOMLEFT", box, "BOTTOM", 4, 12)
  box.Clear = W.Button(box, L.PROFILE_DISCORD_CLEAR, function() box.Edit:SetText("") end, 80, { small = true })
  box.Clear:SetPoint("BOTTOMLEFT", 12, 12)
  box:HookScript("OnHide", function() box.Edit:ClearFocus() end)
  _G.UnbrokenGMFieldBox = box
  tinsert(UISpecialFrames, "UnbrokenGMFieldBox")
  return box
end

-- Opens the edit box for member name's value in column i
function UI.EditField(name, i)
  if not F.MayEdit() then return end
  local b = Box()
  b.Title:SetText(L.FIELD_EDIT_TITLE:format(TitleOf(i), name))
  b.save = function(text) return F.SetValue(name, i, text) end
  b:Show()
  b:Raise()
  b.Edit:SetText(F.Value(name, i) or "")
  b.Edit:SetFocus()
  b.Edit:HighlightText()
end

-- The menu entries for officers: one per column ("Edit <name>"), the value shortened behind it
function UI.FieldMenuItems(name)
  local items = {}
  if not F.MayEdit() then return items end
  for i = 1, F.COUNT do
    local v = F.Value(name, i)
    local shown = v and ("  |cffaaaaaa" .. (#v > 24 and (F.Clean(v, 22) .. "...") or v) .. "|r") or ""
    items[#items + 1] = { text = L.FIELD_EDIT:format(TitleOf(i)) .. shown, onClick = function() UI.EditField(name, i) end }
  end
  return items
end

UI.FieldTitle = TitleOf
