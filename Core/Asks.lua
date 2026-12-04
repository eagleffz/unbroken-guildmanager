-- UnbrokenGM's requests to the server, pure: what was asked and when, so a throttle message of the server
-- ("Ihr macht das zu schnell", ERR_GENERIC_THROTTLE) can be laid at UnbrokenGM's door when UnbrokenGM had just asked
-- for something. The server names no sender, so without UnbrokenGM's own note nobody would know who caused it.
-- Reported to the error handler (BugGrabber, BugSack) by Core/Init.lua.
local _, ns = ...

local Asks = {}
ns.Asks = Asks

Asks.GAP = 2            -- seconds a request may lie before the message to be blamed
Asks.WINDOW = 10        -- seconds of requests the report also lists
Asks.REPORT_GAP = 60    -- seconds between two reports
Asks.KEEP = 20          -- requests remembered

function Asks.New()
  return { list = {}, reported = -math.huge }
end

function Asks.Note(log, name, at)
  local list = log.list
  list[#list + 1] = { name = name, at = at }
  while #list > Asks.KEEP do table.remove(list, 1) end
end

-- The report for a throttle message at `at`, nil when UnbrokenGM asked nothing in the GAP seconds before or
-- reported less than REPORT_GAP seconds ago
function Asks.Blame(log, at, message)
  local list = log.list
  local last = list[#list]
  if not last or at - last.at > Asks.GAP or at < last.at then return nil end
  if at - log.reported < Asks.REPORT_GAP then return nil end
  log.reported = at
  local counts, order = {}, {}
  for n = 1, #list - 1 do
    local ask = list[n]
    if at - ask.at <= Asks.WINDOW then
      if not counts[ask.name] then order[#order + 1] = ask.name end
      counts[ask.name] = (counts[ask.name] or 0) + 1
    end
  end
  local text = ('UnbrokenGM: the server said "%s" %.1f s after %s'):format(tostring(message), at - last.at, last.name)
  if #order == 0 then return text end
  local others = {}
  for n, name in ipairs(order) do others[n] = counts[name] > 1 and (name .. " x" .. counts[name]) or name end
  return text .. " (also in the last " .. Asks.WINDOW .. " s: " .. table.concat(others, ", ") .. ")"
end
