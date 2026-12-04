-- Twinks set by hand: every player says which of their characters is the main and which are twinks,
-- officers can do it for anyone. These links come before the automatic ones (Core/Family.lua: shared
-- character lists, the account's characters, guild notes). DKP stay with each character.
--   Stored with the DKP data (guild.dkp.twinks = { [charKey] = Link }), kept on a full wipe; shared on the
--   DKP channel (Game/DKP.lua):
--     DSUM carries tw = { t = newest ts, n = count }
--     DTWK {l = { {k = charKey, s, m, ts, by}, ... }}   links (new ones right away, newer ones on a summary)
-- Who may set the link of a character:
--   * the character itself, and the other characters its player shares as theirs (guild.families)
--   * the main a twink is set to ("X is my twink"), and the main it had to let it go
--   * officers, for anyone
local _, ns = ...
local Family = ns.Family

local GameTwinks = {}
ns.GameTwinks = GameTwinks

local BATCH = 15

local version = 0
GameTwinks.version = 0

local function Store(data)
  if not data then return nil end
  if type(data.twinks) ~= "table" then data.twinks = {} end
  return data.twinks
end

-- The links of the guild: { [key] = Link } (in demo mode the demo's, which start empty)
function GameTwinks.Links()
  return Store(ns.GameDKP.Data()) or {}
end

local function Changed()
  version = version + 1
  GameTwinks.version = version
  ns.Fire("FAMILY")
  ns.Fire("TWINKS")
end

-- Whether a and b are characters of one player by what UnbrokenGM users share (FAM, Game/Sync.lua), or
-- of this account
local function SameAccount(a, b)
  local ka, kb = ns.Names.Key(a), ns.Names.Key(b)
  if ka == kb then return true end
  local guild = ns.GuildData()
  for owner, rec in pairs(guild and type(guild.families) == "table" and guild.families or {}) do
    if type(rec) == "table" and type(rec.chars) == "table" then
      local hasA, hasB = owner == ka, owner == kb
      for _, name in ipairs(rec.chars) do
        local key = ns.Names.Key(name)
        if key == ka then hasA = true end
        if key == kb then hasB = true end
      end
      if hasA and hasB then return true end
    end
  end
  local own = ns.DB() and ns.DB().ownChars
  if type(own) == "table" and own[ka] ~= nil and own[kb] ~= nil then
    return Family.Player(own, ka) == Family.Player(own, kb)
  end
  return false
end
GameTwinks.SameAccount = SameAccount

-- Whether author may give character key the link (old: the link it has now)
local function MaySet(author, key, link, old)
  if ns.GameDKP.demo then return true end
  if ns.Roster.IsOfficer(author) == true then return true end
  local authorKey = ns.Names.Key(author)
  if authorKey == key or SameAccount(author, key) then return true end
  -- the main it is set to, or the main it had (letting it go)
  if link.s == "alt" and ns.Names.Key(link.m) == authorKey then return true end
  if type(old) == "table" and old.s == "alt" and ns.Names.Key(old.m) == authorKey then return true end
  return false
end

-- Whether the player may set the link of character name to kind s (with main for "alt")
function GameTwinks.MaySet(name, s, main)
  local key = ns.Names.Key(name)
  return MaySet(ns.PlayerName(), key, { s = s, m = main }, GameTwinks.Links()[key])
end

-- The main of every member, with the links set by hand: { [key] = mainKey }. Worked out once until the
-- members, the families or the links change (the member list asks for every row).
local mainsCache, mainsLinks
function GameTwinks.Mains()
  local links = GameTwinks.Links()
  -- (demo mode on or off: other links)
  if mainsCache and mainsLinks == links then return mainsCache end
  local guild, db = ns.GuildData(), ns.DB()
  mainsCache = Family.Mains(ns.Roster.Members(), guild and guild.families, db and db.ownChars, links)
  mainsLinks = links
  return mainsCache
end
for _, event in ipairs({ "ROSTER", "FAMILY", "TWINKS", "GUILD" }) do
  ns.On(event, function() mainsCache = nil end)
end

-- A name from a key ("ran fred" -> "Ran Fred"), for characters outside the guild known by key only
local function Pretty(key)
  return (key:gsub("(%S)(%S*)", function(first, rest) return first:upper() .. rest end))
end

-- A character's family: its main (a member), the twinks of that main in the guild ({ member, ... }, by
-- name), and its characters outside the guild: { { key, name, link = Link or nil, account = true or
-- nil }, ... }. Those outside are only shown (the automatic sources take only members); a twink set by
-- hand to the main is listed with its link, the other characters of this account (when the family is
-- the player's own) without one, ready to be set.
function GameTwinks.FamilyOf(name)
  local m = ns.Roster.Find(name)
  if not m then return nil, {}, {} end
  local mains = GameTwinks.Mains()
  local mainKey = mains[m.key] or m.key
  local main = ns.Roster.Find(mainKey) or m
  local twinks = {}
  for _, other in ipairs(ns.Roster.Members()) do
    if other.key ~= main.key and mains[other.key] == main.key then twinks[#twinks + 1] = other end
  end
  table.sort(twinks, function(a, b) return (a.name or "") < (b.name or "") end)

  local outside, listed = {}, {}
  local links = Family.ActiveLinks(GameTwinks.Links())
  for key, link in pairs(links) do
    if link.s == "alt" and ns.Names.Key(link.m) == main.key and not ns.Roster.Find(key) then
      outside[#outside + 1] = { key = key, name = link.n or Pretty(key), link = link }
      listed[key] = true
    end
  end
  -- the account's other characters: when the main is one of them (the player's own family)
  local own = ns.DB() and ns.DB().ownChars
  if type(own) == "table" and own[main.key] ~= nil then
    local player = Family.Player(own, main.key)
    for key in pairs(own) do
      if not listed[key] and not ns.Roster.Find(key) and not links[key] and Family.Player(own, key) == player then
        outside[#outside + 1] = { key = key, name = Pretty(key), account = true }
      end
    end
  end
  table.sort(outside, function(a, b) return a.name < b.name end)
  return main, twinks, outside
end

-- sending ---------------------------------------------------------------------------------------------

local function Wire(key, link)
  return { k = key, s = link.s, m = link.m, n = link.n, ts = link.ts, by = link.by }
end

local function SendLinks(list)
  local batch = {}
  for _, item in ipairs(list) do
    batch[#batch + 1] = item
    if #batch == BATCH then
      ns.GameDKP.Send("DTWK", { l = batch }, "GUILD")
      batch = {}
    end
  end
  if #batch > 0 then ns.GameDKP.Send("DTWK", { l = batch }, "GUILD") end
end

-- writing ---------------------------------------------------------------------------------------------

-- Sets the link of character name: s "alt" (twink of main), "main", "solo" or "auto". Returns true, or
-- false and why ("member", "main", "self", "rights"). A character outside the guild can be set as a
-- twink by hand (or taken back with "auto"); the link counts once it joins the guild. The main must be
-- in the guild.
function GameTwinks.Set(name, s, main)
  local data = ns.GameDKP.Data()
  local links = Store(data)
  if not links or not Family.LINK_KINDS[s] then return false, "member" end
  local m = ns.Roster.Find(name)
  local key, shown
  if m then
    key, shown = m.key, nil
  else
    local normal = ns.Names.Normalize(name or "")
    if normal == "" or #normal > 60 or normal:find("|", 1, true) then return false, "member" end
    if s ~= "alt" and s ~= "auto" then return false, "member" end
    key = ns.Names.Key(normal)
    shown = normal:gsub("^%l", string.upper)
  end
  if s == "alt" then
    local mm = main and ns.Roster.Find(main)
    if not mm then return false, "main" end
    if mm.key == key then return false, "self" end
    main = mm.name
  else
    main = nil
  end
  local old = links[key]
  local link = { s = s, m = main, n = shown or (type(old) == "table" and old.n) or nil, by = ns.PlayerName(),
    ts = math.max(ns.Now(), (type(old) == "table" and tonumber(old.ts) or 0) + 1) }
  if not MaySet(link.by, key, link, old) then return false, "rights" end
  links[key] = link
  Changed()
  ns.GameDKP.Send("DTWK", { l = { Wire(key, link) } }, "GUILD")
  return true, nil, m == nil
end

-- Makes character name a main: its own link "main"; a twink of it stays one
function GameTwinks.MakeMain(name) return GameTwinks.Set(name, "main") end

-- Adds character name as a twink of main's player: always to that player's one main (main typed may be a
-- twink), and twinks name had of its own move along (one main, n twinks: no twink of a twink).
-- Returns like Set.
function GameTwinks.AddAlt(name, main)
  local mm = main and ns.Roster.Find(main)
  if not mm then return false, "main" end
  local target = GameTwinks.FamilyOf(mm.name) or mm
  local m = ns.Roster.Find(name)
  if m and m.key == target.key then return false, "self" end
  -- its own twinks, before it moves (afterwards they are in the same family already)
  local moving = {}
  if m then
    local own, twinks = GameTwinks.FamilyOf(m.name)
    if own and own.key ~= target.key then
      if own.key ~= m.key then moving[#moving + 1] = own end
      for _, t in ipairs(twinks) do
        if t.key ~= target.key and t.key ~= m.key then moving[#moving + 1] = t end
      end
    end
  end
  local ok, why, outside = GameTwinks.Set(name, "alt", target.name)
  if not ok then return false, why end
  for _, t in ipairs(moving) do GameTwinks.Set(t.name, "alt", target.name) end
  return true, nil, outside
end

-- Makes character name the main of its player: it becomes "main", the old main and every other twink
-- (in the guild, and those outside set by hand) twinks of it. Returns true, or false and why.
function GameTwinks.SwitchMain(name)
  local m = ns.Roster.Find(name)
  if not m then return false, "member" end
  local main, twinks, outside = GameTwinks.FamilyOf(m.name)
  if not GameTwinks.MaySet(m.name, "main") then return false, "rights" end
  local ok, why = GameTwinks.Set(m.name, "main")
  if not ok then return false, why end
  if main.key ~= m.key then
    ok, why = GameTwinks.Set(main.name, "alt", m.name)
    if not ok then return false, why end
  end
  for _, t in ipairs(twinks) do
    if t.key ~= m.key then
      ok, why = GameTwinks.Set(t.name, "alt", m.name)
      if not ok then return false, why end
    end
  end
  for _, o in ipairs(outside) do
    if o.link then GameTwinks.Set(o.name, "alt", m.name) end
  end
  return true
end

-- sync ------------------------------------------------------------------------------------------------

local function Digest(links)
  local t, n = 0, 0
  for _, link in pairs(links) do
    if type(link) == "table" and type(link.ts) == "number" then
      n = n + 1
      if link.ts > t then t = link.ts end
    end
  end
  return t, n
end

local lastOffer = -math.huge

table.insert(ns.GameDKP.summaryParts, function(summary, data)
  local t, n = Digest(Store(data))
  summary.tw = { t = t, n = n }
end)

table.insert(ns.GameDKP.summaryReaders, function(d, _, data)
  local links = Store(data)
  local mt, mn = Digest(links)
  local theirs = type(d.tw) == "table" and d.tw or {}
  local tt, tn = tonumber(theirs.t) or 0, tonumber(theirs.n) or 0
  if mt == tt and mn == tn then return end
  if tt > mt or (tt == mt and tn > mn) then
    -- theirs is ahead: my summary, so they send
    C_Timer.After(math.random(2, 6), function() ns.GameDKP.SendSummary() end)
    return
  end
  -- mine is ahead: what they lack (newer than their newest; everything when only the count differs)
  if GetTime() - lastOffer < 20 then return end
  lastOffer = GetTime()
  C_Timer.After(1 + math.random() * 4, function()
    local now = Store(ns.GameDKP.RealData())
    if not now then return end
    local list = {}
    for key, link in pairs(now) do
      if type(link) == "table" and (link.ts > tt or mt == tt) then list[#list + 1] = Wire(key, link) end
    end
    SendLinks(list)
  end)
end)

ns.GameDKP.SYNC.DTWK = function(d, sender)
  local links = Store(ns.GameDKP.RealData())
  if not links or type(d.l) ~= "table" then return end
  local taken = false
  for i, raw in ipairs(d.l) do
    if i > 50 then break end
    local key = type(raw) == "table" and type(raw.k) == "string" and #raw.k <= 60 and raw.k or nil
    local link = key and Family.ValidateLink(raw, ns.Now())
    -- the author's right, judged here (a relayed link keeps its author)
    if link and Family.LinkNewer(link, links[key]) and MaySet(link.by, key, link, links[key]) then
      links[key] = link
      taken = true
    end
  end
  if taken and not ns.GameDKP.demo then Changed() end
end

-- the guild's members came in (rights can be checked now): the views anew
ns.On("ROSTER", function()
  if GameTwinks.rosterSeen then return end
  if #ns.Roster.Members() > 0 then
    GameTwinks.rosterSeen = true
    ns.Fire("FAMILY")
  end
end)
