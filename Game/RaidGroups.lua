-- Raid groups in the game: stored with the DKP (guild.dkp.plan), shared with the guild on the DKP
-- channel, invited with one click. Rules in Core/RaidGroups.lua, the window UI/RaidGroups.lua.
--   GUILD: DSUM carries p = {gid = ts} and r = raid list ts (Game/DKP.lua summaryParts)
--          DGRP {g = {Group, ...}}   groups (new and changed ones right away, newer ones on a summary)
--          DRAID {r = Raids}         the raid list, the newest wins
-- Groups and the raid list are taken from officers only.
local ADDON_NAME, ns = ...
local RG = ns.RaidGroups

local GameRG = {}
ns.GameRaidGroups = GameRG

local function Plan(data)
  if not data then return nil end
  if type(data.plan) ~= "table" then data.plan = {} end
  if type(data.plan.groups) ~= "table" then data.plan.groups = {} end
  return data.plan
end

local function Changed() ns.GameDKP.Changed() end

function GameRG.Raids()
  local plan = Plan(ns.GameDKP.Data())
  return RG.Raids(plan and plan.raids)
end

function GameRG.Groups()
  local plan = Plan(ns.GameDKP.Data())
  return plan and RG.List(plan.groups) or {}
end

function GameRG.Get(id)
  local plan = Plan(ns.GameDKP.Data())
  local group = plan and plan.groups[id]
  if type(group) ~= "table" or group.deleted then return nil end
  return group
end

