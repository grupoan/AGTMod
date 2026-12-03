-- Rebuild the local no-reload history from Observacoes.log; no separate database.
-- Entries are suspected sequences, not confirmed cheats or player account IDs.
local M = {}
local History = {}
History.__index = History

local function nicknameKey(value)
    if type(value) ~= 'string' then return nil end
    local clean = value:gsub('{%x+}', ''):gsub('[%c]', ' '):gsub('|', '/')
    clean = clean:match('^%s*(.-)%s*$')
    if clean == '' then return nil end
    return clean:lower()
end

local function timestamp(value)
    if type(value) ~= 'string' then return nil end
    local day, month, year, hour, minute, second = value:match('^(%d%d)/(%d%d)/(%d%d%d%d) (%d%d):(%d%d):(%d%d)$')
    if not day then return nil end
    local d, m, y = tonumber(day), tonumber(month), tonumber(year)
    if m < 1 or m > 12 or y < 1900 or tonumber(hour) > 23 or tonumber(minute) > 59 or tonumber(second) > 59 then return nil end
    local days = {31,28,31,30,31,30,31,31,30,31,30,31}
    if y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0) then days[2] = 29 end
    if d < 1 or d > days[m] then return nil end
    return value:sub(1,10), year .. month .. day .. hour .. minute .. second
end

function M.new()
    return setmetatable({entries={}, current=nil}, History)
end

function History:clear()
    self.entries, self.current = {}, nil
end

function History:add(nickname, recordedAt)
    local key = nicknameKey(nickname)
    local day, order = timestamp(recordedAt)
    if not key or not day then return false end
    local entry = self.entries[key]
    if not entry then
        entry = {total=0,days={}}
        self.entries[key] = entry
    end
    entry.total = entry.total + 1
    entry.days[day] = (entry.days[day] or 0) + 1
    if not entry.lastOrder or order >= entry.lastOrder then
        entry.lastAt, entry.lastOrder = recordedAt, order
    end
    return true
end

function History:readLine(line)
    if type(line) ~= 'string' then return false end
    -- Exact action prefix and field positions avoid counting mentions in reports,
    -- notices or reasons. This also imports the existing BulletTrack 2.2.0 format.
    local at, nickname = line:match('^%[([^%]]+)%] ACAO=suspeita no%-reload: arma %d+, %d+ tiros na sequencia / capacidade %d+; [^|]* | ID=%d+ | Nick=([^|]+) | Motivo=')
    if not at then return false end
    return self:add(nickname,at)
end

function History:beginObservation(nickname)
    local key = nicknameKey(nickname)
    if not key then return false end
    if self.current and self.current.key == key then return false end
    local entry = self.entries[key]
    local days = {}
    if entry then for day,count in pairs(entry.days) do days[day] = count end end
    self.current = {key=key,total=entry and entry.total or 0,days=days,lastAt=entry and entry.lastAt}
    return true
end

function History:leaveObservation()
    self.current = nil
end

function History:view(nickname, today)
    local key = nicknameKey(nickname)
    local entry = key and self.entries[key]
    local previous = self.current and self.current.key == key and self.current or entry
    local total = entry and entry.total or 0
    local before = previous and previous.total or 0
    return {total=total,today=entry and entry.days[today] or 0,
        previousTotal=before,previousToday=previous and previous.days[today] or 0,
        previousLastAt=previous and previous.lastAt,
        current=total-before}
end

return M
