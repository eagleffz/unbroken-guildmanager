-- Keys and attunements of every character: raid attunements (quests done) and dungeon keys (items).
-- Each character reads its own and tells the guild; the tab UI/TabAttunes.lua shows them all.
--   guild.dkp.attunes = { [charKey] = { a = "mc,ony,scholo", ts, by } }, kept on a DKP wipe
--   DSUM carries at = { t, n }; DATT { l = { {k, a, ts, by}, ... } }
-- Taken from the character itself only (by = that character). What was read once stays: a key put in the
-- bank, which the game does not always count, must not go missing (a destroyed key stays as well).
-- Quest and item ids from the game's 1.12 data (not taken from other addons); Barrow Deeps from Wowhead.
local _, ns = ...

local A = {}
ns.GameAttunes = A

local BATCH = 15

-- kind "att": attunement, "quest": a quest handed in, "key": a key item. q: quests (any one counts), it:
-- items (any one counts),
-- icon: a texture, else the first item's icon
A.LIST = {
  { id = "mc", kind = "att", q = { 7848 }, icon = "Interface\\Icons\\Spell_Fire_Incinerate" },
  { id = "ony", kind = "att", q = { 6502, 6602 }, it = { 16309 } },
  { id = "bwl", kind = "att", q = { 7761 }, icon = "Interface\\Icons\\INV_Misc_Head_Dragon_Black" },
  { id = "naxx", kind = "att", q = { 9121, 9122, 9123 }, icon = "Interface\\Icons\\Spell_Shadow_RaiseDead" },
  { id = "bdowl", kind = "quest", q = { 97267 }, icon = "Interface\\Icons\\INV_Jewelcrafting_AzureOwl" },
  { id = "barrow", kind = "key", q = { 96266 }, it = { 277136 } },
  { id = "ubrs", kind = "key", q = { 4743 }, it = { 12344 } },
  { id = "quint", kind = "key", it = { 17333, 22754 } },
  { id = "scholo", kind = "key", it = { 13704 } },
  { id = "strat", kind = "key", it = { 12382 } },
  { id = "brd", kind = "key", it = { 11000 } },
  { id = "dm", kind = "key", it = { 18249 } },
  { id = "zf", kind = "key", it = { 9240 } },
  { id = "sm", kind = "key", it = { 7146 } },
  { id = "gnomer", kind = "key", it = { 6893 } },
}
-- The parts of a key that has a way to it, no columns of their own: the Seal of Ascension (UBRS) needs the
-- Unadorned Seal and the three generals' gemstones of Lower Blackrock Spire, handed to Vaelan in quest 4742
-- (done: all of them count). Items 12219, 12335 (Smolderthorn), 12336 (Spirestone), 12337 (Bloodaxe).
-- The Brooch of the Wardens (the locked last part of Barrow Deeps): a shard from each of the first five
-- bosses, combined to the Corrupted Gemstone (277154; having it counts as all five), handed in with quest
-- 96265; then quest 96266 makes the brooch. The owl statuette: carried, not handed in yet.
A.PARTS = {
  bdowl = {
    { id = "bdowl_item", it = { 275985 } },
  },
  barrow = {
    { id = "bd_chill", q = { 96265 }, it = { 277172, 277154 } },
    { id = "bd_dread", q = { 96265 }, it = { 277174, 277154 } },
    { id = "bd_tangle", q = { 96265 }, it = { 277175, 277154 } },
    { id = "bd_sorrow", q = { 96265 }, it = { 277178, 277154 } },
    { id = "bd_ameth", q = { 96265 }, it = { 277179, 277154 } },
    { id = "bd_gem", q = { 96265 }, iconItem = 277154 }, -- (handed in: the quest only)
  },
  ubrs = {
    { id = "ubrs_seal", q = { 4742 }, it = { 12219 } },
    { id = "ubrs_smolder", q = { 4742 }, it = { 12335 } },
    { id = "ubrs_spire", q = { 4742 }, it = { 12336 } },
    { id = "ubrs_bloodaxe", q = { 4742 }, it = { 12337 } },
  },
}
-- every entry, the columns first, then the parts
A.ALL = {}
for _, e in ipairs(A.LIST) do A.ALL[#A.ALL + 1] = e end
for _, e in ipairs(A.LIST) do
  for _, part in ipairs(A.PARTS[e.id] or {}) do A.ALL[#A.ALL + 1] = part end
end
local KNOWN = {}
for _, e in ipairs(A.ALL) do KNOWN[e.id] = e end
A.KNOWN = KNOWN

-- A part's name: the item's name in the client's language, else UnbrokenGM's own
function A.PartName(part)
  local id = part.it and part.it[1]
  local get = (C_Item and C_Item.GetItemNameByID) or nil
  local name = id and get and ns.Try(get, id)
  if type(name) == "string" and name ~= "" and not ns.IsSecret(name) then return name end
  return ns.L["AT_" .. part.id] or part.id
end

-- What of key id's parts a set holds: have, of, the missing parts; nil when the key has no parts
function A.Parts(set, id)
  local parts = A.PARTS[id]
  if not parts then return nil end
  local have, missing = 0, {}
  for _, part in ipairs(parts) do
    if set and set[part.id] then have = have + 1 else missing[#missing + 1] = part end
  end
  return have, #parts, missing
end

function A.Name(id) return ns.L["AT_" .. id] or id end

function A.Icon(e)
  if e.icon then return e.icon end
  local id = e.it and e.it[1]
  local get = (C_Item and C_Item.GetItemIconByID) or rawget(_G, "GetItemIcon")
  return id and get and ns.Try(get, id) or "Interface\\Icons\\INV_Misc_Key_03"
end

local function Store(data)
  if not data then return nil end
  if type(data.attunes) ~= "table" then data.attunes = {} end
  return data.attunes
end

local function All() return Store(ns.GameDKP.Data()) or {} end

-- "mc,ony" -> { mc = true, ony = true } (unknown ids left out)
local function Parse(text)
  local set = {}
  if type(text) ~= "string" then return set end
  for id in text:gmatch("[^,]+") do
    if KNOWN[id] then set[id] = true end
  end
  return set
end

local function Join(set)
  local list = {}
  for _, e in ipairs(A.ALL) do
    if set[e.id] then list[#list + 1] = e.id end
  end
  return table.concat(list, ",")
end

-- What a character has: { [id] = true }, nil when nothing is known of it (no UnbrokenGM reading)
function A.Of(name)
  local rec = name and All()[ns.Names.Key(name)]
  if not rec then return nil end
  return Parse(rec.a), rec
end

-- reading the own character --------------------------------------------------------------------------

local function QuestDone(id)
  local done = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or rawget(_G, "IsQuestFlaggedCompleted")
  return done and ns.Try(done, id) == true
end

local function HasItem(id)
  local count = ns.Try((C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount"), id, true)
  return type(count) == "number" and count > 0
end

function A.ReadOwnSet()
  local set = {}
  for _, e in ipairs(A.ALL) do
    for _, q in ipairs(e.q or {}) do if QuestDone(q) then set[e.id] = true end end
    for _, it in ipairs(e.it or {}) do if HasItem(it) then set[e.id] = true end end
  end
  return set
end

local function Send(list) ns.GameDKP.Send("DATT", { l = list }, "GUILD") end

-- Reads the own character; stores and shares it when something new came (what was known stays)
function A.ReadOwn()
  if not IsInGuild() or (ns.Anon and ns.Anon.on) then return end
  local all = Store(ns.GameDKP.RealData())
  if not all then return end
  local me = ns.PlayerName()
  if not me then return end
  local key = ns.Names.Key(me)
  local old = all[key]
  local set = A.ReadOwnSet()
  for id in pairs(old and Parse(old.a) or {}) do set[id] = true end
  local text = Join(set)
  if old and old.a == text then return end
  if not old and text == "" then
    -- nothing to tell yet, but the guild sees this character reads (an empty record)
    text = ""
  end
  local rec = { a = text, by = me, ts = math.max(ns.Now(), (old and old.ts or 0) + 1) }
  all[key] = rec
  ns.Fire("ATTUNES")
  Send({ { k = key, a = rec.a, ts = rec.ts, by = rec.by } })
end

local pending
local function Later(delay)
  if pending then return end
  pending = true
  C_Timer.After(delay or 5, function()
    pending = nil
    if InCombatLockdown() then Later(10) return end
    ns.SafeCall(A.ReadOwn)
  end)
end

local frame = ns.CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_TURNED_IN", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED" }) do
  frame:RegisterEvent(event)
end
frame:SetScript("OnEvent", function(_, event)
  Later(event == "PLAYER_ENTERING_WORLD" and 15 or 5)
end)

-- sync ------------------------------------------------------------------------------------------------

local function Validate(raw, now)
  if type(raw) ~= "table" or type(raw.k) ~= "string" or raw.k == "" or #raw.k > 60 then return nil end
  if type(raw.ts) ~= "number" or raw.ts <= 0 or raw.ts ~= math.floor(raw.ts) or raw.ts > now + 86400 then return nil end
  if type(raw.by) ~= "string" or raw.by == "" or #raw.by > 60 then return nil end
  if type(raw.a) ~= "string" or #raw.a > 400 then return nil end
  return raw.k, { a = Join(Parse(raw.a)), ts = raw.ts, by = raw.by }
end

local function Newer(a, b)
  if not b then return true end
  if a.ts ~= b.ts then return a.ts > b.ts end
  -- the same reading passed on by an older version lacks the ids it does not know: the fuller one wins
  if a.by == b.by then return #a.a > #(b.a or "") end
  return a.by > b.by
end

local function MaySet(author, charKey)
  return ns.GameDKP.demo or ns.Names.Key(author) == charKey
end

local function Digest(all)
  local t, n = 0, 0
  for _, rec in pairs(all or {}) do
    if type(rec) == "table" and type(rec.ts) == "number" then
      n = n + 1
      if rec.ts > t then t = rec.ts end
    end
  end
  return t, n
end

local lastOffer = -math.huge

table.insert(ns.GameDKP.summaryParts, function(summary, data)
  local t, n = Digest(Store(data))
  summary.at = { t = t, n = n }
end)

table.insert(ns.GameDKP.summaryReaders, function(d, _, data)
  local mt, mn = Digest(Store(data))
  local theirs = type(d.at) == "table" and d.at or {}
  local tt, tn = tonumber(theirs.t) or 0, tonumber(theirs.n) or 0
  if mt == tt and mn == tn then return end
  if tt > mt or (tt == mt and tn > mn) then
    C_Timer.After(math.random(2, 6), function() ns.GameDKP.SendSummary() end)
    return
  end
  if GetTime() - lastOffer < 20 then return end
  lastOffer = GetTime()
  C_Timer.After(1 + math.random() * 4, function()
    local now = Store(ns.GameDKP.RealData())
    if not now then return end
    local batch = {}
    for key, rec in pairs(now) do
      if type(rec) == "table" and (rec.ts > tt or mt == tt) then
        batch[#batch + 1] = { k = key, a = rec.a, ts = rec.ts, by = rec.by }
        if #batch == BATCH then
          Send(batch)
          batch = {}
        end
      end
    end
    if #batch > 0 then Send(batch) end
  end)
end)

ns.GameDKP.SYNC.DATT = function(d)
  local all = Store(ns.GameDKP.RealData())
  if not all or type(d.l) ~= "table" then return end
  local taken = false
  for i, raw in ipairs(d.l) do
    if i > 50 then break end
    local key, rec = Validate(raw, ns.Now())
    if key and Newer(rec, all[key]) and MaySet(rec.by, key) then
      all[key] = rec
      taken = true
    end
  end
  if taken and not ns.GameDKP.demo then ns.Fire("ATTUNES") end
end
