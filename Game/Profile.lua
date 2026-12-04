-- The player profile: what each player tells the guild about themselves: the Discord name and the real name.
--   Stored with the DKP data (guild.dkp.profiles = { [mainKey] = Profile }), kept on a full wipe; one per
--   player, under the main of their family (Game/Twinks.lua). Profile = { d = Discord name ("" cleared), rn = real name (nil/"" none),
--   ts, by }. Shared on the DKP channel (Game/DKP.lua):
--     DSUM carries pf = { t = newest ts, n = count }
--     DPRF {l = { {k = mainKey, d, rn, ts, by}, ... }}
-- Who may set it: the player (any character of their family, by what the guild knows of it), officers
-- (to take a name out).
local _, ns = ...

local Profile = {}
ns.GameProfile = Profile

Profile.MAX_DISCORD = 40
Profile.MAX_REALNAME = 40
local BATCH = 15

local function Store(data)
  if not data then return nil end
  if type(data.profiles) ~= "table" then data.profiles = {} end
  return data.profiles
end

local function All() return Store(ns.GameDKP.Data()) or {} end

-- A Discord name as it may be stored: trimmed, no escape codes ("|"), no line breaks, at most MAX_DISCORD
function Profile.CleanDiscord(text)
  if type(text) ~= "string" then return nil end
  text = text:gsub("[|%c]", ""):match("^%s*(.-)%s*$")
  if #text > Profile.MAX_DISCORD then text = text:sub(1, Profile.MAX_DISCORD) end
  return text
end

-- A real name as it may be stored: like a Discord name, at most MAX_REALNAME bytes, no broken last character
function Profile.CleanRealName(text)
  if type(text) ~= "string" then return nil end
  text = text:gsub("[|%c]", " "):match("^%s*(.-)%s*$")
  if #text > Profile.MAX_REALNAME then
    text = text:sub(1, Profile.MAX_REALNAME):gsub("[\192-\255][\128-\191]*$", function(tail)
      local need = (tail:byte(1) >= 240 and 4) or (tail:byte(1) >= 224 and 3) or 2
      return #tail == need and tail or ""
    end)
  end
  return text
end

local function Validate(raw, now)
  if type(raw) ~= "table" or type(raw.k) ~= "string" or raw.k == "" or #raw.k > 60 then return nil end
  if type(raw.ts) ~= "number" or raw.ts <= 0 or raw.ts ~= math.floor(raw.ts) or raw.ts > now + 86400 then return nil end
  if type(raw.by) ~= "string" or raw.by == "" or #raw.by > 60 then return nil end
  local d = Profile.CleanDiscord(raw.d)
  if not d then return nil end
  local rn = raw.rn ~= nil and Profile.CleanRealName(raw.rn) or nil
  return raw.k, { d = d, rn = rn ~= "" and rn or nil, ts = raw.ts, by = raw.by }
end

local function Newer(a, b)
  if not b then return true end
  if a.ts ~= b.ts then return a.ts > b.ts end
  return a.by > b.by
end

-- The key a character's profile is kept under: its family's main
local function MainKey(name)
  local key = ns.Names.Key(name)
  local mains = ns.GameTwinks.Mains()
  return mains[key] or key
end
Profile.MainKey = MainKey

-- Whether author may set the profile kept under mainKey
local function MaySet(author, mainKey)
  if ns.GameDKP.demo then return true end
  if ns.Roster.IsOfficer(author) == true then return true end
  if MainKey(author) == mainKey or ns.Names.Key(author) == mainKey then return true end
  return ns.GameTwinks.SameAccount(author, mainKey)
end

-- The Discord name of a character's player, nil when none is known
function Profile.Discord(name)
  if not name then return nil end
  local all = All()
  local rec = all[MainKey(name)] or all[ns.Names.Key(name)]
  return rec and rec.d ~= "" and rec.d or nil
end

-- The real name of a character's player, nil when none is known
function Profile.RealName(name)
  if not name then return nil end
  local all = All()
  local rec = all[MainKey(name)] or all[ns.Names.Key(name)]
  return rec and rec.rn and rec.rn ~= "" and rec.rn or nil
end

-- The profile record of the player (for "set by")
function Profile.Record(name)
  local all = All()
  return all[MainKey(name)] or all[ns.Names.Key(name)]
end

