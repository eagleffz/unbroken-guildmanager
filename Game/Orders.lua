-- Crafting orders and skilling calls of the marketplace's "Looking for" half, after the ones of our plugin
-- GuildOS Unbroken (github.com/eagleffz/guildos_unbroken). Plain requests ("Looking for" an item that no
-- recipe makes, or a service) stay market entries (Game/Market.lua); only the screen joins them.
--   order = { by, txt = item name or group name, it = item id or nil, cat = material group or nil, n,
--             note, ms = true: the requester gives the mats, sk = true: a skilling call ("if you don't need
--             it any more, send it to me"; anyone sends some, any number of times, dn counts them),
--             st = "open" | "acc" (taken) | "dlv" (delivered) | "done" | "cxl" (cancelled), acc = crafter,
--             c = created, u = last change, rev, ed = who made the last change }
--     id: "<by key>-<created>-<rand>-o"
-- Kept in the guild's DKP data (data.orders), like the market's entries, and shared the same way on the DKP
-- channel: DSUM carries od = { t, n }; DORD { o = { orders } }. The newest version (rev, then u) wins.
local _, ns = ...

local O = {}
ns.GameOrders = O

local DAY = 86400
O.KEEP = 14 * DAY          -- an order goes two weeks after it was posted
O.KEEP_DONE = 7 * DAY      -- a finished one a week after its last change (the change has to travel)
O.KEEP_STANDING = 30 * DAY -- a skilling call: until ended, or 30 days without a change
O.TEXT_MAX, O.NOTE_MAX = 100, 150
local BATCH = 4

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
local GetItemCount = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
local GetItemIcon = (C_Item and C_Item.GetItemIconByID) or rawget(_G, "GetItemIcon")
local IsCached = C_Item and C_Item.IsItemDataCachedByID

local STATES = { open = true, acc = true, dlv = true, done = true, cxl = true }

local function Me() return ns.PlayerName() end
local function Same(a, b) return a ~= nil and b ~= nil and ns.Names.Same(a, b) end
local function Changed() ns.Fire("MARKET") end

local function Store(data)
  if not data then return nil end
  if type(data.orders) ~= "table" then data.orders = {} end
  return data.orders
end
local function Orders() return Store(ns.GameDKP.Data()) or {} end

local function Clean(text, max)
  if type(text) ~= "string" then return nil end
  text = text:gsub("|H.-|h%[(.-)%]|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  text = text:gsub("[|%c]", " "):match("^%s*(.-)%s*$"):sub(1, max)
  return text ~= "" and text or nil
end

-- material groups (skilling calls) -------------------------------------------------------------------
-- An item belongs to a group by its id (classic materials) or by its trade goods subclass where the
-- client sorts them so.

O.GROUP_ORDER = { "cloth", "leather", "ore", "stone", "herb", "ench" }
O.GROUPS = {
  cloth = { icon = "Interface\\Icons\\INV_Fabric_Linen_01", words = "stoff tuch cloth fabric",
    ids = { 2589, 2592, 4306, 4338, 14047, 14256, 14342, 2996, 2997, 4305, 4339, 14048 } },
  leather = { icon = "Interface\\Icons\\INV_Misc_LeatherScrap_03", words = "leder balg bälge felle leather hide skin",
    ids = { 2934, 2318, 2319, 4234, 4304, 8170, 783, 4232, 4235, 8169, 8171, 4231, 4233, 4236, 8172, 15407 } },
  ore = { icon = "Interface\\Icons\\INV_Ore_Copper_01", words = "erz barren metall ore bar bars metal",
    ids = { 2770, 2771, 2772, 2775, 2776, 3858, 7911, 10620, 11370,
            2840, 3576, 2841, 3575, 3859, 2842, 3577, 3860, 6037, 12359, 11371 } },
  stone = { icon = "Interface\\Icons\\INV_Stone_02", words = "stein steine stone stones",
    ids = { 2835, 2836, 2838, 7912, 12365 } },
  herb = { icon = "Interface\\Icons\\INV_Misc_Herb_10", words = "kraut kräuter pflanzen herb herbs",
    ids = { 2447, 765, 2449, 785, 2450, 2452, 2453, 3820, 3355, 3369, 3356, 3357, 3818, 3821,
            3358, 3819, 4625, 8831, 8836, 8838, 8839, 8845, 8846, 13464, 13463, 13465, 13466, 13467, 13468 } },
  ench = { icon = "Interface\\Icons\\INV_Enchant_DustStrange", words = "verzauberung staub essenz splitter enchanting dust essence shard",
    ids = { 10940, 11083, 11137, 11176, 16204, 10938, 10939, 10998, 11082, 11134, 11135, 11174, 11175, 16202, 16203,
            10978, 11084, 11138, 11139, 11177, 11178, 14343, 14344 } },
}
local SUBCLASS = { [5] = "cloth", [6] = "leather", [7] = "ore", [9] = "herb", [12] = "ench" }
local groupOf = {}
for key, g in pairs(O.GROUPS) do for _, id in ipairs(g.ids) do groupOf[id] = key end end

function O.GroupLabel(key) return ns.L["MK_GROUP_" .. key] end

function O.ItemGroup(id)
  if groupOf[id] then return groupOf[id] end
  if GetItemInfoInstant then
    local _, _, _, _, _, classID, subID = GetItemInfoInstant(id)
    if classID == 7 then return SUBCLASS[subID] end
  end
end

local function BagItems()
  local out = {}
  local C = C_Container
  local numSlots = (C and C.GetContainerNumSlots) or rawget(_G, "GetContainerNumSlots")
  local info = (C and C.GetContainerItemInfo) or rawget(_G, "GetContainerItemInfo")
  if not (numSlots and info) then return out end
  for bag = 0, rawget(_G, "NUM_BAG_SLOTS") or 4 do
    for slot = 1, numSlots(bag) or 0 do
      local id, count
      if C and C.GetContainerItemInfo then
        local i = C.GetContainerItemInfo(bag, slot)
        if i then id, count = i.itemID, i.stackCount end
      else
        local _, c, _, _, _, _, link = info(bag, slot)
        id, count = link and tonumber(link:match("item:(%d+)")), c
      end
      if id then out[id] = (out[id] or 0) + (count or 1) end
    end
  end
  return out
end

-- a group's items in the bags, most first: { {id, count}, ... }, and the total
function O.GroupHoldings(key)
  local list, total = {}, 0
  for id, n in pairs(BagItems()) do
    if O.ItemGroup(id) == key then
      list[#list + 1] = { id, n }
      total = total + n
    end
  end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  return list, total
end

-- groups for the typed text; all of them when `all` and nothing is typed: { {cat, name}, ... }
function O.SuggestGroups(text, all)
  text = (text or ""):match("^%s*(.-)%s*$"):lower()
  local out = {}
  if text == "" and not all then return out end
  for _, key in ipairs(O.GROUP_ORDER) do
    local label = O.GroupLabel(key)
    if text == "" or (#text >= 2 and (label:lower() .. " " .. O.GROUPS[key].words):find(text, 1, true)) then
      out[#out + 1] = { cat = key, name = label }
    end
  end
  return out
end

function O.GroupByName(text)
  text = (text or ""):match("^%s*(.-)%s*$"):lower()
  for _, key in ipairs(O.GROUP_ORDER) do
    if O.GroupLabel(key):lower() == text then return key end
  end
end

-- who can craft what (the guild's recipes, Game/TradeSkill.lua) ---------------------------------------

local craft, craftAt
-- itemID -> { spells = { spellID, ... }, crafters = { { member, prof, skillLine }, ... }, name }
function O.CraftIndex()
  if craft and GetTime() - craftAt < 60 then return craft end
  local index = {}
  local TS = ns.TradeSkill
  for skillLine, line in pairs(TS.RecipeIndex()) do
    for spellID, e in pairs(line) do
      local d = TS.RecipeDetail(spellID, skillLine)
      local item = type(d) == "table" and tonumber(d.i)
      if item and item > 0 then
        local x = index[item]
        if not x then
          x = { spells = {}, crafters = {}, seen = {} }
          index[item] = x
        end
        x.spells[#x.spells + 1] = spellID
        x.name = x.name or TS.RecipeName(spellID)
        for _, c in ipairs(e.crafters) do
          if not x.seen[c.member.key] then
            x.seen[c.member.key] = true
            x.crafters[#x.crafters + 1] = { member = c.member, prof = c.prof, skillLine = skillLine }
          end
        end
      end
    end
  end
  craft, craftAt = index, GetTime()
  return index
end
ns.On("PROFS", function() craft = nil end)

function O.Craftable(it) return it ~= nil and O.CraftIndex()[it] ~= nil end

-- the guild's crafters of an order's item, online first: { { member, prof, skillLine }, ... } or nil
function O.Crafters(o)
  local x = o.it and O.CraftIndex()[o.it]
  if not x then return nil end
  local list = {}
  for i, c in ipairs(x.crafters) do list[i] = c end
  table.sort(list, function(a, b)
    if (a.member.online and true or false) ~= (b.member.online and true or false) then return a.member.online and true or false end
    return a.member.name < b.member.name
  end)
  return list
end

-- a crafter's specialization ("Weaponsmith", "Goblin Engineer") when known
function O.CrafterSpec(c)
  local spec = c and type(c.prof) == "table" and c.prof.spec
  local id = type(spec) == "table" and tonumber(spec.id) or tonumber(spec)
  if not id then return nil end
  local info = (C_Spell and C_Spell.GetSpellInfo) or rawget(_G, "GetSpellInfo")
  local ok, a = pcall(info, id)
  if not ok then return nil end
  if type(a) == "table" then return a.name end
  return a
end

function O.ICanCraft(o)
  for _, c in ipairs(O.Crafters(o) or {}) do
    if Same(c.member.name, Me()) then return true end
  end
  return false
end

-- the materials of the whole order (the first recipe that makes it): { {itemID, needed, carried}, ... }
function O.Mats(o)
  local out = {}
  local x = o.it and O.CraftIndex()[o.it]
  local d = x and ns.TradeSkill.RecipeDetail(x.spells[1])
  for _, r in ipairs(type(d) == "table" and type(d.r) == "table" and d.r or {}) do
    local id, count = tonumber(r[1]), tonumber(r[2])
    if id and count then
      out[#out + 1] = { id, count * (o.n or 1), GetItemCount and GetItemCount(id, true) or 0 }
    end
  end
  return out
end

-- reading ---------------------------------------------------------------------------------------------

function O.Finished(o) return o.st == "dlv" or o.st == "done" or o.st == "cxl" end

function O.Expired(o, now)
  now = now or ns.Now()
  if O.Finished(o) then return now - (o.u or 0) > O.KEEP_DONE end
  if o.sk then return now - (o.u or o.c or 0) > O.KEEP_STANDING end
  return now - (o.c or o.u or 0) > O.KEEP
end

function O.Live(o) return not O.Finished(o) and not O.Expired(o) end
function O.Mine(o) return Same(o.by, Me()) end

-- "[Mithril Bar]" as a link where the game knows it, a group in gold
function O.Label(o)
  if o.cat and O.GROUPS[o.cat] then return "|cffffd100[" .. O.GroupLabel(o.cat) .. "]|r" end
  if o.it then
    local _, link = GetItemInfo(o.it)
    if link then return link end
  end
  return "|cffffffff[" .. (o.txt or "?") .. "]|r"
end

-- "20x [Item]", a group without a count
function O.Text(o) return ((o.cat or (o.n or 1) <= 1) and "" or (o.n .. "x ")) .. O.Label(o) end

function O.Icon(o)
  if o.cat and O.GROUPS[o.cat] then return O.GROUPS[o.cat].icon end
  return (o.it and GetItemIcon and GetItemIcon(o.it)) or "Interface\\Icons\\INV_Misc_Note_01"
end

function O.Link(o)
  if not o.it then return nil end
  local _, link = GetItemInfo(o.it)
  return link or ("item:" .. o.it)
end

-- how many of the item the player carries (bags and bank); for a group, its items in the bags
function O.Have(o)
  if o.cat then
    local _, total = O.GroupHoldings(o.cat)
    return total
  end
  if not (o.it and GetItemCount) then return 0 end
  local ok, n = pcall(GetItemCount, o.it, true)
  return ok and tonumber(n) or 0
end

-- what concerns the player: an open order they can craft, a skilling call they have something for
function O.ForMe(o)
  if o.st ~= "open" and not (o.sk and o.st == "acc") or O.Mine(o) then return false end
  if o.sk then return O.Have(o) > 0 end
  return O.ICanCraft(o)
end

-- the running orders, newest first
function O.List()
  local list = {}
  for _, o in pairs(Orders()) do
    if type(o) == "table" and O.Live(o) then list[#list + 1] = o end
  end
  table.sort(list, function(a, b)
    if (a.c or 0) ~= (b.c or 0) then return (a.c or 0) > (b.c or 0) end
    return a.id > b.id
  end)
  return list
end

-- open orders by others the player can craft
function O.CountForMe()
  local n = 0
  for _, o in ipairs(O.List()) do if O.ForMe(o) then n = n + 1 end end
  return n
end

local function Prune(orders)
  local now = ns.Now()
  for id, o in pairs(orders) do
    if type(o) ~= "table" or O.Expired(o, now) then orders[id] = nil end
  end
end

-- wire and sending --------------------------------------------------------------------------------------

local function Wire(id, o)
  return { k = id, by = o.by, it = o.it, t = o.txt, ca = o.cat, n = o.n, no = o.note, ms = o.ms, sk = o.sk,
    dn = o.dn, st = o.st, ac = o.acc, c = o.c, u = o.u, r = o.rev, ed = o.ed }
end

local function Send(list)
  local batch = {}
  for _, rec in ipairs(list) do
    batch[#batch + 1] = rec
    if #batch >= BATCH then
      ns.GameDKP.Send("DORD", { o = batch }, "GUILD")
      batch = {}
    end
  end
  if #batch > 0 then ns.GameDKP.Send("DORD", { o = batch }, "GUILD") end
end

local Notice -- (below)

local function Edit(o, changes)
  local orders = Store(ns.GameDKP.Data())
  if not orders or orders[o.id] ~= o then return false end
  local old = {}
  for k, v in pairs(o) do old[k] = v end
  for k, v in pairs(changes) do
    if v == false then o[k] = nil else o[k] = v end
  end
  o.rev = (o.rev or 0) + 1
  o.u = math.max(ns.Now(), (o.u or 0) + 1)
  o.ed = Me()
  Changed()
  Send({ Wire(o.id, o) })
  return true
end

-- actions -------------------------------------------------------------------------------------------------

-- A new order: text an item link, an item name or a group name; itemID the item picked; sk: a skilling call;
-- cat: a material group (always a skilling call). Returns the order, or nil and why ("empty", "guild").
function O.Create(text, n, note, ms, itemID, sk, cat)
  local orders = Store(ns.GameDKP.Data())
  if not orders then return nil, "guild" end
  text = type(text) == "string" and text or ""
  cat = cat or (not itemID and O.GroupByName(text)) or nil
  local now, me = ns.Now(), Me()
  local o = { by = me, st = "open", c = now, u = now, rev = 1, ed = me, note = Clean(note, O.NOTE_MAX) }
  if cat then
    o.cat, o.txt, o.n, o.sk = cat, O.GroupLabel(cat), 1, true
  else
    local it = itemID or tonumber(text:match("item:(%d+)"))
    local name = text:match("|h%[(.-)%]|h")
    if it and not name then name = GetItemInfo(it) end
    if not it and text ~= "" then it = ns.MarketItems and ns.MarketItems.Exact(text) end
    if it and not name then name = GetItemInfo(it) or text end
    name = Clean(name or text, O.TEXT_MAX)
    if not name then return nil, "empty" end
    o.txt, o.it = name, it
    o.n = math.max(1, math.min(1000, math.floor(tonumber(n) or 1)))
    o.ms = ms and true or nil
    o.sk = sk and true or nil
  end
  o.id = ns.Names.Key(me) .. "-" .. now .. "-" .. math.random(1000, 9999) .. "-o"
  orders[o.id] = o
  Prune(orders)
  Changed()
  Send({ Wire(o.id, o) })
  return o
end

-- take an order (not a skilling call: those anyone just sends to)
function O.Accept(o)
  if o.sk or o.st ~= "open" or O.Mine(o) then return false end
  return Edit(o, { st = "acc", acc = Me() })
end

function O.Return(o)
  if o.st ~= "acc" or not Same(o.acc, Me()) then return false end
  return Edit(o, { st = "open", acc = false })
end

-- delivered: ends the order, no confirmation needed
function O.Deliver(o)
  if o.st ~= "acc" or not Same(o.acc, Me()) then return false end
  return Edit(o, { st = "dlv" })
end

function O.Cancel(o)
  if not O.Mine(o) or O.Finished(o) then return false end
  return Edit(o, { st = "cxl" })
end

-- a skilling call: "sent you some", any number of times; it stays open and counts
function O.SendLeftover(o)
  if not o.sk or O.Finished(o) or O.Mine(o) then return false end
  return Edit(o, { dn = (o.dn or 0) + 1, st = "open", acc = false })
end

-- receiving -----------------------------------------------------------------------------------------------

local function Int(v) return type(v) == "number" and v == math.floor(v) and v >= 0 end
local function Name(v) return type(v) == "string" and v ~= "" and #v <= 60 and not v:find("|", 1, true) end

local function Read(raw, now)
  if type(raw) ~= "table" or type(raw.k) ~= "string" or #raw.k > 90 or not raw.k:match("^.+%-%d+%-%d+%-o$") then return nil end
  if not Name(raw.by) or not Name(raw.ed) or not Int(raw.c) or not Int(raw.u) or not Int(raw.r) then return nil end
  if raw.u > now + DAY or not STATES[raw.st] then return nil end
  if raw.ac ~= nil and not Name(raw.ac) then return nil end
  if raw.it ~= nil and not (Int(raw.it) and raw.it > 0) then return nil end
  if raw.ca ~= nil and not O.GROUPS[raw.ca] then return nil end
  -- the id is the author's; a change comes from the author, the crafter, or (a skilling call) anyone
  if not raw.k:find(ns.Names.Key(raw.by), 1, true) then return nil end
  if not raw.sk and not Same(raw.ed, raw.by) and not (raw.ac and Same(raw.ed, raw.ac)) then return nil end
  local txt = raw.ca and O.GroupLabel(raw.ca) or Clean(raw.t, O.TEXT_MAX)
  if not txt then return nil end
  return raw.k, { id = raw.k, by = raw.by, it = raw.it, txt = txt, cat = raw.ca,
    n = math.max(1, math.min(1000, tonumber(raw.n) or 1)), note = Clean(raw.no, O.NOTE_MAX),
    ms = raw.ms == true or nil, sk = (raw.sk == true or raw.ca ~= nil) or nil, dn = Int(raw.dn) and raw.dn or nil,
    st = raw.st, acc = raw.ac, c = raw.c, u = raw.u, rev = raw.r, ed = raw.ed }
end

local function Newer(a, b)
  if not b then return true end
  if (a.rev or 0) ~= (b.rev or 0) then return (a.rev or 0) > (b.rev or 0) end
  if (a.u or 0) ~= (b.u or 0) then return (a.u or 0) > (b.u or 0) end
  return tostring(a.ed or "") > tostring(b.ed or "")
end

local function Digest(data)
  local t, n = 0, 0
  for _, rec in pairs(Store(data) or {}) do
    if type(rec) == "table" and type(rec.u) == "number" then
      n = n + (rec.rev or 1)
      if rec.u > t then t = rec.u end
    end
  end
  return t, n
end

local lastOffer = -math.huge

table.insert(ns.GameDKP.summaryParts, function(summary, data)
  local t, n = Digest(data)
  summary.od = { t = t, n = n }
end)

table.insert(ns.GameDKP.summaryReaders, function(d, _, data)
  local mt, mn = Digest(data)
  local theirs = type(d.od) == "table" and d.od or {}
  local tt, tn = tonumber(theirs.t) or 0, tonumber(theirs.n) or 0
  if mt == tt and mn == tn then return end
  if tt > mt or (tt == mt and tn > mn) then
    C_Timer.After(math.random(2, 6), function() ns.GameDKP.SendSummary() end)
    return
  end
  if GetTime() - lastOffer < 20 then return end
  lastOffer = GetTime()
  C_Timer.After(1 + math.random() * 4, function()
    local orders = Store(ns.GameDKP.RealData())
    if not orders then return end
    Prune(orders)
    local list = {}
    for id, rec in pairs(orders) do
      if rec.u > tt or mt == tt then list[#list + 1] = Wire(id, rec) end
    end
    Send(list)
  end)
end)

ns.GameDKP.SYNC.DORD = function(d)
  local orders = Store(ns.GameDKP.RealData())
  if not orders or type(d) ~= "table" then return end
  local now = ns.Now()
  local taken, news = false, {}
  for i, raw in ipairs(type(d.o) == "table" and d.o or {}) do
    if i > 20 then break end
    local id, rec = Read(raw, now)
    if id and Newer(rec, orders[id]) then
      news[#news + 1] = { rec, orders[id] }
      orders[id] = rec
      taken = true
    end
  end
  if not taken then return end
  Prune(orders)
  if ns.GameDKP.demo then return end
  Changed()
  for _, n in ipairs(news) do ns.SafeCall(Notice, n[1], n[2]) end
end

-- chat notices for live changes ------------------------------------------------------------------------------

local function Ding()
  local play = rawget(_G, "PlaySound")
  if play then pcall(play, SOUNDKIT and SOUNDKIT.TELL_MESSAGE or 3081, "Master") end
end
local function Short(name) return tostring(name):match("^[^-]+") end

function Notice(o, old)
  local L, me = ns.L, Me()
  if ns.Now() - (o.u or 0) > 600 then return end -- old news caught up on later
  local label = O.Text(o)
  if not old then
    if Same(o.by, me) or o.st ~= "open" then return end
    if o.sk then
      local have = O.Have(o)
      if have > 0 or ns.Settings().orderNotifyAll then
        ns.Print(L.MK_NEW_SKILL_MSG:format(Short(o.by), label)
          .. (have > 0 and ("  |cff40ff40" .. L.MK_YOU_HAVE:format(have) .. "|r") or ""))
        if have > 0 then Ding() end
      end
    else
      local can = O.ICanCraft(o)
      if can or ns.Settings().orderNotifyAll then
        ns.Print(L.MK_NEW_ORDER_MSG:format(Short(o.by), label) .. (can and ("  |cff40ff40" .. L.MK_YOU_CAN_CRAFT .. "|r") or ""))
        if can then Ding() end
      end
    end
    if ns.UI.Market and ns.UI.Market.Popup then ns.UI.Market.Popup(o, true) end
    return
  end
  if Same(o.by, me) then
    if o.sk and (o.dn or 0) > (old.dn or 0) then
      ns.Print(L.MK_SENT_MSG:format(Short(o.ed), O.Label(o))); Ding()
    elseif o.st == "acc" and old.st == "open" then
      ns.Print(L.MK_ACCEPTED_MSG:format(Short(o.acc), label)); Ding()
    elseif o.st == "dlv" and old.st ~= "dlv" then
      ns.Print(L.MK_DELIVERED_MSG:format(Short(o.acc or old.acc), label)); Ding()
    elseif o.st == "open" and old.st == "acc" then
      ns.Print(L.MK_RETURNED_MSG:format(Short(old.acc), label))
    end
  elseif old.acc and Same(old.acc, me) and old.st == "acc" then
    if o.st == "acc" and not Same(o.acc, me) then
      ns.Print(L.MK_LOST_RACE:format(Short(o.acc), label))
    elseif o.st == "cxl" then
      ns.Print(L.MK_CANCELLED_MSG:format(Short(o.by), label))
    end
  end
end
