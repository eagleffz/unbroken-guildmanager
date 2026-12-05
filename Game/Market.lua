-- The guild marketplace, after the one of our plugin GuildOS Unbroken (github.com/eagleffz/guildos_unbroken):
-- "Offering" and "Looking for", each an item (shift-clicked, dragged or typed) or a service ("portal to
-- Darnassus", "+5 stamina on chest"). The guild sees it on the dashboard and answers with one click:
-- "Want it" on an offer, "Have it" on a request. Kept in the guild's DKP data (a DKP wipe leaves it):
--   data.market = { [id] = { by, it = item id or nil (a service), txt = item name or service, n = quantity,
--                            pr = price as typed or nil, note or nil, st = "open" | "done" | "gone",
--                            c = created, u = last change, rev } }               only `by` changes one
--     id: "<by key>-<created>-<rand>", "...-s" for a request ("Looking for")
--   data.marketWants = { [offer id .. "#" .. who key] = { o = offer id, who, st = "in" | "out", u, rev } }
--                                                                                 only `who` changes one
-- Shared on the DKP channel (Game/DKP.lua): DSUM carries mk = { t, n }; DMKT { o = { offers }, w = { wants } }.
-- The newest version (rev, then u) wins. An entry runs a week after its last change, then goes.
local _, ns = ...

local M = {}
ns.GameMarket = M

M.KEEP = 7 * 86400      -- an entry runs a week after its last change ("Still there" renews it)
M.KEEP_GONE = 86400     -- a done or taken down entry stays a day (the change has to travel)
M.TEXT_MAX, M.PRICE_MAX, M.NOTE_MAX = 100, 30, 150
local BATCH = 4

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")

local function Stores(data)
  if not data then return nil end
  if type(data.market) ~= "table" then data.market = {} end
  if type(data.marketWants) ~= "table" then data.marketWants = {} end
  return data.market, data.marketWants
end
local function Offers() return (Stores(ns.GameDKP.Data())) or {} end
local function Wants() local _, w = Stores(ns.GameDKP.Data()); return w or {} end

local function Clean(text, max)
  if type(text) ~= "string" then return nil end
  text = text:gsub("|H.-|h%[(.-)%]|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  text = text:gsub("[|%c]", " "):match("^%s*(.-)%s*$"):sub(1, max)
  return text ~= "" and text or nil
end

-- a request ("Looking for") rather than an offer
function M.IsSeek(o) return type(o.id) == "string" and o.id:sub(-2) == "-s" end
function M.Live(o) return o.st == "open" and ns.Now() - (o.u or 0) <= M.KEEP end
function M.Mine(o) return ns.Names.Same(o.by, ns.PlayerName()) end

-- known services -------------------------------------------------------------------------------------
-- Services the marketplace knows: they get an icon, come up in the suggestions (by any of their names),
-- read in each player's own language, and whoever can do one hears of a request for it. A service
-- travels as its text, so an entry is recognized by any of its names.
M.SERVICES = {
  { key = "lockpick", class = "ROGUE", icon = "Interface\\Icons\\Spell_Nature_MoonKey",
    names = { "Lockpicking", "Schlossknacken", "Pick Lock", "Schloss knacken", "Lockbox", "Lockboxes",
              "Schließkassette", "Schließkassetten", "Open lockboxes", "Schließkassetten öffnen" },
    skill = { "Lockpicking", "Schlossknacken" } },
}
for _, s in ipairs(M.SERVICES) do
  s.lower = {}
  for i, n in ipairs(s.names) do s.lower[i] = n:lower() end
end

function M.ServiceName(s) return ns.L["MK_SVC_" .. s.key] end

-- the known service an entry's text means, or nil
function M.ServiceOf(text)
  text = (type(text) == "string" and text or ""):match("^%s*(.-)%s*$"):lower()
  if text == "" then return nil end
  for _, s in ipairs(M.SERVICES) do
    if text == M.ServiceName(s):lower() then return s end
    for _, n in ipairs(s.lower) do if text == n then return s end end
  end
end

-- services for the typed text (any of their names holds it): { {svc, name, icon}, ... }
function M.SuggestServices(text)
  text = (text or ""):match("^%s*(.-)%s*$"):lower()
  local out = {}
  if #text < 3 then return out end
  for _, s in ipairs(M.SERVICES) do
    local hit = M.ServiceName(s):lower():find(text, 1, true)
    for _, n in ipairs(s.lower) do hit = hit or n:find(text, 1, true) end
    if hit then out[#out + 1] = { svc = s, name = M.ServiceName(s), icon = s.icon } end
  end
  return out
end

-- whether the player's character can do a service (by class)
function M.CanDo(s)
  local _, class = UnitClass("player")
  return not s.class or class == s.class
end

-- guild members who can do a service, online first
function M.ServicePeople(s)
  local out = {}
  for _, m in ipairs(ns.Roster.Members()) do
    if not s.class or m.classFile == s.class then out[#out + 1] = m end
  end
  table.sort(out, function(a, b)
    if (a.online and true or false) ~= (b.online and true or false) then return a.online and true or false end
    return a.name < b.name
  end)
  return out
end

-- a request of someone else for a service the player can do
function M.SeekForMe(o)
  if not M.IsSeek(o) or o.it or M.Mine(o) then return false end
  local s = M.ServiceOf(o.txt)
  return s ~= nil and M.CanDo(s)
end

-- what concerns the player: a request for something they carry or can do (not answered yet)
function M.ForMe(o)
  if not M.IsSeek(o) or M.Mine(o) or select(2, M.Answers(o)) then return false end
  return M.Have(o) > 0 or M.SeekForMe(o)
end

-- "3x [Mithril Bar]" or the service in light blue
function M.Label(o)
  if o.it then
    local _, link = GetItemInfo(o.it)
    return ((o.n or 1) > 1 and ((o.n) .. "x ") or "") .. (link or ("|cffffffff[" .. o.txt .. "]|r"))
  end
  local s = M.ServiceOf(o.txt)
  return "|cff80c0ff[" .. (s and M.ServiceName(s) or o.txt) .. "]|r"
end
function M.Link(o)
  if not o.it then return nil end
  local _, link = GetItemInfo(o.it)
  return link or ("item:" .. o.it)
end
function M.Icon(o)
  local GetIcon = (C_Item and C_Item.GetItemIconByID) or rawget(_G, "GetItemIcon")
  if o.it and GetIcon then return GetIcon(o.it) or "Interface\\Icons\\INV_Misc_QuestionMark" end
  local s = o.txt and M.ServiceOf(o.txt)
  return s and s.icon or "Interface\\Icons\\INV_Misc_Note_05"
end

-- how many of a request's item the player carries (bags and bank)
function M.Have(o)
  if not o.it then return 0 end
  local count = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
  if not count then return 0 end
  local ok, n = pcall(count, o.it, true)
  return ok and tonumber(n) or 0
end

-- who answered an entry (want it / have it), sorted, and whether the player did
function M.Answers(o)
  local out, mine = {}, false
  local me = ns.Names.Key(ns.PlayerName())
  for _, w in pairs(Wants()) do
    if type(w) == "table" and w.o == o.id and w.st == "in" then
      out[#out + 1] = w.who
      if ns.Names.Key(w.who) == me then mine = true end
    end
  end
  table.sort(out)
  return out, mine
end

-- The running entries: kind "offer", "seek" or nil (both); mineOnly: the player's own or answered.
-- Newest first: { o, ... }
function M.List(kind, mineOnly)
  local list = {}
  for _, o in pairs(Offers()) do
    if type(o) == "table" and M.Live(o) then
      local seek = M.IsSeek(o)
      if not kind or (kind == "seek") == seek then
        if not mineOnly or M.Mine(o) or select(2, M.Answers(o)) then list[#list + 1] = o end
      end
    end
  end
  table.sort(list, function(a, b)
    if (a.c or 0) ~= (b.c or 0) then return (a.c or 0) > (b.c or 0) end
    return a.id > b.id
  end)
  return list
end

-- drops what ran out
local function Prune(offers, wants)
  local now = ns.Now()
  for id, o in pairs(offers) do
    if type(o) ~= "table" then
      offers[id] = nil
    elseif o.st ~= "open" then
      if now - (o.u or 0) > M.KEEP_GONE then offers[id] = nil end
    elseif now - (o.u or 0) > M.KEEP + M.KEEP_GONE then
      offers[id] = nil
    end
  end
  for id, w in pairs(wants) do
    if type(w) ~= "table" or not offers[w.o] then wants[id] = nil end
  end
end

-- wire forms ------------------------------------------------------------------------------------------

local function WireOffer(id, o)
  return { k = id, by = o.by, it = o.it, t = o.txt, n = o.n, pr = o.pr, no = o.note, st = o.st, c = o.c, u = o.u, r = o.rev }
end
local function WireWant(id, w) return { k = id, o = w.o, who = w.who, st = w.st, u = w.u, r = w.rev } end

local function SendChanges(offers, wants)
  local o, w, n = {}, {}, 0
  local function Flush()
    if n == 0 then return end
    ns.GameDKP.Send("DMKT", { o = o, w = w }, "GUILD")
    o, w, n = {}, {}, 0
  end
  for _, rec in ipairs(offers or {}) do
    o[#o + 1] = rec
    n = n + 1
    if n >= BATCH then Flush() end
  end
  for _, rec in ipairs(wants or {}) do
    w[#w + 1] = rec
    n = n + 1
    if n >= BATCH * 2 then Flush() end
  end
  Flush()
end

local function Stamp(rec)
  rec.rev = (rec.rev or 0) + 1
  rec.u = math.max(ns.Now(), (rec.u or 0) + 1)
end

-- actions ---------------------------------------------------------------------------------------------

-- A new entry: text an item link, an item name or a service; itemID an item taken by drag or shift-click;
-- seek: "Looking for" instead of "Offering". Returns the entry, or nil and why ("empty", "guild").
function M.Create(text, n, price, note, itemID, seek)
  local offers, wants = Stores(ns.GameDKP.Data())
  if not offers then return nil, "guild" end
  text = type(text) == "string" and text or ""
  local it = itemID or tonumber(text:match("item:(%d+)"))
  local name = text:match("|h%[(.-)%]|h")
  if it and not name then name = GetItemInfo(it) end
  if not it and text ~= "" and not M.ServiceOf(text) then
    -- a typed name of an item (the suggestions' names, or one the client knows)
    local id = ns.MarketItems and ns.MarketItems.Exact(text)
    if id then it, name = id, GetItemInfo(id) or text end
  end
  name = Clean(name or text, M.TEXT_MAX)
  if not name then return nil, "empty" end
  local now, me = ns.Now(), ns.PlayerName()
  local o = {
    by = me, it = it, txt = name, n = it and math.max(1, math.min(1000, math.floor(tonumber(n) or 1))) or 1,
    pr = Clean(price, M.PRICE_MAX), note = Clean(note, M.NOTE_MAX), st = "open", c = now, u = now, rev = 1,
  }
  o.id = ns.Names.Key(me) .. "-" .. now .. "-" .. math.random(1000, 9999) .. (seek and "-s" or "")
  offers[o.id] = o
  Prune(offers, wants)
  ns.Fire("MARKET")
  SendChanges({ WireOffer(o.id, o) })
  return o
end

local function Edit(o, st)
  if not M.Mine(o) then return false, "rights" end
  local offers = Stores(ns.GameDKP.Data())
  if not offers or offers[o.id] ~= o then return false end
  if st then o.st = st end
  Stamp(o)
  ns.Fire("MARKET")
  SendChanges({ WireOffer(o.id, o) })
  return true
end
function M.Done(o) return Edit(o, "done") end     -- sold / got it
function M.Remove(o) return Edit(o, "gone") end
function M.Renew(o) return Edit(o, nil) end       -- still there: another week

-- the player's answer: on = wants it (an offer) / has it (a request)
function M.Answer(o, on)
  local _, wants = Stores(ns.GameDKP.Data())
  if not wants or M.Mine(o) then return false end
  if on and not M.Live(o) then return false end
  local me = ns.PlayerName()
  local id = o.id .. "#" .. ns.Names.Key(me)
  local w = wants[id] or { o = o.id, who = me, rev = 0 }
  wants[id] = w
  w.st = on and "in" or "out"
  Stamp(w)
  ns.Fire("MARKET")
  SendChanges(nil, { WireWant(id, w) })
  return true
end

-- the player's own entries that run out within a day (for a hint to renew)
function M.Expiring()
  local out = {}
  for _, o in ipairs(M.List()) do
    if M.Mine(o) and ns.Now() - (o.u or 0) > M.KEEP - 86400 then out[#out + 1] = o end
  end
  return out
end

-- sync ------------------------------------------------------------------------------------------------

local function Int(v) return type(v) == "number" and v == math.floor(v) and v >= 0 end
local function Name(v) return type(v) == "string" and v ~= "" and #v <= 60 and not v:find("|", 1, true) end

local function ReadOffer(raw, now)
  if type(raw) ~= "table" or type(raw.k) ~= "string" or #raw.k > 90 then return nil end
  if not raw.k:match("^.+%-%d+%-%d+%-?s?$") then return nil end
  if not Name(raw.by) or not Int(raw.c) or not Int(raw.u) or not Int(raw.r) or raw.u > now + 86400 then return nil end
  if raw.st ~= "open" and raw.st ~= "done" and raw.st ~= "gone" then return nil end
  if raw.it ~= nil and not (Int(raw.it) and raw.it > 0) then return nil end
  local txt = Clean(raw.t, M.TEXT_MAX)
  if not txt then return nil end
  -- the id is the author's: one can not put up entries in another's name
  if not raw.k:find(ns.Names.Key(raw.by), 1, true) then return nil end
  return raw.k, { id = raw.k, by = raw.by, it = raw.it, txt = txt, n = math.max(1, math.min(1000, tonumber(raw.n) or 1)),
    pr = Clean(raw.pr, M.PRICE_MAX), note = Clean(raw.no, M.NOTE_MAX), st = raw.st, c = raw.c, u = raw.u, rev = raw.r }
end

local function ReadWant(raw, now)
  if type(raw) ~= "table" or type(raw.k) ~= "string" or type(raw.o) ~= "string" or #raw.k > 160 then return nil end
  if not Name(raw.who) or not Int(raw.u) or not Int(raw.r) or raw.u > now + 86400 then return nil end
  if raw.st ~= "in" and raw.st ~= "out" then return nil end
  if raw.k ~= raw.o .. "#" .. ns.Names.Key(raw.who) then return nil end
  return raw.k, { o = raw.o, who = raw.who, st = raw.st, u = raw.u, rev = raw.r }
end

local function Newer(a, b)
  if not b then return true end
  if (a.rev or 0) ~= (b.rev or 0) then return (a.rev or 0) > (b.rev or 0) end
  return (a.u or 0) > (b.u or 0)
end

local function Digest(data)
  local offers, wants = Stores(data)
  local t, n = 0, 0
  for _, list in ipairs({ offers or {}, wants or {} }) do
    for _, rec in pairs(list) do
      if type(rec) == "table" and type(rec.u) == "number" then
        n = n + (rec.rev or 1)
        if rec.u > t then t = rec.u end
      end
    end
  end
  return t, n
end

local lastOffer = -math.huge

table.insert(ns.GameDKP.summaryParts, function(summary, data)
  local t, n = Digest(data)
  summary.mk = { t = t, n = n }
end)

table.insert(ns.GameDKP.summaryReaders, function(d, _, data)
  local mt, mn = Digest(data)
  local theirs = type(d.mk) == "table" and d.mk or {}
  local tt, tn = tonumber(theirs.t) or 0, tonumber(theirs.n) or 0
  if mt == tt and mn == tn then return end
  if tt > mt or (tt == mt and tn > mn) then
    C_Timer.After(math.random(2, 6), function() ns.GameDKP.SendSummary() end)
    return
  end
  if GetTime() - lastOffer < 20 then return end
  lastOffer = GetTime()
  C_Timer.After(1 + math.random() * 4, function()
    local offers, wants = Stores(ns.GameDKP.RealData())
    if not offers then return end
    Prune(offers, wants)
    local o, w = {}, {}
    for id, rec in pairs(offers) do
      if rec.u > tt or mt == tt then o[#o + 1] = WireOffer(id, rec) end
    end
    for id, rec in pairs(wants) do
      if rec.u > tt or mt == tt then w[#w + 1] = WireWant(id, rec) end
    end
    SendChanges(o, w)
  end)
end)

ns.GameDKP.SYNC.DMKT = function(d)
  local offers, wants = Stores(ns.GameDKP.RealData())
  if not offers or type(d) ~= "table" then return end
  local now, me = ns.Now(), ns.PlayerName()
  local taken, fresh, answered = false, nil, nil
  for i, raw in ipairs(type(d.o) == "table" and d.o or {}) do
    if i > 20 then break end
    local id, rec = ReadOffer(raw, now)
    if id and Newer(rec, offers[id]) then
      if not offers[id] and rec.st == "open" then fresh = rec end
      offers[id] = rec
      taken = true
    end
  end
  for i, raw in ipairs(type(d.w) == "table" and d.w or {}) do
    if i > 40 then break end
    local id, rec = ReadWant(raw, now)
    if id and offers[rec.o] and Newer(rec, wants[id]) then
      local was = wants[id] and wants[id].st == "in"
      if rec.st == "in" and not was and ns.Names.Same(offers[rec.o].by, me) then answered = rec end
      wants[id] = rec
      taken = true
    end
  end
  if not taken then return end
  Prune(offers, wants)
  if ns.GameDKP.demo then return end
  ns.Fire("MARKET")
  local L = ns.L
  -- news in the chat, not for old ones caught up on later
  if fresh and now - fresh.c < 600 and not ns.Names.Same(fresh.by, me) then
    local seek = M.IsSeek(fresh)
    local have = seek and M.Have(fresh) or 0
    local can = M.SeekForMe(fresh)
    -- requests follow the "Looking for" half's switch, offers their own; one that concerns the player always
    local notify
    if seek then notify = ns.Settings().orderNotifyAll == true else notify = ns.Settings().marketNotify ~= false end
    if notify or have > 0 or can then
      ns.Print((seek and L.MK_NEW_SEEK or L.MK_NEW_OFFER):format(fresh.by:match("^[^-]+"), M.Label(fresh))
        .. (fresh.pr and ("  |cffffd100" .. fresh.pr .. "|r") or "")
        .. (have > 0 and ("  |cff40ff40" .. L.MK_YOU_HAVE:format(have) .. "|r") or "")
        .. (can and ("  |cff40ff40" .. L.MK_SVC_YOU_CAN .. "|r") or ""))
    end
    if (have > 0 or can) and PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.READY_CHECK or 8960, "Master") end
    if ns.UI.Market and ns.UI.Market.Popup then ns.UI.Market.Popup(fresh, false) end
  end
  if answered and now - answered.u < 600 then
    local o = offers[answered.o]
    ns.Print((M.IsSeek(o) and L.MK_HAS_MSG or L.MK_WANTS_MSG):format(answered.who:match("^[^-]+"), M.Label(o)))
    if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.READY_CHECK or 8960, "Master") end
  end
end

-- item names come in late: the lists draw them again
local ev = ns.CreateFrame("Frame")
ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
ev:SetScript("OnEvent", function(_, _, id)
  for _, o in pairs(Offers()) do
    if type(o) == "table" and o.it == id then
      ns.Fire("MARKET")
      return
    end
  end
end)
