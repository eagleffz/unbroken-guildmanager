-- Soft reserves: the loot system the officers can pick in the Management tab instead of the DKP auctions
-- (config.system == "sr", Core/DKP.lua). The idea follows the addon LootReserve (by Anonomit, MIT
-- licence); the code here is UnbrokenGM's own.
--   A host (an officer, usually the loot master) opens the reserves for the raid. Everyone reserves up to
--   config.srMax items: in the reserve window (UI/SoftResWindow.lua) by item link, or without UnbrokenGM
--   by whispering the host "!sr <item link>" ("!sr" alone lists them, "!sr cancel" takes them back).
--   The host locks the reserves before the pull and ends them after the raid.
--   When a reserved item drops, the loot master window (UI/DKPWindows.lua) puts it up for a roll among
--   those of the group who reserved it; an item nobody reserved: a free roll. Rolled items cost no DKP.
-- The host's state is the truth; everyone in the group gets a copy:
--   GameSR.state = { id, host, label, max, open, ts, res = { [charKey] = { name, items = { itemID, ... } } } }
--   kept in ns.Settings().srState (a reload keeps it)
-- On the group channel of the DKP messages (Game/DKP.lua Send / GROUP):
--   SRS { i, h, l, m, o, ts, r = { { n, { ids } }, ... } }  the host's state (on every change, on asking)
--   SRQ {}                                                    "are reserves open?" (after a reload, joining)
--   SRR { i, it = { ids } }  (whisper to the host)            a player's reserves, all of them
--   SRE { i }                                                 the reserves are over
local _, ns = ...

local GameSR = {}
ns.GameSR = GameSR

local MAX_RES = 10       -- the most reserves the setting allows
local SEND_DELAY = 1     -- seconds the host gathers changes before it sends the state again
local LABEL_MAX = 60

local function L() return ns.L end

-- whether the guild uses soft reserves (the officers' switch, Management tab)
function GameSR.Enabled()
  return ns.GameDKP.Config().system == "sr"
end

function GameSR.Max()
  return math.max(1, math.min(MAX_RES, ns.GameDKP.Config().srMax or 1))
end

local function Store()
  local settings = ns.Settings()
  local s = settings.srState
  if type(s) ~= "table" or type(s.res) ~= "table" then return nil end
  return s
end

function GameSR.State() return Store() end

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

-- an item's link (from the game's cache; a plain one while the client has not loaded it)
function GameSR.Link(id)
  local info = (C_Item and rawget(C_Item, "GetItemInfo")) or rawget(_G, "GetItemInfo")
  local name, link
  if info then
    local ok, n, l = pcall(info, id)
    if ok then name, link = n, l end
  end
  return link or ("[" .. (name or ("item:" .. tostring(id))) .. "]")
end

-- The reserves of a character: { itemID, ... }
function GameSR.Mine(name)
  local s = Store()
  local rec = s and s.res[ns.Names.Key(name or ns.PlayerName())]
  return rec and rec.items or {}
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

-- Every reserved item: { { id, names = { ... } }, ... } by name of the item
function GameSR.ByItem()
  local s = Store()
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
  return { i = s.id, h = s.host, l = s.label, m = s.max, o = s.open, ts = s.ts, r = r }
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

function GameSR.Start(label)
  if not ns.GameDKP.CanEdit() then return false, "rights" end
  label = type(label) == "string" and label:gsub("[|%c]", ""):sub(1, LABEL_MAX) or ""
  local s = { id = ("%x%x"):format(math.random(0, 65535), ns.Now() % 65536), host = ns.PlayerName(), label = label,
    max = GameSR.Max(), open = true, ts = ns.Now(), res = {} }
  SetState(s)
  Send("SRS", Packed(s), "GROUP")
  Announce(L().RES_SAY_OPEN:format(label ~= "" and (label .. ": ") or "", s.max, (s.host:match("^[^-]+"))))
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
    if id and id > 0 and id == math.floor(id) and #clean < s.max then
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
  local id = GameSR.ItemID(link)
  if not id then return false, "item" end
  local items = {}
  for _, have in ipairs(GameSR.Mine()) do items[#items + 1] = have end
  local s = Store()
  if s and #items >= s.max then return false, "full" end
  items[#items + 1] = id
  return GameSR.SetMine(items)
end

function GameSR.Remove(index)
  local items = {}
  for i, have in ipairs(GameSR.Mine()) do
    if i ~= index then items[#items + 1] = have end
  end
  return GameSR.SetMine(items)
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
  local was = Store()
  SetState({ id = d.i, host = sender, label = type(d.l) == "string" and d.l:sub(1, LABEL_MAX) or "",
    max = math.max(1, math.min(MAX_RES, tonumber(d.m) or 1)), open = d.o == true, ts = tonumber(d.ts) or ns.Now(), res = res })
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
  Put(sender, d.it)
end

-- events ----------------------------------------------------------------------------------------------

local frame = ns.CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_WHISPER")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
local wasInGroup
frame:SetScript("OnEvent", function(_, event, text, sender)
  if event == "CHAT_MSG_WHISPER" then
    ns.SafeCall(OnWhisper, text, sender)
  elseif event == "PLAYER_LOGIN" then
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
