-- BulletTrack: read-only GTA SA 1.0 weapon profiles and remote shot sequences.
-- No remote ammo count is inferred. No packets or game data are modified.
local bit = require 'bit'
local M = {}
local Monitor = {}
Monitor.__index = Monitor

local names = {
    [0] = 'Desarmado', [22] = 'Pistola', [23] = 'Silenciada', [24] = 'Desert Eagle',
    [25] = 'Shotgun', [26] = 'Sawnoff', [27] = 'Combat Shotgun', [28] = 'Uzi',
    [29] = 'MP5', [30] = 'AK-47', [31] = 'M4', [32] = 'Tec-9', [33] = 'Rifle',
    [34] = 'Sniper', [35] = 'RPG', [36] = 'RPG teleguiado', [37] = 'Lanca-chamas', [38] = 'Minigun'
}
local skillIds = {[22]=0,[23]=1,[24]=2,[25]=3,[26]=4,[27]=5,[28]=6,[29]=7,[30]=8,[31]=9,[32]=6,[33]=10,[34]=10}
local function elapsed(now, before) return (now - before) % 4294967296 end
local function finite(n) return type(n) == 'number' and n == n and n > -math.huge and n < math.huge end
local function integer(n, low, high) return finite(n) and n % 1 == 0 and n >= low and n <= high end

-- Win32 clock is safe in a network callback: no SCM/native GTA opcode is run.
function M.windows()
    local ffi = require 'ffi'
    pcall(ffi.cdef, 'unsigned long __stdcall GetTickCount(void);')
    pcall(ffi.cdef, 'size_t __stdcall VirtualQuery(const void*, void*, size_t);')
    if not pcall(ffi.typeof, 'struct BulletTrackMemoryInfo') then ffi.cdef [[
        struct BulletTrackMemoryInfo {
            void* BaseAddress; void* AllocationBase; unsigned long AllocationProtect;
            size_t RegionSize; unsigned long State; unsigned long Protect; unsigned long Type;
        };
    ]] end
    local win = ffi.load('kernel32')
    local region = ffi.new('struct BulletTrackMemoryInfo[1]')
    local function readable(address, size)
        if not integer(address, 0x10000, 0x7FFFFFFF) or size < 1 then return false end
        if win.VirtualQuery(ffi.cast('const void*', address), region, ffi.sizeof(region[0])) == 0 then return false end
        local r = region[0]
        return r.State == 0x1000 and bit.band(r.Protect, 0x101) == 0
            and bit.band(r.Protect, 0xEE) ~= 0
            and address + size <= tonumber(ffi.cast('uintptr_t', r.BaseAddress)) + tonumber(r.RegionSize)
    end
    return function() return tonumber(win.GetTickCount()) end, readable
end