-- The groups not put into the archive (Game/RaidLog.lua): the raids still ahead
function GameRG.Active()
  local list = {}
  for _, group in ipairs(GameRG.Groups()) do
    if not ns.GameRaidLog.Archived(group.id) then list[#list + 1] = group end
  end
  return list
end

-- The groups the player is planned in (without the archived ones)
function GameRG.Mine()
  local list = {}
  for _, group in ipairs(GameRG.Active()) do
    if RG.Has(group, ns.PlayerName()) then list[#list + 1] = group end
  end
  return list
end

function GameRG.RaidName(group)
  local raid = group and group.raid and RG.RaidById(GameRG.Raids(), group.raid)
  return raid and raid.name or nil
end

-- The talent spec of a member as UnbrokenGM knows it (Game/Gear.lua), nil when unknown
function GameRG.SpecOf(m)
  local guild = ns.GuildData()
  local tal = guild and type(guild.talents) == "table" and guild.talents[m.key] or nil
  if type(tal) ~= "table" then tal = nil end
  if not ns.GameGear or not guild then return nil end
  local rec = type(guild.gear) == "table" and guild.gear[m.key] or nil
  local ok, spec = pcall(ns.GameGear.SpecFor, m, rec, tal)
  return ok and spec or nil
end

-- The raid role of a member: "tank", "heal", "melee", "ranged", or nil when not known
function GameRG.RoleOf(m)
  return RG.RoleOf(GameRG.SpecOf(m), m.classFile)
end

-- writing ---------------------------------------------------------------------------------------------

local function Stamp(old)
  return math.max(ns.Now(), (type(old) == "table" and tonumber(old.ts) or 0) + 1)
end

-- Saves a group (a copy with the fields to keep); shared right away. Returns the stored group.
function GameRG.Save(fields)
  if not ns.GameDKP.CanEdit() then return nil end
  local plan = Plan(ns.GameDKP.Data())
  if not plan then return nil end
  local raw = {}
  for key, value in pairs(fields) do raw[key] = value end
  raw.ts, raw.by = Stamp(plan.groups[raw.id]), ns.PlayerName()
  local group = RG.Validate(raw, ns.Now())
  if not group then return nil end
  plan.groups[group.id] = group
  Changed()
  ns.GameDKP.Send("DGRP", { g = { group } }, "GUILD")
  return group
end

-- A new group of size (10, 20, 40) for the first raid of that size
function GameRG.New(size, name)
  local raids = RG.RaidsFor(GameRG.Raids(), size)
  local id = ns.Names.Key(ns.PlayerName()):gsub("%s", "") .. "-" .. ns.Now() .. "-" .. math.random(100, 999)
  return GameRG.Save({ id = id, size = size, name = name or (raids[1] and raids[1].name or (size .. "er")),
    raid = raids[1] and raids[1].id or nil, members = {} })
end

function GameRG.Delete(id)
  if not ns.GameDKP.CanEdit() then return end
  local plan = Plan(ns.GameDKP.Data())
  if not plan or not plan.groups[id] then return end
  local group = { id = id, ts = Stamp(plan.groups[id]), by = ns.PlayerName(), deleted = true }
  plan.groups[id] = group
  Changed()
  ns.GameDKP.Send("DGRP", { g = { group } }, "GUILD")
end

-- Changes of a group: a copy of it with change(copy) applied, then saved
function GameRG.Change(id, change)
  local group = GameRG.Get(id)
  if not group then return nil end
  local copy = { id = group.id, size = group.size, name = group.name, raid = group.raid, when = group.when, members = {},
    s = {}, b = {}, pool = group.pool, loot = group.loot, opts = group.opts }
  for i, entry in ipairs(group.members) do copy.members[i] = { n = entry.n, r = entry.r } end
  for i, e in ipairs(group.s or {}) do copy.s[i] = { e[1], e[2], e[3] } end
  for i, n in ipairs(group.b or {}) do copy.b[i] = n end
  change(copy)
  -- a smaller size: a raid of the new size, the members beyond it go
  if copy.size ~= group.size then
    local raid = copy.raid and RG.RaidById(GameRG.Raids(), copy.raid)
    if not raid or raid.size ~= copy.size then
      local fits = RG.RaidsFor(GameRG.Raids(), copy.size)
      copy.raid = fits[1] and fits[1].id or nil
    end
    while #copy.members > copy.size do table.remove(copy.members) end
  end
  -- a group named after its raid keeps being named after it when the raid changes
  if copy.raid ~= group.raid and copy.name == group.name then
    local old = GameRG.RaidName(group)
    local new = copy.raid and RG.RaidById(GameRG.Raids(), copy.raid)
    if old and new and group.name == old then copy.name = new.name end
  end
  return GameRG.Save(copy)
end

-- The DKP pool a group books in: its own (its id), the general one (""), or another group's
function GameRG.PoolOf(group)
  if not group then return "" end
  if group.pool == "~" then return "" end
  if group.pool and group.pool ~= group.id then
    local other = GameRG.Get(group.pool)
    return other and GameRG.PoolOf(other) or ""
  end
  return group.id
end

-- The groups that keep DKP of their own (the pools besides the general one)
function GameRG.Pools()
  local list = {}
  for _, group in ipairs(GameRG.Groups()) do
    if not group.pool or group.pool == group.id then list[#list + 1] = group end
  end
  return list
end

-- Saves the raid planner's layout of a published raid (Game/RosterPlan.lua, w = RP.Open): its places
-- and bench; the members (who gets the group's DKP, who sees himself planned) follow the places
function GameRG.SaveLayout(w)
  local s, members = {}, {}
  for slot, e in pairs(w.slots) do s[#s + 1] = { slot, e.n, e.r } end
  table.sort(s, function(a, b) return a[1] < b[1] end)
  for _, e in ipairs(s) do
    local role = e[3]
    if not role then
      local m = ns.Roster.Find(e[2])
      local r = m and GameRG.RoleOf(m)
      role = (r == "tank" or r == "heal") and r or "dps"
    end
    members[#members + 1] = { n = e[2], r = role }
  end
  local group = GameRG.Save({ id = w.id, name = w.name, size = w.size, raid = w.raid, when = w.when, pool = w.pool, loot = w.loot,
    opts = w.opts,
    s = s, b = w.bench, members = members, x = w.x })
  if group then ns.Fire("ROSTERPLAN_SAVED", group.id) end
  return group
end

function GameRG.SaveRaids(list)
  if not ns.GameDKP.CanEdit() then return nil end
  local plan = Plan(ns.GameDKP.Data())
  if not plan then return nil end
  local raids = RG.Raids({ ts = Stamp(RG.Raids(plan.raids)), list = list })
  raids.by = ns.PlayerName()
  plan.raids = raids
  Changed()
  ns.GameDKP.Send("DRAID", { r = raids }, "GUILD")
  return raids
end

-- sync ------------------------------------------------------------------------------------------------

local seenGroups = {} -- gid -> { ts, at = GetTime() } of what went over the channel

table.insert(ns.GameDKP.summaryParts, function(summary, data)
  local plan = Plan(data)
  summary.p = RG.Digest(plan.groups)
  summary.r = RG.Raids(plan.raids).ts
end)

table.insert(ns.GameDKP.summaryReaders, function(d, sender, data)
  local plan = Plan(data)
  local arrived = GetTime()
  if RG.Behind(plan.groups, d.p) or (tonumber(d.r) or 0) > RG.Raids(plan.raids).ts then
    C_Timer.After(math.random(2, 6), function() ns.GameDKP.SendSummary() end)
  end
  if RG.Raids(plan.raids).ts > (tonumber(d.r) or 0) and type(plan.raids) == "table" then
    C_Timer.After(math.random(1, 5), function()
      local now = Plan(ns.GameDKP.RealData())
      if now and type(now.raids) == "table" then ns.GameDKP.Send("DRAID", { r = RG.Raids(now.raids) }, "GUILD") end
    end)
  end
  if #RG.Newer(plan.groups, d.p) == 0 then return end
  C_Timer.After(1 + math.random() * 4, function()
    local now = Plan(ns.GameDKP.RealData())
    if not now then return end
    local batch = {}
    for _, group in ipairs(RG.Newer(now.groups, d.p)) do
      local seen = seenGroups[group.id]
      if not (seen and seen.ts >= group.ts and seen.at >= arrived) then
        seenGroups[group.id] = { ts = group.ts, at = GetTime() }
        batch[#batch + 1] = group
        if #batch == 10 then
          ns.GameDKP.Send("DGRP", { g = batch }, "GUILD")
          batch = {}
        end
      end
    end
    if #batch > 0 then ns.GameDKP.Send("DGRP", { g = batch }, "GUILD") end
  end)
end)

ns.GameDKP.SYNC.DGRP = function(d)
  local plan = Plan(ns.GameDKP.RealData())
  if not plan or type(d.g) ~= "table" then return end
  local taken = false
  for _, raw in ipairs(d.g) do
    local group = RG.Validate(raw, ns.Now())
    if group then
      seenGroups[group.id] = { ts = group.ts, at = GetTime() }
      if ns.Roster.IsOfficer(group.by) and RG.Merge(plan.groups, group) then taken = true end
    end
  end
  if taken then Changed() end
end

ns.GameDKP.SYNC.DRAID = function(d)
  local plan = Plan(ns.GameDKP.RealData())
  if not plan or type(d.r) ~= "table" or type(d.r.by) ~= "string" then return end
  if not ns.Roster.IsOfficer(d.r.by) then return end
  local incoming = RG.Raids(d.r)
  if incoming.ts <= RG.Raids(plan.raids).ts then return end
  incoming.by = d.r.by
  plan.raids = incoming
  Changed()
end

-- inviting --------------------------------------------------------------------------------------------
-- A party holds five: the first four are invited, the group becomes a raid once someone joined, then the
-- rest follow.

local inviting -- { names = { ... }, next = index }

local function InGroup()
  local names = {}
  local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
  local raid = IsInRaid and IsInRaid()
  for i = 1, count do
    local unit = raid and ("raid" .. i) or (i == 1 and "player" or ("party" .. (i - 1)))
    local name, last = UnitName(unit)
    if not ns.AnySecret(name, last) and name then names[ns.Names.Key(ns.Names.FromUnit(name, last))] = true end
  end
  return names
end

local function InviteName(name)
  local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or rawget(_G, "InviteUnit")
  if invite then pcall(invite, ns.Names.ToServer(name)) end
end

local function ConvertToRaid()
  local convert = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or rawget(_G, "ConvertToRaid")
  if convert then pcall(convert) end
end

-- When the game refuses InviteUnit from UnbrokenGM (ADDON_ACTION_FORBIDDEN, as WoW Forever did earlier), the
-- rest go one per click through "/invite Name" in the chat box (Enter sends it): GameRG.InviteNext
local chatQueue -- { names, next }

local function InviteByChat()
  if not chatQueue then return false end
  local inGroup = InGroup()
  while chatQueue.next <= #chatQueue.names do
    local name = chatQueue.names[chatQueue.next]
    chatQueue.next = chatQueue.next + 1
    if not inGroup[ns.Names.Key(name)] then
      local open = rawget(_G, "ChatFrame_OpenChat") or (ChatFrameUtil and ChatFrameUtil.OpenChat)
      if open then pcall(open, "/invite " .. ns.Names.ToServer(name)) end
      return true
    end
  end
  chatQueue = nil
  return false
end

-- How many of the chat queue are left (0 when there is none)
function GameRG.ChatLeft()
  return chatQueue and (#chatQueue.names - chatQueue.next + 1) or 0
end

-- The next name of the chat queue into the chat box; false when none is left
function GameRG.InviteNext() return InviteByChat() end

local function InviteMore()
  if not inviting then return end
  if GameRG.inviteForbidden then
    chatQueue = { names = inviting.names, next = inviting.next }
    inviting = nil
    InviteByChat()
    return
  end
  local raid = IsInRaid and IsInRaid()
  local inGroup = InGroup()
  -- a party is enough while everyone fits (inviting.party): a raid only for more than 5
  local members = math.max((GetNumGroupMembers and GetNumGroupMembers()) or 0, 1)
  local wantRaid = not inviting.party or members + #inviting.names - inviting.next + 1 > 5
  if wantRaid and IsInGroup and IsInGroup() and not raid and UnitIsGroupLeader and UnitIsGroupLeader("player") then
    ConvertToRaid()
    return -- the next GROUP_ROSTER_UPDATE goes on
  end
  local room = raid and 40 or 4
  local sent = 0
  while inviting.next <= #inviting.names and sent < room do
    local name = inviting.names[inviting.next]
    inviting.next = inviting.next + 1
    if not inGroup[ns.Names.Key(name)] then
      InviteName(name)
      sent = sent + 1
    end
  end
  if inviting.next > #inviting.names then inviting = nil end
end

-- Invites the group's members who are online. Returns how many are invited, how many are offline.
function GameRG.Invite(id)
  local group = GameRG.Get(id)
  if not group then return 0, 0 end
  local me = ns.Names.Key(ns.PlayerName())
  local names, offline = {}, 0
  for _, entry in ipairs(group.members) do
    local m = ns.GameDKP.Member(entry.n)
    if ns.Names.Key(entry.n) ~= me then
      if m and m.online then names[#names + 1] = entry.n else offline = offline + 1 end
    end
  end
  if ns.GameDKP.demo then
    ns.Print(ns.L.RG_DEMO_INVITE:format(#names))
    return #names, offline
  end
  inviting = { names = names, next = 1 }
  InviteMore()
  return #names, offline
end

-- Invites a list of names, online and not in the group yet, as a raid (a group becomes a raid after the
-- first invites). Returns how many are invited.
-- party: stay a party while everyone fits in 5
function GameRG.InviteNames(list, party)
  local me = ns.Names.Key(ns.PlayerName())
  local names, seen = {}, {}
  for _, name in ipairs(list or {}) do
    local key = type(name) == "string" and name ~= "" and ns.Names.Key(name)
    if key and key ~= me and not seen[key] then
      seen[key] = true
      names[#names + 1] = name
    end
  end
  if #names == 0 then return 0 end
  local count = #names
  -- (names of the last call still waiting for the group to become a raid stay in line)
  if inviting then
    for i = inviting.next, #inviting.names do
      local key = ns.Names.Key(inviting.names[i])
      if not seen[key] then
        seen[key] = true
        names[#names + 1] = inviting.names[i]
      end
    end
  end
  chatQueue = nil
  inviting = { names = names, next = 1, party = party }
  InviteMore()
  return count
end

local frame = ns.CreateFrame("Frame")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:RegisterEvent("ADDON_ACTION_FORBIDDEN")
frame:SetScript("OnEvent", function(_, event, addon, func)
  if event == "ADDON_ACTION_FORBIDDEN" then
    if addon == ADDON_NAME and tostring(func):find("InviteUnit") and not GameRG.inviteForbidden then
      GameRG.inviteForbidden = true
      ns.Print(ns.L.EV_INVITE_BY_CHAT)
      if inviting then
        inviting.next = 1 -- the refused ones again (who is in the group already is left out)
        C_Timer.After(0, function() ns.SafeCall(InviteMore) end)
      end
    end
    return
  end
  if inviting then C_Timer.After(0.5, function() ns.SafeCall(InviteMore) end) end
end)

-- Starts the DKP raid for a group (Game/DKP.lua): the group's members get its boss kills and bonuses.
-- loot: with the loot system "both", "dkp", "sr" or "lc" (Game/DKP.lua StartRaid), else the group's own (group.loot)
function GameRG.StartRaid(id, loot)
  local group = GameRG.Get(id)
  if not group then return false end
  local pool = GameRG.PoolOf(group)
  local ok = ns.GameDKP.StartRaid(pool ~= "" and pool or nil, GameRG.RaidName(group) or group.name, loot or group.loot, group.opts)
  -- (another pool than its own: the DKP go to everyone of the guild in the group, not a group's list)
  local raid = ok and pool ~= group.id and ns.GameDKP.Raid()
  if raid then raid.plan = group.id end
  return ok
end