-- (the player's own)
function Profile.Mine()
  return All()[MainKey(ns.PlayerName())]
end

-- Sets the player's Discord name ("" or nil clears it). Returns true, or false and why.
function Profile.SetDiscord(text, forName)
  local data = ns.GameDKP.Data()
  local all = Store(data)
  if not all then return false, "member" end
  local name = forName or ns.PlayerName()
  local key = MainKey(name)
  local author = ns.PlayerName()
  if not MaySet(author, key) then return false, "rights" end
  local old = all[key]
  local rec = { d = Profile.CleanDiscord(text or "") or "", rn = old and old.rn or nil, by = author,
    ts = math.max(ns.Now(), (old and old.ts or 0) + 1) }
  all[key] = rec
  ns.Fire("PROFILE")
  ns.GameDKP.Send("DPRF", { l = { { k = key, d = rec.d, rn = rec.rn, ts = rec.ts, by = rec.by } } }, "GUILD")
  return true
end

-- Sets the player's real name ("" or nil clears it); the Discord name stays. Returns true, or false and why.
function Profile.SetRealName(text, forName)
  local all = Store(ns.GameDKP.Data())
  if not all then return false, "member" end
  local name = forName or ns.PlayerName()
  local key = MainKey(name)
  local author = ns.PlayerName()
  if not MaySet(author, key) then return false, "rights" end
  local old = all[key]
  local rn = Profile.CleanRealName(text or "") or ""
  local rec = { d = old and old.d or "", rn = rn ~= "" and rn or nil, by = author,
    ts = math.max(ns.Now(), (old and old.ts or 0) + 1) }
  all[key] = rec
  ns.Fire("PROFILE")
  -- (rn "" on the wire: taken out)
  ns.GameDKP.Send("DPRF", { l = { { k = key, d = rec.d, rn = rec.rn or "", ts = rec.ts, by = rec.by } } }, "GUILD")
  return true
end

-- sync ------------------------------------------------------------------------------------------------

local function Digest(all)
  local t, n = 0, 0
  for _, rec in pairs(all) do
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
  summary.pf = { t = t, n = n }
end)

table.insert(ns.GameDKP.summaryReaders, function(d, _, data)
  local mt, mn = Digest(Store(data))
  local theirs = type(d.pf) == "table" and d.pf or {}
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
        batch[#batch + 1] = { k = key, d = rec.d, rn = rec.rn, ts = rec.ts, by = rec.by }
        if #batch == BATCH then
          ns.GameDKP.Send("DPRF", { l = batch }, "GUILD")
          batch = {}
        end
      end
    end
    if #batch > 0 then ns.GameDKP.Send("DPRF", { l = batch }, "GUILD") end
  end)
end)

ns.GameDKP.SYNC.DPRF = function(d)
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
  if taken and not ns.GameDKP.demo then ns.Fire("PROFILE") end
end

