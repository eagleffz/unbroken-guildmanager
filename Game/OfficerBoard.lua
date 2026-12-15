-- The officers' message board: short messages from the officers to the whole guild, shown on the player
-- dashboard (UI/Dashboard.lua). Everyone reads them, officers write and take them down.
--   guild.dkp.board = { [id] = { t = text ("" taken down), ts, by } }, kept on a DKP wipe
--     id: "<author key>-<ts of the first version>"; a taken down message stays as an empty record so the
--     removal travels like any change, and goes for good after KEEP_GONE days.
--   Shared on the DKP channel (Game/DKP.lua): DSUM carries mb = { t, n }; DBRD { l = { {k, t, ts, by}, ... } }
--   Taken from officers only (by the author's rank); the newest version of a message wins.
local _, ns = ...

local Board = {}
ns.GameBoard = Board

Board.TEXT_MAX = 300
Board.KEEP = 30          -- messages kept, the newest
Board.KEEP_GONE = 30 * 86400
local BATCH = 6

local function Store(data)
  if not data then return nil end
  if type(data.board) ~= "table" then data.board = {} end
  return data.board
end

local function All() return Store(ns.GameDKP.Data()) or {} end

-- Text as it may be stored: no escape codes, line breaks as spaces, trimmed, at most TEXT_MAX characters
local function Clean(text)
  if ns.GameFields and ns.GameFields.Clean then return ns.GameFields.Clean(text, Board.TEXT_MAX) end
  if type(text) ~= "string" then return nil end
  return text:gsub("[|%c]", " "):match("^%s*(.-)%s*$"):sub(1, Board.TEXT_MAX)
end

function Board.MayPost()
  if ns.GameDKP.demo then return true end
  return ns.Roster.IsOfficer(ns.PlayerName()) == true
end

-- The messages that show, newest first: { { id, text, ts, by, first }, ... }
function Board.List()
  local list = {}
  for id, rec in pairs(All()) do
    if type(rec) == "table" and rec.t ~= "" then
      local first = tonumber(id:match("%-(%d+)$")) or rec.ts
      list[#list + 1] = { id = id, text = rec.t, ts = rec.ts, by = rec.by, first = first }
    end
  end
  table.sort(list, function(a, b)
    if a.first ~= b.first then return a.first > b.first end
    return a.id > b.id
  end)
  return list
end

-- Drops what is too old: taken down messages after KEEP_GONE, and beyond the KEEP newest
local function Prune(all)
  local now = ns.Now()
  local shown = {}
  for id, rec in pairs(all) do
    if type(rec) ~= "table" then
      all[id] = nil
    elseif rec.t == "" then
      if now - rec.ts > Board.KEEP_GONE then all[id] = nil end
    else
      shown[#shown + 1] = { id = id, ts = tonumber(id:match("%-(%d+)$")) or rec.ts }
    end
  end
  if #shown > Board.KEEP then
    table.sort(shown, function(a, b) return a.ts > b.ts end)
    for i = Board.KEEP + 1, #shown do all[shown[i].id] = nil end
  end
end

local function Put(id, text)
  local all = Store(ns.GameDKP.Data())
  if not all then return false, "member" end
  if not Board.MayPost() then return false, "rights" end
  local old = all[id]
  local rec = { t = text, by = ns.PlayerName(), ts = math.max(ns.Now(), (old and old.ts or 0) + 1) }
  all[id] = rec
  Prune(all)
  ns.Fire("BOARD")
  ns.GameDKP.Send("DBRD", { l = { { k = id, t = rec.t, ts = rec.ts, by = rec.by } } }, "GUILD")
  return true
end

-- A new message from the player (an officer)
function Board.Post(text)
  text = Clean(text or "")
  if not text or text == "" then return false, "empty" end
  local ts = ns.Now()
  return Put(ns.Names.Key(ns.PlayerName()) .. "-" .. ts, text)
end

-- Takes a message down (any officer)
function Board.Remove(id)
  if type(id) ~= "string" or not All()[id] then return false end
  return Put(id, "")
end

-- The newest message the player has not seen yet (for the dashboard's mark), or nil
function Board.Unseen()
  local seen = tonumber(ns.Settings().boardSeen) or 0
  local newest = Board.List()[1]
  if newest and newest.first > seen and not ns.Names.Same(newest.by, ns.PlayerName()) then return newest end
  return nil
end

function Board.MarkSeen()
  local newest = Board.List()[1]
  if newest then ns.Settings().boardSeen = math.max(tonumber(ns.Settings().boardSeen) or 0, newest.first) end
end

-- sync ------------------------------------------------------------------------------------------------

local function Validate(raw, now)
  if type(raw) ~= "table" or type(raw.t) ~= "string" or type(raw.k) ~= "string" then return nil end
  if #raw.k > 80 or not raw.k:match("^.+%-%d+$") then return nil end
  if type(raw.ts) ~= "number" or raw.ts <= 0 or raw.ts ~= math.floor(raw.ts) or raw.ts > now + 86400 then return nil end
  if type(raw.by) ~= "string" or raw.by == "" or #raw.by > 60 then return nil end
  local t = Clean(raw.t)
  if not t then return nil end
  return raw.k, { t = t, ts = raw.ts, by = raw.by }
end

local function Newer(a, b)
  if not b then return true end
  if a.ts ~= b.ts then return a.ts > b.ts end
  return a.by > b.by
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
  summary.mb = { t = t, n = n }
end)

table.insert(ns.GameDKP.summaryReaders, function(d, _, data)
  local mt, mn = Digest(Store(data))
  local theirs = type(d.mb) == "table" and d.mb or {}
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
        batch[#batch + 1] = { k = key, t = rec.t, ts = rec.ts, by = rec.by }
        if #batch == BATCH then
          ns.GameDKP.Send("DBRD", { l = batch }, "GUILD")
          batch = {}
        end
      end
    end
    if #batch > 0 then ns.GameDKP.Send("DBRD", { l = batch }, "GUILD") end
  end)
end)

ns.GameDKP.SYNC.DBRD = function(d)
  local all = Store(ns.GameDKP.RealData())
  if not all or type(d.l) ~= "table" then return end
  local taken, fresh = false, nil
  for i, raw in ipairs(d.l) do
    if i > 30 then break end
    local key, rec = Validate(raw, ns.Now())
    if key and Newer(rec, all[key]) and ns.Roster.IsOfficer(rec.by) == true then
      if not all[key] and rec.t ~= "" then fresh = rec end
      all[key] = rec
      taken = true
    end
  end
  if not taken then return end
  Prune(all)
  if ns.GameDKP.demo then return end
  ns.Fire("BOARD")
  -- a new message: a line in the chat (one per batch, the newest), not for old ones caught up on later
  if fresh and ns.Now() - fresh.ts < 3600 and not ns.Names.Same(fresh.by, ns.PlayerName()) then
    ns.Print(ns.L.BOARD_NEW_LINE:format(fresh.by, fresh.t))
  end
end

-- read receipts -----------------------------------------------------------------------------------------
-- Every player marks a message as read (the popup, UI/BoardPopup.lua); the officers see who read it.
--   guild.dkp.boardRead = { ["<message id>#<name key>"] = { k, by = the reader, ts } }
--   DSUM mr = { t, n }; DBRR { r = { Read, ... } }. A receipt is taken for a message that exists, from its
--   reader's own name in the key (any member may pass it on); receipts of messages gone are dropped.

local function Reads(data)
  if not data then return nil end
  if type(data.boardRead) ~= "table" then data.boardRead = {} end
  return data.boardRead
end

local function ValidRead(raw)
  if type(raw) ~= "table" or type(raw.k) ~= "string" or #raw.k > 160 or type(raw.by) ~= "string" then return nil end
  if type(raw.ts) ~= "number" or raw.ts <= 0 or raw.ts ~= math.floor(raw.ts) or raw.ts > ns.Now() + 86400 then return nil end
  local id, key = raw.k:match("^(.+%-%d+)#(.+)$")
  if not id or #raw.by > 60 or key ~= ns.Names.Key(raw.by) then return nil end
  return { k = raw.k, by = raw.by, ts = raw.ts }, id
end

-- whether the player has read message id
function Board.IsRead(id, name)
  local all = Reads(ns.GameDKP.Data()) or {}
  return all[id .. "#" .. ns.Names.Key(name or ns.PlayerName())] ~= nil
end

-- The messages the player has not marked as read yet, oldest first (not the own ones, not older than KEEP_GONE)
function Board.Unread()
  local out = {}
  local me = ns.PlayerName()
  for _, msg in ipairs(Board.List()) do
    if not ns.Names.Same(msg.by, me) and not Board.IsRead(msg.id) and ns.Now() - msg.first < Board.KEEP_GONE then
      table.insert(out, 1, msg)
    end
  end
  return out
end

-- Marks message id as read by the player and tells the guild
function Board.MarkRead(id)
  local data = ns.GameDKP.RealData()
  local all = Reads(data)
  if not all or type(id) ~= "string" or not Store(data)[id] then return false end
  local me = ns.PlayerName()
  local rec = { k = id .. "#" .. ns.Names.Key(me), by = me, ts = ns.Now() }
  all[rec.k] = rec
  Board.MarkSeen()
  ns.Fire("BOARD")
  if not ns.GameDKP.demo then ns.GameDKP.Send("DBRR", { r = { rec } }, "GUILD") end
  return true
end

-- Who read message id: { { name, ts }, ... } by time, and who of the guild's members has not (yet)
function Board.Readers(id)
  local read, seen = {}, {}
  local prefix = id .. "#"
  for k, rec in pairs(Reads(ns.GameDKP.Data()) or {}) do
    if type(rec) == "table" and k:sub(1, #prefix) == prefix then
      read[#read + 1] = { name = rec.by, ts = rec.ts }
      seen[ns.Names.Key(rec.by)] = true
    end
  end
  table.sort(read, function(a, b) return a.ts < b.ts end)
  local open = {}
  local msg = Store(ns.GameDKP.Data())[id]
  for _, m in ipairs(ns.Roster.Members and ns.Roster.Members() or {}) do
    if not seen[ns.Names.Key(m.name)] and not (msg and ns.Names.Same(m.name, msg.by)) then open[#open + 1] = m end
  end
  table.sort(open, function(a, b) return a.name < b.name end)
  return read, open
end

local function DropGone(data)
  local reads, board = Reads(data), Store(data)
  for k in pairs(reads) do
    local id = type(k) == "string" and k:match("^(.+%-%d+)#")
    local msg = id and board[id]
    if not msg or msg.t == "" then reads[k] = nil end
  end
end

local lastReadOffer = -math.huge

table.insert(ns.GameDKP.summaryParts, function(summary, data)
  local t, n = Digest(Reads(data))
  summary.mr = { t = t, n = n }
end)

table.insert(ns.GameDKP.summaryReaders, function(d, _, data)
  local reads = Reads(data)
  if not reads then return end
  local mt, mn = Digest(reads)
  local theirs = type(d.mr) == "table" and d.mr or {}
  local tt, tn = tonumber(theirs.t) or 0, tonumber(theirs.n) or 0
  if mt == tt and mn == tn then return end
  if tt > mt or (tt == mt and tn > mn) then
    C_Timer.After(math.random(2, 6), function() ns.GameDKP.SendSummary() end)
    return
  end
  if GetTime() - lastReadOffer < 20 then return end
  lastReadOffer = GetTime()
  C_Timer.After(1 + math.random() * 4, function()
    local now = Reads(ns.GameDKP.RealData())
    if not now then return end
    local batch = {}
    for _, rec in pairs(now) do
      if type(rec) == "table" and type(rec.ts) == "number" and (rec.ts > tt or mt == tt) then
        batch[#batch + 1] = rec
        if #batch == 10 then
          ns.GameDKP.Send("DBRR", { r = batch }, "GUILD")
          batch = {}
        end
      end
    end
    if #batch > 0 then ns.GameDKP.Send("DBRR", { r = batch }, "GUILD") end
  end)
end)

ns.GameDKP.SYNC.DBRR = function(d)
  local data = ns.GameDKP.RealData()
  local reads, board = Reads(data), Store(data)
  if not reads or type(d.r) ~= "table" then return end
  local taken = false
  for i, raw in ipairs(d.r) do
    if i > 40 then break end
    local rec, id = ValidRead(raw)
    local msg = id and board[id]
    if rec and msg and msg.t ~= "" and not reads[rec.k] then
      reads[rec.k] = rec
      taken = true
    end
  end
  if taken then
    DropGone(data)
    if not ns.GameDKP.demo then ns.Fire("BOARD") end
  end
end
