-- Soft reserves: the loot system the officers can pick in the Management tab instead of the DKP auctions
-- (config.system == "sr", Core/DKP.lua). The idea follows the addon LootReserve (by Anonomit, MIT
-- licence); the code here is UnbrokenGM's own.
--   A host (an officer, usually the loot master) opens the reserves for the raid. Everyone reserves up to
--   config.srMax items: in the reserve window (UI/SoftResWindow.lua) by item link, or without UnbrokenGM
--   by whispering the host "!sr <item link>" ("!sr" alone lists them, "!sr cancel" takes them back).
--   The host locks the reserves before the pull and ends them after the raid.
--   Hard reserves: the host gives an item to someone beforehand (often the raid lead's choice); nobody
--   can soft reserve it, and when it drops it goes to them without a roll (when they are in the group).
--   Demo (/ugm sr demo): the DKP demo's invented raiders reserve the demo loot (/dkp demo loot).
--   When a reserved item drops, the loot master window (UI/DKPWindows.lua) puts it up for a roll among
--   those of the group who reserved it; an item nobody reserved: a free roll. Rolled items cost no DKP.
-- The host's state is the truth; everyone in the group gets a copy:
--   GameSR.state = { id, host, label, max, open, ts, demo, res = { [charKey] = { name, items = { itemID, ... } } },
--     hard = { [itemID] = "Name" } }
--   kept in ns.Settings().srState (a reload keeps it)
-- On the group channel of the DKP messages (Game/DKP.lua Send / GROUP):
--   SRS { i, h, l, m, o, ts, r = { { n, { ids } }, ... }, hd = { { id, n }, ... } }  the host's state
--   SRQ {}                                                    "are reserves open?" (after a reload, joining)
--   SRR { i, it = { ids } }  (whisper to the host)            a player's reserves, all of them
--   SRE { i }                                                 the reserves are over
local _, ns = ...

local GameSR = {}
ns.GameSR = GameSR

local MAX_RES = 10       -- the most reserves the setting allows
local MAX_HARD = 5       -- the most hard reserves a player may set himself
local SEND_DELAY = 1     -- seconds the host gathers changes before it sends the state again
local LABEL_MAX = 60

local function L() return ns.L end

-- whether the loot goes by soft reserves now: the loot system "sr" (the officers' switch, Management tab),
-- or "both" (picked per raid) in a raid started with soft reserves (Game/DKP.lua LootMode)
function GameSR.Enabled()
  local s = ns.Settings().srState
  if type(s) == "table" and s.demo then return true end
  return ns.GameDKP.LootMode() == "sr"
end

-- whether soft reserves are one of the guild's loot systems (the Reserves tab, the lists before a raid)
function GameSR.Available()
  local system = ns.GameDKP.Config().system
  return GameSR.Enabled() or system == "sr" or system == "both"
end


function GameSR.Max()
  return math.max(1, math.min(MAX_RES, ns.GameDKP.LootOpt("srMax") or 1))
end

-- the hard reserves a player may set himself (config.hrMax; 0: only the host gives them)
function GameSR.HardMax()
  return math.max(0, math.min(MAX_HARD, ns.GameDKP.LootOpt("hrMax") or 0))
end
GameSR.MAX_HARD = MAX_HARD

local function Store()
  local settings = ns.Settings()
  local s = settings.srState
  if type(s) ~= "table" or type(s.res) ~= "table" then return nil end
  if type(s.hard) ~= "table" then s.hard = {} end
  if type(s.given) ~= "table" then s.given = {} end -- hard reserves the host gave: { [itemID] = true }
  return s
end

function GameSR.State() return Store() end

-- What the reserve window shows: the live reserves, else the list before the raid it picked
-- (GameSR.view, a list of Game/SoftResPre.lua; read as a state with pre = true)
GameSR.view = nil
local function View()
  local s = Store()
  if s then return s end
  return GameSR.view and ns.GameSRPre and ns.GameSRPre.State(GameSR.view) or nil
end
function GameSR.Shown() return View() end
-- the list before the raid the player works on now (no live reserves), else nil
local function Pre()
  if Store() or not GameSR.view or not ns.GameSRPre then return nil end
  return ns.GameSRPre.Get(GameSR.view) and GameSR.view or nil
end

local function SetState(s)
  ns.Settings().srState = s
  ns.Fire("SOFTRES")
end

function GameSR.IsHost()
  local s = Store()
  return s ~= nil and ns.Names.Same(s.host, ns.PlayerName())
end

function GameSR.ItemID(link)
  if type(link) == "number" then return link end
  if type(link) ~= "string" then return nil end
  return tonumber(link:match("item:(%d+)"))
end

-- an item's link (from the game's cache; while the client has not loaded it: asked for, the demo's
-- items by their name, else a plain one; GET_ITEM_INFO_RECEIVED redraws)
local requested = {}
function GameSR.Link(id)
  local info = (C_Item and rawget(C_Item, "GetItemInfo")) or rawget(_G, "GetItemInfo")
  local name, link
  if info then
    local ok, n, l = pcall(info, id)
    if ok then name, link = n, l end
  end
  if link then return link end
  if not requested[id] then
    requested[id] = true
    local ask = C_Item and rawget(C_Item, "RequestLoadItemDataByID")
    if ask then pcall(ask, id) end
  end
  local Demo = ns.GameDKPDemo
  for _, item in ipairs(Demo and Demo.ITEMS or {}) do
    if item[1] == id then return ("|cffa335ee|Hitem:%d::::::::60:::::|h[%s]|h|r"):format(id, item[2]) end
  end
  return ("|cffffffff|Hitem:%d::::::::60:::::|h[%s]|h|r"):format(id, name or ("Item " .. tostring(id)))
end
GameSR.requested = requested

-- The reserves of a character: { itemID, ... }
function GameSR.Mine(name)
  local lid = Pre()
  if lid and (not name or ns.Names.Same(name, ns.PlayerName())) then return (ns.GameSRPre.Own(lid)) end
  local s = View()
  local rec = s and s.res[ns.Names.Key(name or ns.PlayerName())]
  return rec and rec.items or {}
end

-- The hard reserves of a character: { itemID, ... } by item number; own: only those set by the player
-- (not those the host gave)
function GameSR.MineHard(name, own)
  local lid = Pre()
  if lid and own and (not name or ns.Names.Same(name, ns.PlayerName())) then
    local _, hard = ns.GameSRPre.Own(lid)
    return hard
  end
  local s = View()
  local out = {}
  if not s then return out end
  name = name or ns.PlayerName()
  for id, who in pairs(s.hard) do
    if ns.Names.Same(who, name) and not (own and s.given[id]) then out[#out + 1] = id end
  end
  table.sort(out)
  return out
end

-- Who reserved an item: { "Name", ... } (a name once per reserve: two reserves, two chances)
function GameSR.Reservers(link)
  local s, id = Store(), GameSR.ItemID(link)
  local out = {}
  if not s or not id then return out end
  for _, rec in pairs(s.res) do
    for _, item in ipairs(rec.items or {}) do
      if item == id then out[#out + 1] = rec.name end
    end
  end
  table.sort(out)
  return out
end

-- Who an item is hard reserved for, or nil
function GameSR.Hard(link)
  local s, id = Store(), GameSR.ItemID(link)
  return s and id and s.hard[id] or nil
end

-- Every hard reserve: { { id, link, name }, ... } by name of the item
function GameSR.HardList()
  local s = View()
  local list = {}
  if not s then return list end
  for id, name in pairs(s.hard) do
    local link = GameSR.Link(id)
    list[#list + 1] = { id = id, link = link, name = name, sort = (link:match("%[(.-)%]") or ""):lower() }
  end
  table.sort(list, function(a, b) return a.sort < b.sort end)
  return list
end

-- Every reserved item: { { id, names = { ... } }, ... } by name of the item
function GameSR.ByItem()
  local s = View()
  local byId, list = {}, {}
  if not s then return list end
  for _, rec in pairs(s.res) do
    for _, id in ipairs(rec.items or {}) do
      local entry = byId[id]
      if not entry then
        entry = { id = id, names = {} }
        byId[id] = entry
        list[#list + 1] = entry
      end
      entry.names[#entry.names + 1] = rec.name
    end
  end
  for _, entry in ipairs(list) do
    table.sort(entry.names)
    entry.link = GameSR.Link(entry.id)
    entry.sort = (entry.link:match("%[(.-)%]") or ""):lower()
  end
  table.sort(list, function(a, b) return a.sort < b.sort end)
  return list
end

-- sending ---------------------------------------------------------------------------------------------

local function Send(kind, data, channel, target)
  ns.GameDKP.Send(kind, data, channel, target, true)
end

local function Packed(s)
  local r = {}
  for _, rec in pairs(s.res) do
    if #rec.items > 0 then r[#r + 1] = { rec.name, rec.items } end
  end
  local hd = {}
  for id, name in pairs(s.hard) do hd[#hd + 1] = { id, name, s.given[id] and 1 or nil } end
  return { i = s.id, h = s.host, l = s.label, m = s.max, hm = s.hmax or 0, o = s.open, ts = s.ts, r = r, hd = hd }
end

local sendPending = false
local function Broadcast()
  if not GameSR.IsHost() or sendPending then return end
  sendPending = true
  C_Timer.After(SEND_DELAY, function()
    sendPending = false
    local s = Store()
    if s and GameSR.IsHost() then Send("SRS", Packed(s), "GROUP") end
  end)
end

local function Whisper(name, text)
  if ns.GameDKP.demo or not name then return end
  pcall(SendChatMessage, text, "WHISPER", nil, ns.Names.ToServer(name))
end

local function Announce(text)
  if ns.GameDKP.Announce then ns.GameDKP.Announce(text) else ns.Print(text) end
end

-- the host's side -------------------------------------------------------------------------------------

-- max, hmax: soft and hard reserves per player for this raid (nil: the guild's settings)
function GameSR.Start(label, max, hmax)
  if not ns.GameDKP.CanEdit() then return false, "rights" end
  label = type(label) == "string" and label:gsub("[|%c]", ""):sub(1, LABEL_MAX) or ""
  local s = { id = ("%x%x"):format(math.random(0, 65535), ns.Now() % 65536), host = ns.PlayerName(), label = label,
    max = math.max(1, math.min(MAX_RES, tonumber(max) or GameSR.Max())),
    hmax = math.max(0, math.min(MAX_HARD, tonumber(hmax) or GameSR.HardMax())), open = true, ts = ns.Now(), res = {}, hard = {} }
  SetState(s)
  Send("SRS", Packed(s), "GROUP")
  Announce(L().RES_SAY_OPEN:format(label ~= "" and (label .. ": ") or "", s.max, (s.host:match("^[^-]+"))))
  if s.hmax > 0 then Announce(L().RES_SAY_OPEN_HARD:format(s.hmax)) end
  return true
end

function GameSR.SetOpen(open)
  local s = Store()
  if not s or not GameSR.IsHost() then return false, "rights" end
  s.open, s.ts = open and true or false, ns.Now()
  SetState(s)
  Send("SRS", Packed(s), "GROUP")
  Announce(open and L().RES_SAY_UNLOCKED or L().RES_SAY_LOCKED)
  return true
end

function GameSR.SetMax(max)
  local s = Store()
  if not s or not GameSR.IsHost() then return false, "rights" end
  s.max, s.ts = math.max(1, math.min(MAX_RES, tonumber(max) or 1)), ns.Now()
  SetState(s)
  Broadcast()
  return true
end

-- A hard reserve (the host): the item goes to name; its soft reserves are taken back. name nil: removed
function GameSR.SetHard(link, name)
  local lid = Pre()
  if lid then return ns.GameSRPre.SetHard(lid, link, name) end
  local s = Store()
  if not s or not GameSR.IsHost() then return false, "rights" end
  local id = GameSR.ItemID(link)
  if not id then return false, "item" end
  if name then
    name = ns.Names.Normalize((tostring(name):gsub("[|%c]", "")))
    if name == "" then return false, "name" end
    local m = ns.Roster.Find(name)
    if m then name = m.name end
    s.hard[id] = name
    s.given[id] = true
    for key, rec in pairs(s.res) do
      local kept = {}
      for _, item in ipairs(rec.items) do if item ~= id then kept[#kept + 1] = item end end
      if #kept == 0 then s.res[key] = nil else rec.items = kept end
    end
    Announce(L().RES_SAY_HARD_SET:format(GameSR.Link(id), (name:match("^[^-]+"))))
  else
    s.hard[id] = nil
    s.given[id] = nil
  end
  s.ts = ns.Now()
  SetState(s)
  Broadcast()
  return true
end

-- An item handed out (the loot master, Game/DKP.lua Assign): a hard reserve of it is fulfilled, else the
-- winner's reserve of it is used up. Returns what was taken (for an undo), nil when nothing.
function GameSR.UseUp(link, name)
  local s, id = Store(), GameSR.ItemID(link)
  if not s or not id or not GameSR.IsHost() then return nil end
  if s.hard[id] and ns.Names.Same(s.hard[id], name) then
    local given = s.given[id]
    s.hard[id], s.given[id] = nil, nil
    s.ts = ns.Now()
    SetState(s)
    Broadcast()
    return { hard = true, id = id, name = name, given = given }
  end
  local rec = s.res[ns.Names.Key(name)]
  if not rec then return nil end
  for i, item in ipairs(rec.items) do
    if item == id then
      table.remove(rec.items, i)
      if #rec.items == 0 then s.res[ns.Names.Key(name)] = nil end
      s.ts = ns.Now()
      SetState(s)
      Broadcast()
      return { id = id, name = rec.name }
    end
  end
  return nil
end

-- The handing out was taken back: the reserve counts again
function GameSR.Restore(used)
  local s = Store()
  if not s or type(used) ~= "table" or not GameSR.IsHost() then return end
  if used.hard then
    s.hard[used.id] = used.name
    s.given[used.id] = used.given
  else
    local key = ns.Names.Key(used.name)
    local rec = s.res[key] or { name = used.name, items = {} }
    rec.items[#rec.items + 1] = used.id
    s.res[key] = rec
  end
  s.ts = ns.Now()
  SetState(s)
  Broadcast()
end

-- The live reserves start with what a list before the raid holds (Game/SoftResPre.lua ToLive; the host)
function GameSR.Load(res, hard, given, listId)
  local s = Store()
  if not s or not GameSR.IsHost() then return false end
  s.res, s.hard, s.given, s.list = {}, {}, {}, listId
  for key, rec in pairs(res or {}) do
    local items = {}
    for i, id in ipairs(rec.items) do if i <= s.max then items[#items + 1] = id end end
    s.res[key] = { name = rec.name, items = items }
  end
  for id, name in pairs(hard or {}) do s.hard[id] = name end
  for id in pairs(given or {}) do s.given[id] = true end
  s.ts = ns.Now()
  SetState(s)
  Broadcast()
  return true
end

function GameSR.End()
  local s = Store()
  if not s then return false end
  if GameSR.IsHost() then
    Send("SRE", { i = s.id }, "GROUP")
    Announce(L().RES_SAY_ENDED)
  end
  SetState(nil)
  return true
end

-- Takes a player's reserves (the host): checked against the limit, the rest left out
local function Put(name, items, quiet)
  local s = Store()
  if not s then return false, "none" end
  if not s.open then return false, "locked" end
  local clean = {}
  for _, id in ipairs(type(items) == "table" and items or {}) do
    id = tonumber(id)
    local twice = false
    for _, have in ipairs(clean) do twice = twice or have == id end
    if id and id > 0 and id == math.floor(id) and #clean < s.max and not s.hard[id] and not twice then
      clean[#clean + 1] = id
    end
  end
  local key = ns.Names.Key(name)
  if #clean == 0 then s.res[key] = nil else s.res[key] = { name = name, items = clean } end
  s.ts = ns.Now()
  SetState(s)
  Broadcast()
  if not quiet then ns.Fire("SOFTRES") end
  return true
end

-- Takes a player's own hard reserves (the host): the whole list. Kept: what is theirs already (also what the
-- host gave); new: up to s.hmax, not hard reserved by another, not soft reserved by another. Their own soft
-- reserve of the item becomes the hard one. Left out of the list: taken back. Returns how many were refused.
local function PutHard(name, items)
  local s = Store()
  if not s then return false, "none" end
  if not s.open then return false, "locked" end
  local want = {}
  for _, id in ipairs(type(items) == "table" and items or {}) do
    id = tonumber(id)
    if id and id > 0 and id == math.floor(id) then want[id] = true end
  end
  local key = ns.Names.Key(name)
  local count = 0
  for id, who in pairs(s.hard) do
    -- (what the host gave stays and does not count against the player's own)
    if ns.Names.Same(who, name) and not s.given[id] then
      if want[id] then count = count + 1 else s.hard[id] = nil end
    end
  end
  local refused = 0
  for id in pairs(want) do
    local who = s.hard[id]
    if not (who and ns.Names.Same(who, name)) then
      local taken = who ~= nil
      for other, rec in pairs(s.res) do
        if other ~= key then
          for _, item in ipairs(rec.items) do taken = taken or item == id end
        end
      end
      if taken or count >= (s.hmax or 0) then
        refused = refused + 1
      else
        s.hard[id] = name
        count = count + 1
        local rec = s.res[key]
        if rec then
          local kept = {}
          for _, item in ipairs(rec.items) do if item ~= id then kept[#kept + 1] = item end end
          if #kept == 0 then s.res[key] = nil else rec.items = kept end
        end
      end
    end
  end
  s.ts = ns.Now()
  SetState(s)
  Broadcast()
  return true, refused
end

-- A host's text answer for a player without UnbrokenGM
local function ListText(name)
  local items = GameSR.Mine(name)
  if #items == 0 then return L().RES_WHISPER_NONE end
  local links = {}
  for i, id in ipairs(items) do links[i] = GameSR.Link(id) end
  return L().RES_WHISPER_LIST:format(#items, (Store() or {}).max or 1, table.concat(links, " "))
end

-- "!sr <item link>" / "!sr cancel" / "!sr" whispered to the host
local function OnWhisper(text, sender)
  if ns.AnySecret(text, sender) or type(text) ~= "string" then return end
  local s = Store()
  if not s or not GameSR.IsHost() then return end
  local rest = text:match("^%s*![sS][rR]%s*(.-)%s*$")
  if not rest then return end
  local name = ns.Names.Normalize(sender)
  local m = ns.Roster.Find(name)
  if m then name = m.name end
  if rest == "" then Whisper(name, ListText(name)) return end
  if not s.open then Whisper(name, L().RES_WHISPER_LOCKED) return end
  if rest:lower():match("^cancel") or rest:lower():match("^weg") then
    Put(name, {})
    Whisper(name, L().RES_WHISPER_CANCELLED)
    return
  end
  local items = {}
  for _, id in ipairs(GameSR.Mine(name)) do items[#items + 1] = id end
  local added = 0
  for id in rest:gmatch("item:(%d+)") do
    if s.hard[tonumber(id)] then
      Whisper(name, L().RES_WHISPER_HARD:format(GameSR.Link(tonumber(id)), (s.hard[tonumber(id)]:match("^[^-]+"))))
      return
    end
    if #items < s.max then
      items[#items + 1] = tonumber(id)
      added = added + 1
    end
  end
  if added == 0 then
    Whisper(name, #items >= s.max and L().RES_WHISPER_FULL:format(s.max) or L().RES_WHISPER_HELP)
    return
  end
  Put(name, items)
  Whisper(name, ListText(name))
end

-- everyone's side -------------------------------------------------------------------------------------

-- The player's reserves (all of them) to the host; the host takes its own right away
function GameSR.SetMine(items)
  local s = Store()
  if not s then return false, "none" end
  if not s.open then return false, "locked" end
  if #items > s.max then return false, "full" end
  if GameSR.IsHost() then return Put(ns.PlayerName(), items) end
  Send("SRR", { i = s.id, it = items }, "WHISPER", s.host)
  -- shown right away; the host's next state confirms it
  local key = ns.Names.Key(ns.PlayerName())
  if #items == 0 then s.res[key] = nil else s.res[key] = { name = ns.PlayerName(), items = items } end
  SetState(s)
  return true
end

function GameSR.Add(link)
  local lid = Pre()
  if lid then return ns.GameSRPre.Add(lid, link, false) end
  local id = GameSR.ItemID(link)
  if not id then return false, "item" end
  local items = {}
  for _, have in ipairs(GameSR.Mine()) do items[#items + 1] = have end
  local s = Store()
  if s and s.hard[id] then return false, "hard" end
  for _, have in ipairs(items) do
    if have == id then return false, "twice" end
  end
  if s and #items >= s.max then return false, "full" end
  items[#items + 1] = id
  return GameSR.SetMine(items)
end

function GameSR.Remove(index)
  local lid = Pre()
  if lid then
    local id = GameSR.Mine()[index]
    return ns.GameSRPre.Remove(lid, id, false)
  end
  local items = {}
  for i, have in ipairs(GameSR.Mine()) do
    if i ~= index then items[#items + 1] = have end
  end
  return GameSR.SetMine(items)
end

-- The player's own hard reserves (all of them) to the host, with the soft ones (SRR hd)
local function SetMineHard(ids)
  local s = Store()
  if not s then return false, "none" end
  if not s.open then return false, "locked" end
  if GameSR.IsHost() then
    local ok, refused = PutHard(ns.PlayerName(), ids)
    if ok and (refused or 0) > 0 then return false, "taken" end
    return ok, refused
  end
  local mine = GameSR.Mine()
  Send("SRR", { i = s.id, it = mine, hd = ids }, "WHISPER", s.host)
  -- shown right away; the host's next state confirms it (or takes it back)
  local me = ns.PlayerName()
  local want = {}
  for _, id in ipairs(ids) do want[id] = true end
  for id, who in pairs(s.hard) do
    if ns.Names.Same(who, me) and not want[id] and not s.given[id] then s.hard[id] = nil end
  end
  for id in pairs(want) do s.hard[id] = s.hard[id] or me end
  SetState(s)
  return true
end

-- A hard reserve of the player's own (as many as s.hmax allows)
function GameSR.AddHard(link)
  local lid = Pre()
  if lid then return ns.GameSRPre.Add(lid, link, true) end
  local s = Store()
  if not s then return false, "none" end
  if (s.hmax or 0) < 1 then return false, "nohard" end
  local id = GameSR.ItemID(link)
  if not id then return false, "item" end
  local me = ns.PlayerName()
  if s.hard[id] then return false, ns.Names.Same(s.hard[id], me) and "twice" or "hard" end
  for key, rec in pairs(s.res) do
    if key ~= ns.Names.Key(me) then
      for _, item in ipairs(rec.items) do
        if item == id then return false, "taken" end
      end
    end
  end
  local ids = GameSR.MineHard(nil, true)
  if #ids >= s.hmax then return false, "hardfull" end
  ids[#ids + 1] = id
  return SetMineHard(ids)
end

function GameSR.RemoveHard(id)
  local lid = Pre()
  if lid then return ns.GameSRPre.Remove(lid, id, true) end
  local ids = {}
  for _, have in ipairs(GameSR.MineHard(nil, true)) do
    if have ~= id then ids[#ids + 1] = have end
  end
  return SetMineHard(ids)
end

local GROUP = ns.GameDKP.GROUP

function GROUP.SRS(d, sender)
  if type(d.i) ~= "string" or type(d.r) ~= "table" then return end
  if not ns.Names.Same(sender, d.h) then return end
  -- only an officer's reserves count (as for the loot sessions)
  if not ns.GameDKP.demo and not ns.Roster.IsOfficer(sender) and not ns.Names.Same(sender, ns.PlayerName()) then return end
  if ns.Names.Same(sender, ns.PlayerName()) then return end -- (the own state is already here)
  local res = {}
  for _, pair in ipairs(d.r) do
    local name, items = pair[1], pair[2]
    if type(name) == "string" and type(items) == "table" then
      local clean = {}
      for _, id in ipairs(items) do
        if type(id) == "number" and #clean < MAX_RES then clean[#clean + 1] = id end
      end
      res[ns.Names.Key(name)] = { name = name, items = clean }
    end
  end
  local hard, given = {}, {}
  for _, pair in ipairs(type(d.hd) == "table" and d.hd or {}) do
    if type(pair[1]) == "number" and type(pair[2]) == "string" then
      hard[pair[1]] = pair[2]
      if pair[3] == 1 then given[pair[1]] = true end
    end
  end
  local was = Store()
  SetState({ id = d.i, host = sender, label = type(d.l) == "string" and d.l:sub(1, LABEL_MAX) or "",
    max = math.max(1, math.min(MAX_RES, tonumber(d.m) or 1)), hmax = math.max(0, math.min(MAX_HARD, tonumber(d.hm) or 0)),
    open = d.o == true, ts = tonumber(d.ts) or ns.Now(),
    res = res, hard = hard, given = given })
  -- newly opened: the window comes up (unless switched off)
  if (not was or was.id ~= d.i) and d.o == true and ns.Settings().srAutoOpen ~= false and ns.UI.SoftRes then
    ns.UI.SoftRes.Show()
  end
end

function GROUP.SRE(d, sender)
  local s = Store()
  if s and s.id == d.i and ns.Names.Same(sender, s.host) then SetState(nil) end
end

function GROUP.SRQ(_, sender)
  local s = Store()
  if s and GameSR.IsHost() and not ns.Names.Same(sender, ns.PlayerName()) then Broadcast() end
end

function GROUP.SRR(d, sender)
  local s = Store()
  if not s or not GameSR.IsHost() or d.i ~= s.id or type(d.it) ~= "table" then return end
  if not s.open then
    Broadcast() -- (their copy goes back to what counts)
    return
  end
  local name = ns.Names.Normalize(sender)
  local m = ns.Roster.Find(name)
  if m then name = m.name end
  -- (hard ones first: the soft list may still hold the item that became a hard reserve)
  if type(d.hd) == "table" then PutHard(name, d.hd) end
  Put(name, d.it)
end

-- demo ------------------------------------------------------------------------------------------------
-- The DKP demo's invented raiders (Game/DKPDemo.lua) reserve its loot: each one or two of the items,
-- one item hard reserved; the player is the host and reserves by hand. Nothing leaves this client.
-- Off with the DKP demo, or /ugm sr demo again.

function GameSR.Demo()
  local Demo = ns.GameDKPDemo
  local s = Store()
  if s and s.demo then
    GameSR.DemoOff()
    if Demo.On() then Demo.Toggle() end
    return
  end
  if not Demo.On() then Demo.Toggle() end
  if not Demo.On() then return end -- (officers only)
  local items, people = Demo.ITEMS, Demo.PEOPLE
  s = { id = "demo", host = ns.PlayerName(), label = "Demo", max = 2, open = true, ts = ns.Now(), demo = true,
    res = {}, hard = {} }
  local hardItem = items[math.random(#items)][1]
  s.hard[hardItem] = people[math.random(#people)][1]
  for _, person in ipairs(people) do
    if math.random() < 0.8 then
      local picks = {}
      for _ = 1, math.random(1, 2) do
        local id = items[math.random(#items)][1]
        if id ~= hardItem and id ~= picks[1] then picks[#picks + 1] = id end
      end
      if #picks > 0 then s.res[ns.Names.Key(person[1])] = { name = person[1], items = picks } end
    end
  end
  SetState(s)
  ns.Print(L().RES_DEMO_ON)
  if ns.UI.SoftRes then ns.UI.SoftRes.Show() end
end

-- whether the soft reserve demo runs
function GameSR.DemoOn()
  local s = Store()
  return s ~= nil and s.demo ~= nil and s.demo ~= false
end

function GameSR.DemoOff()
  local s = Store()
  if s and s.demo then
    SetState(nil)
    ns.Print(L().RES_DEMO_OFF)
  end
end

-- events ----------------------------------------------------------------------------------------------

local frame = ns.CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_WHISPER")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
local redrawPending = false
local wasInGroup
frame:SetScript("OnEvent", function(_, event, text, sender)
  if event == "GET_ITEM_INFO_RECEIVED" then
    -- an item asked for came in: its name once, a moment later (many come at once)
    if requested[tonumber(text)] and not redrawPending then
      redrawPending = true
      C_Timer.After(0.3, function()
        redrawPending = false
        ns.Fire("SOFTRES")
      end)
    end
  elseif event == "CHAT_MSG_WHISPER" then
    ns.SafeCall(OnWhisper, text, sender)
  elseif event == "PLAYER_LOGIN" then
    local s = Store()
    if s and s.demo then SetState(nil) end -- (the demo ends with the session)
    C_Timer.After(8, function()
      if IsInGroup and IsInGroup() and not GameSR.IsHost() then Send("SRQ", {}, "GROUP") end
      if GameSR.IsHost() then Broadcast() end
    end)
  else
    local inGroup = IsInGroup and IsInGroup()
    -- joined a group: ask whether reserves are open; the host tells newcomers
    if inGroup and not wasInGroup and not GameSR.IsHost() then
      C_Timer.After(3, function() Send("SRQ", {}, "GROUP") end)
    end
    -- out of the group: someone else's reserves are over for this player
    if not inGroup and wasInGroup and Store() and not GameSR.IsHost() then SetState(nil) end
    wasInGroup = inGroup
  end
end)