-- primary spec -----------------------------------------------------------------------------------------
-- The spec a player names as the main one of a character (the "My chars" tab). It goes before what the
-- talents say wherever UnbrokenGM shows or uses a spec (GameGear.SpecFor: the spec column, the tooltip,
-- raid roles, the gear's stat weights). Per character, not per player:
--   guild.dkp.specs = { [charKey] = { s = choice ("" cleared), ts, by } }, kept on a DKP wipe
--   choice: the talent tree "1".."3"; a druid's feral tree as "2c" (cat, damage) or "2b" (bear, tank)
--   DSUM carries ps = { t, n }; DSPC { l = { {k, s, ts, by}, ... } }
-- Who may set it: the character's player (its family or account), officers.

local CHOICE_OK = { ["1"] = true, ["2"] = true, ["3"] = true, ["2c"] = true, ["2b"] = true }

local function SpecStore(data)
  if not data then return nil end
  if type(data.specs) ~= "table" then data.specs = {} end
  return data.specs
end

local function AllSpecs() return SpecStore(ns.GameDKP.Data()) or {} end

-- The choices of a class, in order: { { value, tree, spec, label } }
function Profile.SpecChoices(classFile)
  local trees = ns.StatWeights.TREES[classFile]
  if not trees then return {} end
  local list = {}
  for tree = 1, 3 do
    local name = ns.GameTalents and ns.GameTalents.TreeName(classFile, tree) or ns.L.SPEC_TREE_N:format(tree)
    if classFile == "DRUID" and tree == 2 then
      list[#list + 1] = { value = "2c", tree = 2, spec = "DRUID_CAT", label = ns.L.TALENT_CAT:format(name) .. " - " .. ns.L.SPEC_DPS }
      list[#list + 1] = { value = "2b", tree = 2, spec = "DRUID_BEAR", label = ns.L.TALENT_BEAR:format(name) .. " - " .. ns.L.SPEC_TANK }
    else
      list[#list + 1] = { value = tostring(tree), tree = tree, spec = trees[tree], label = name }
    end
  end
  return list
end

-- The spec key and tree of a choice for a class, nil for none (a druid's plain "2" is the feral tree, its
-- form by the talents)
function Profile.SpecOfChoice(classFile, choice)
  if type(choice) ~= "string" or not CHOICE_OK[choice] then return nil end
  local trees = ns.StatWeights.TREES[classFile]
  if not trees then return nil end
  if choice == "2c" or choice == "2b" then
    if classFile ~= "DRUID" then return nil end
    return choice == "2c" and "DRUID_CAT" or "DRUID_BEAR", 2
  end
  local tree = tonumber(choice)
  return trees[tree], tree
end

-- The chosen spec of a character: choice, or nil
function Profile.Spec(name)
  if not name then return nil end
  local rec = AllSpecs()[ns.Names.Key(name)]
  return rec and rec.s ~= "" and rec.s or nil
end

local function ValidateSpec(raw, now)
  if type(raw) ~= "table" or type(raw.k) ~= "string" or raw.k == "" or #raw.k > 60 then return nil end
  if type(raw.ts) ~= "number" or raw.ts <= 0 or raw.ts ~= math.floor(raw.ts) or raw.ts > now + 86400 then return nil end
  if type(raw.by) ~= "string" or raw.by == "" or #raw.by > 60 then return nil end
  if raw.s ~= "" and not CHOICE_OK[raw.s] then return nil end
  return raw.k, { s = raw.s, ts = raw.ts, by = raw.by }
end

local function MaySetSpec(author, charKey)
  if ns.GameDKP.demo then return true end
  if ns.Names.Key(author) == charKey then return true end
  return MaySet(author, MainKey(charKey))
end

-- Sets the primary spec of a character (default: the player's; "" or nil clears it). true, or false and why.
function Profile.SetSpec(choice, forName)
  local all = SpecStore(ns.GameDKP.Data())
  if not all then return false, "member" end
  local name = forName or ns.PlayerName()
  local key = ns.Names.Key(name)
  local author = ns.PlayerName()
  if not MaySetSpec(author, key) then return false, "rights" end
  choice = choice or ""
  if choice ~= "" and not CHOICE_OK[choice] then return false, "invalid" end
  local old = all[key]
  local rec = { s = choice, by = author, ts = math.max(ns.Now(), (old and old.ts or 0) + 1) }
  all[key] = rec
  ns.Fire("PROFILE")
  ns.GameDKP.Send("DSPC", { l = { { k = key, s = rec.s, ts = rec.ts, by = rec.by } } }, "GUILD")
  return true
end

local lastSpecOffer = -math.huge

table.insert(ns.GameDKP.summaryParts, function(summary, data)
  local t, n = Digest(SpecStore(data))
  summary.ps = { t = t, n = n }
end)

table.insert(ns.GameDKP.summaryReaders, function(d, _, data)
  local mt, mn = Digest(SpecStore(data))
  local theirs = type(d.ps) == "table" and d.ps or {}
  local tt, tn = tonumber(theirs.t) or 0, tonumber(theirs.n) or 0
  if mt == tt and mn == tn then return end
  if tt > mt or (tt == mt and tn > mn) then
    C_Timer.After(math.random(2, 6), function() ns.GameDKP.SendSummary() end)
    return
  end
  if GetTime() - lastSpecOffer < 20 then return end
  lastSpecOffer = GetTime()
  C_Timer.After(1 + math.random() * 4, function()
    local now = SpecStore(ns.GameDKP.RealData())
    if not now then return end
    local batch = {}
    for key, rec in pairs(now) do
      if type(rec) == "table" and (rec.ts > tt or mt == tt) then
        batch[#batch + 1] = { k = key, s = rec.s, ts = rec.ts, by = rec.by }
        if #batch == BATCH then
          ns.GameDKP.Send("DSPC", { l = batch }, "GUILD")
          batch = {}
        end
      end
    end
    if #batch > 0 then ns.GameDKP.Send("DSPC", { l = batch }, "GUILD") end
  end)
end)

ns.GameDKP.SYNC.DSPC = function(d)
  local all = SpecStore(ns.GameDKP.RealData())
  if not all or type(d.l) ~= "table" then return end
  local taken = false
  for i, raw in ipairs(d.l) do
    if i > 50 then break end
    local key, rec = ValidateSpec(raw, ns.Now())
    if key and Newer(rec, all[key]) and MaySetSpec(rec.by, key) then
      all[key] = rec
      taken = true
    end
  end
  if taken and not ns.GameDKP.demo then ns.Fire("PROFILE") end
end

-- raid ready --------------------------------------------------------------------------------------------
-- Officers mark a character as ready for raids (or not ready yet); the member list and the character page
-- show it. Per character:
--   guild.dkp.ready = { [charKey] = { r = "y" | "n" | "" (cleared), ts, by } }, kept on a DKP wipe
--   DSUM carries rr = { t, n }; DRDY { l = { {k, r, ts, by}, ... } }
-- Taken from officers only (by the author's rank).

local READY_OK = { y = true, n = true, [""] = true }

local function ReadyStore(data)
  if not data then return nil end
  if type(data.ready) ~= "table" then data.ready = {} end
  return data.ready
end

-- "y", "n" or nil (not set), and the record ({ r, ts, by })
function Profile.Ready(name)
  if not name then return nil end
  local rec = (ReadyStore(ns.GameDKP.Data()) or {})[ns.Names.Key(name)]
  if not rec or rec.r == "" then return nil end
  return rec.r, rec
end

function Profile.MaySetReady()
  if ns.GameDKP.demo then return true end
  return ns.Roster.IsOfficer(ns.PlayerName()) == true
end

-- Marks a character: "y" ready, "n" not ready, "" or nil clears. true, or false and why.
function Profile.SetReady(name, r)
  local all = ReadyStore(ns.GameDKP.Data())
  if not all then return false, "member" end
  if not Profile.MaySetReady() then return false, "rights" end
  r = r or ""
  if not READY_OK[r] then return false, "invalid" end
  local key = ns.Names.Key(name)
  local old = all[key]
  local rec = { r = r, by = ns.PlayerName(), ts = math.max(ns.Now(), (old and old.ts or 0) + 1) }
  all[key] = rec
  ns.Fire("PROFILE")
  ns.GameDKP.Send("DRDY", { l = { { k = key, r = rec.r, ts = rec.ts, by = rec.by } } }, "GUILD")
  return true
end

local function ValidateReady(raw, now)
  if type(raw) ~= "table" or type(raw.k) ~= "string" or raw.k == "" or #raw.k > 60 then return nil end
  if type(raw.ts) ~= "number" or raw.ts <= 0 or raw.ts ~= math.floor(raw.ts) or raw.ts > now + 86400 then return nil end
  if type(raw.by) ~= "string" or raw.by == "" or #raw.by > 60 then return nil end
  if not READY_OK[raw.r] then return nil end
  return raw.k, { r = raw.r, ts = raw.ts, by = raw.by }
end

local lastReadyOffer = -math.huge

table.insert(ns.GameDKP.summaryParts, function(summary, data)
  local t, n = Digest(ReadyStore(data))
  summary.rr = { t = t, n = n }
end)

table.insert(ns.GameDKP.summaryReaders, function(d, _, data)
  local mt, mn = Digest(ReadyStore(data))
  local theirs = type(d.rr) == "table" and d.rr or {}
  local tt, tn = tonumber(theirs.t) or 0, tonumber(theirs.n) or 0
  if mt == tt and mn == tn then return end
  if tt > mt or (tt == mt and tn > mn) then
    C_Timer.After(math.random(2, 6), function() ns.GameDKP.SendSummary() end)
    return
  end
  if GetTime() - lastReadyOffer < 20 then return end
  lastReadyOffer = GetTime()
  C_Timer.After(1 + math.random() * 4, function()
    local now = ReadyStore(ns.GameDKP.RealData())
    if not now then return end
    local batch = {}
    for key, rec in pairs(now) do
      if type(rec) == "table" and (rec.ts > tt or mt == tt) then
        batch[#batch + 1] = { k = key, r = rec.r, ts = rec.ts, by = rec.by }
        if #batch == BATCH then
          ns.GameDKP.Send("DRDY", { l = batch }, "GUILD")
          batch = {}
        end
      end
    end
    if #batch > 0 then ns.GameDKP.Send("DRDY", { l = batch }, "GUILD") end
  end)
end)

ns.GameDKP.SYNC.DRDY = function(d)
  local all = ReadyStore(ns.GameDKP.RealData())
  if not all or type(d.l) ~= "table" then return end
  local taken = false
  for i, raw in ipairs(d.l) do
    if i > 50 then break end
    local key, rec = ValidateReady(raw, ns.Now())
    if key and Newer(rec, all[key]) and ns.Roster.IsOfficer(rec.by) == true then
      all[key] = rec
      taken = true
    end
  end
  if taken and not ns.GameDKP.demo then ns.Fire("PROFILE") end
end

-- The menu entries for officers to mark name (UI.MemberMenu, the character page)
function Profile.ReadyMenuItems(name)
  local L = ns.L
  local r = Profile.Ready(name)
  local function Set(value)
    local ok, why = Profile.SetReady(name, value)
    if not ok then ns.Print(L["TWINK_ERR_" .. tostring(why):upper()] or tostring(why)) end
  end
  return {
    { text = L.READY_SET_YES, checked = r == "y", onClick = function() Set(r == "y" and "" or "y") end },
    { text = L.READY_SET_NO, checked = r == "n", onClick = function() Set(r == "n" and "" or "n") end },
  }
end