-- Offsets verified against this GTA executable and the GTA-reversed layouts.
-- Profiles are copied on the main thread; network callbacks only use Lua data.
function M.loadGtaProfiles(memory, readable, onlyWeapon)
    local function read(address, size)
        assert(readable(address, size), string.format('endereco GTA indisponivel: 0x%X', address))
        local value = memory.read(address, size, false)
        if value < 0 then value = value + 2^(size*8) end
        return value
    end
    local function float(address)
        assert(readable(address, 4), 'float GTA indisponivel')
        local value = memory.getfloat(address, false)
        assert(finite(value), 'float GTA invalido')
        return value
    end
    local function signature(address, bytes)
        for index, value in ipairs(bytes) do
            assert(read(address + index - 1, 1) == value, 'versao da rotina GTA nao reconhecida')
        end
    end
    signature(0x743D70, {0x8B,0x41,0x18,0x8B,0xD0,0xC1,0xEA,0x0C,0xF6,0xC2,0x01,0x74,0x14})
    signature(0x743C85, {0x8B,0x44,0x24,0x04,0x0F,0xBF,0xC0,0x6B,0xC0,0x70,0x05,0xB8,0xAA,0xC8,0x00})
    signature(0x4D3A60, {0x8B,0x44,0x24,0x08,0x8B,0x15,0x34,0xEA,0xB4,0x00})
    local reloadProgress = float(0x858C20)
    assert(math.abs(reloadProgress - 0.9) < 0.00001, 'progresso de recarga GTA nao reconhecido')
    local groups = read(0xB4EA34, 4)
    assert(readable(groups,118*0x14), 'grupos de animacao GTA indisponiveis')
    local function animationMs(groupId, animationId)
        local group = groups + groupId * 0x14
        local associations, count, first = read(group + 4, 4), read(group + 8, 4), read(group + 12, 4)
        assert(count > 0 and count < 512 and animationId >= first and animationId < first + count, 'animacao GTA ausente')
        local association = associations + (animationId - first) * 0x14
        assert(read(association + 6, 2) == animationId and read(association + 8, 2) == groupId, 'associacao GTA invalida')
        local hierarchy = read(association + 0x10, 4)
        local seconds = float(hierarchy + 0x10)
        if seconds <= 0 then
            -- A compressed PED.IFP hierarchy may not have been played yet.
            -- CalcTotalTime[Compressed] uses the largest last-frame timestamp.
            -- Read it without decompressing, writing frames or starting animations.
            local sequences, sequenceCount = read(hierarchy + 4,4), read(hierarchy + 8,2)
            assert(sequenceCount > 0 and sequenceCount <= 128, 'sequencias GTA indisponiveis')
            for index = 0,sequenceCount-1 do
                local sequence = sequences + index * 0xC
                local flags, frames = read(sequence + 4,2), read(sequence + 6,2)
                if frames > 0 then
                    assert(frames <= 4096, 'quantidade de frames GTA invalida')
                    local compressed, translated = bit.band(flags,4) ~= 0, bit.band(flags,2) ~= 0
                    local stride = compressed and (translated and 16 or 10) or (translated and 32 or 20)
                    local last = read(sequence + 8,4) + (frames-1)*stride
                    local lastTime = compressed and read(last+8,2)/60 or float(last+16)
                    seconds = math.max(seconds,lastTime)
                end
            end
        end
        assert(seconds > 0 and seconds < 10, 'duracao da animacao GTA indisponivel')
        return seconds * 1000
    end
    local profiles, failures = {}, {}
    for weapon = onlyWeapon or 22, onlyWeapon or 34 do
        profiles[weapon] = {}
        local firstSkill, lastSkill = weapon <= 32 and 0 or 1, weapon <= 32 and 2 or 1
        for skill = firstSkill, lastSkill do
            local ok, profile = pcall(function()
                local offset = skill == 0 and 25 or skill == 2 and 36 or 0
                local info = 0xC8AAB8 + (weapon + offset) * 0x70
                local flags, group = read(info + 0x18, 4), read(info + 0x1C, 4)
                local clip, requirement = read(info + 0x20, 2), read(info + 0x34, 4)
                assert(integer(group, 11, 31) and integer(clip, 1, 500) and integer(requirement, 0, 10000), 'perfil GTA invalido')
                local animated, twin = bit.band(flags, 0x1000) ~= 0, bit.band(flags, 0x800) ~= 0
                local timer = animated and (twin and 2000 or 1000) or 400
                if not animated then
                    if bit.band(flags, 0x8000) ~= 0 then timer = 1000 else
                        local aimIndex = read(info + 0x6C, 2)
                        assert(aimIndex < 21, 'indice GTA invalido')
                        -- Original GetWeaponReloadTime: FIRST value above 400, not max.
                        for _, field in ipairs({16,20,18,22}) do
                            local value = read(0xC8A8A8 + aimIndex * 24 + field, 2) + 100
                            if value > 400 then timer = value; break end
                        end
                    end
                end
                local standing, crouched = timer, timer
                if animated then
                    -- Update waits for 90% of the last reload animation. Twin weapons
                    -- play one complete cycle before that last cycle (UseGun::StartAnim).
                    local cycles = (twin and 1 or 0) + reloadProgress
                    standing = math.max(timer, animationMs(group, 226) * cycles)
                    crouched = bit.band(flags, 0x2000) ~= 0 and math.max(timer, animationMs(group, 227) * cycles) or standing
                end
                return {clip=clip, timerMs=timer, reloadMs=math.min(standing,crouched),
                    maxReloadMs=math.max(standing,crouched), standingMs=standing, crouchedMs=crouched,
                    requirement=requirement, skill=skill, group=group, animated=animated,
                    enabled=animated and clip > 1}
            end)
            if ok then profiles[weapon][skill] = profile else
                failures[#failures+1] = string.format('arma %d habilidade %d: %s', weapon, skill, tostring(profile))
            end
        end
    end
    return profiles, failures
end

function M.new(clock)
    return setmetatable({clock=clock, profiles={}, skills={}, target=nil, count=0, peak=0,
        incidents=0, pendingAlerts={}, status='aguardando disparos'}, Monitor)
end

function Monitor:reset(reason)
    self.count, self.lastShot, self.startedAt, self.flagged = 0, nil, nil, false
    self.aimState, self.aimAt, self.syncAt = nil, nil, nil
    self.status = reason or 'aguardando disparos'
end

function Monitor:setTarget(id)
    if self.target == id then return end
    self.target, self.weapon, self.peak, self.incidents = id, nil, 0, 0
    self.pendingAlerts = {}
    self:reset()
end

function Monitor:clearPlayer(id)
    self.skills[id] = nil
    if self.target == id then self:setTarget(nil) end
end

function Monitor:clearConnection()
    self.skills = {}
    self:setTarget(nil)
end

function Monitor:setSkill(id, skill, level)
    if not integer(id,0,65534) or not integer(skill,0,10) or not integer(level,0,10000) then return end
    self.skills[id] = self.skills[id] or {}
    if self.skills[id][skill] == level then return end
    self.skills[id][skill] = level
    if id == self.target and skillIds[self.weapon] == skill then self:reset('habilidade atualizada') end
end

function Monitor:profile()
    local variants = self.profiles[self.weapon]
    if not variants then return nil end
    local level = self.skills[self.target] and self.skills[self.target][skillIds[self.weapon]]
    if level then
        local selected
        for skill = 0, 2 do
            local p = variants[skill]
            if p and p.requirement <= level and (not selected or p.requirement >= selected.requirement) then selected = p end
        end
        -- A missing variant must never silently lower the legal clip limit.
        if self.weapon <= 32 and not (variants[0] and variants[1] and variants[2]) then return nil end
        return selected
    end
    local combined
    for skill = self.weapon <= 32 and 0 or 1, self.weapon <= 32 and 2 or 1 do
        local p = variants[skill]
        if not p then return nil end
        if not combined then
            combined = {clip=p.clip,reloadMs=p.reloadMs,maxReloadMs=p.maxReloadMs,enabled=p.enabled,unknownSkill=true}
        else
            combined.clip = math.max(combined.clip,p.clip)
            combined.reloadMs = math.min(combined.reloadMs,p.reloadMs)
            combined.maxReloadMs = math.max(combined.maxReloadMs,p.maxReloadMs)
            combined.enabled = combined.enabled and p.enabled
        end
    end
    return combined
end

function Monitor:onWeapon(id, weapon)
    if id ~= self.target or not integer(weapon,0,255) then return end
    weapon = bit.band(weapon,0x3F)
    if self.weapon ~= weapon then
        self.weapon = weapon
        self:reset('arma trocada')
    end
end

function Monitor:onSync(id, data)
    if id ~= self.target or not data then return end
    local now = self.clock()
    if self.syncAt and elapsed(now,self.syncAt) > 1000 then self:reset('sincronizacao interrompida') end
    self:onWeapon(id,tonumber(data.weapon))
    self.syncAt = now
    if tonumber(data.health) == 0 then self:reset('jogador morreu') end
end

function Monitor:onAim(id, state)
    if id ~= self.target or not integer(state,0,3) then return end
    self.aimState, self.aimAt = state, self.clock()
    -- A RELOADING bit by itself never empties the observed shot sequence.
end

function Monitor:interrupt(id, reason)
    if id == self.target then self:reset(reason) end
end

function Monitor:onShot(id, weapon)
    if id ~= self.target or not integer(weapon,0,46) then return end
    self:onWeapon(id,weapon)
    local profile, now = self:profile(), self.clock()
    if not profile or not profile.enabled then self.status = 'sem analise de carregador'; return end
    -- Need a live, on-foot stream before trusting a continuous sequence.
    if not self.syncAt or elapsed(now,self.syncAt) > 1000 then
        self:reset('aguardando sincronizacao a pe')
        return
    end
    if self.lastShot and elapsed(now,self.lastShot) >= profile.reloadMs then
        self.count, self.startedAt, self.flagged = 0, nil, false
        self.status = 'pausa compativel com recarga'
    end
    self.startedAt = self.startedAt or now
    self.lastShot, self.count = now, self.count + 1
    self.peak = math.max(self.peak,self.count)
    self.status = 'sequencia observada'
    if self.count > profile.clip then
        self.status = 'SUSPEITA de no-reload'
        if not self.flagged then
            self.flagged, self.incidents = true, self.incidents + 1
            self.pendingAlerts[#self.pendingAlerts+1] = {id=id,weapon=weapon,count=self.count,clip=profile.clip,
                reloadMs=profile.reloadMs,durationMs=elapsed(now,self.startedAt),unknownSkill=profile.unknownSkill}
            if #self.pendingAlerts > 8 then table.remove(self.pendingAlerts,1) end
        end
    end
end

function Monitor:update()
    local now, profile = self.clock(), self:profile()
    if self.syncAt and elapsed(now,self.syncAt) > 1000 then self:reset('sincronizacao interrompida') end
    if self.lastShot and profile and elapsed(now,self.lastShot) >= profile.reloadMs then
        self.count, self.lastShot, self.startedAt, self.flagged = 0, nil, nil, false
        self.status = 'pausa compativel com recarga'
    end
    if self.aimAt and elapsed(now,self.aimAt) > 1000 then self.aimState, self.aimAt = nil,nil end
end

function Monitor:takeAlerts()
    local pending = self.pendingAlerts
    self.pendingAlerts = {}
    return pending
end

function Monitor:view()
    local profile = self:profile()
    local weapon = self.weapon and (names[self.weapon] or ('Arma '..self.weapon)) or '--'
    local capacity = profile and tostring(profile.clip) or '--'
    if profile and profile.unknownSkill then capacity = capacity .. ' (max. GTA)' end
    local reload = '--'
    if profile then
        if not profile.enabled then reload = 'tiro a tiro / sem analise' else
            reload = string.format('%.2f s',profile.reloadMs/1000)
            if profile.maxReloadMs-profile.reloadMs > 1 then reload = string.format('%.2f-%.2f s',profile.reloadMs/1000,profile.maxReloadMs/1000) end
        end
    end
    local sequence = string.format('%d tiros',self.count)
    if profile and profile.enabled then sequence = sequence .. ' / ' .. profile.clip end
    local status = self.status
    if self.weapon and self.weapon >= 22 and self.weapon <= 34 and not profile then status = 'aguardando perfil GTA' end
    if self.aimState == 3 and not self.flagged then status = 'recarga informada no Sync' end
    if self.incidents > 0 then status = status .. ' (' .. self.incidents .. ' ocorr.)' end
    return {weapon=weapon,capacity=capacity,reload=reload,sequence=sequence,status=status,
        suspicious=self.flagged,incidents=self.incidents}
end

return M
