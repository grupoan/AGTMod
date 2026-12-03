-- Pure analysis: callbacks never perform disk IO or call game opcodes.
local Monitor = {}
Monitor.__index = Monitor
local function elapsed(now, before) return (now - before) % 4294967296 end
local function number(n) return type(n) == 'number' and n == n and math.abs(n) < math.huge end
local function id(n) return number(n) and n >= 0 and n <= 1003 and n % 1 == 0 end
local function vector(p) return p and number(p.x) and number(p.y) and number(p.z) end
local function distance(a, b) return (a.x-b.x)^2 + (a.y-b.y)^2 + (a.z-b.z)^2 end

function Monitor.new(clock, options)
    local config = {radius=150, warmup=3000, maxGap=1500, rise=1,
        hits=1, hitWindow=6000, damageWait=1500}
    for key, value in pairs(options or {}) do if config[key] then config[key] = value end end
    config.rise, config.hits = 1, 1 -- Fixed policy: any visible increase, one hit report.
    return setmetatable({clock=clock, config=config, enabled=false, players={}, alerts={}}, Monitor)
end

function Monitor:setEnabled(value)
    self.enabled = value == true
    self.players, self.alerts = {}, {}
    self.center = nil
end

function Monitor:setCenter(position)
    self.center = vector(position) and {x=position.x,y=position.y,z=position.z} or nil
    if not self.center then self.players = {} end
end

function Monitor:remove(playerId) self.players[playerId] = nil end

function Monitor:alert(kind, playerId, values)
    values.kind, values.id = kind, playerId
    if #self.alerts < 128 then self.alerts[#self.alerts+1] = values end
end

local function baseline(now, armor, health, pos)
    return {since=now, at=now, armor=armor, health=health, floor=armor,
        pos={x=pos.x,y=pos.y,z=pos.z}, samples=1}
end

function Monitor:onSync(playerId, data)
    if not self.enabled or not id(playerId) or not self.center or not data then return end
    local health, armor, pos = tonumber(data.health), tonumber(data.armor), data.position
    if not number(health) or not number(armor) or not vector(pos)
        or health <= 0 or health > 100 or armor < 0 or armor > 100 then
        self:remove(playerId); return
    end
    if distance(pos,self.center) > self.config.radius^2 then self:remove(playerId); return end
    local now, player = self.clock(), self.players[playerId]
    if not player or elapsed(now,player.at) > self.config.maxGap or distance(pos,player.pos)>25^2
        or (player.armor == 0 and armor > 0) then
        self.players[playerId] = baseline(now,armor,health,pos)
        return
    end
    local previousArmor, previousHealth = player.armor, player.health
    player.previousAt=player.at
    player.at, player.armor, player.health = now, armor, health
    player.pos = {x=pos.x,y=pos.y,z=pos.z}
    player.samples = player.samples+1
    if armor == 0 then
        player.burst, player.lastHit = nil,nil
        player.floor = 0
        return
    end
    if armor > previousArmor then
        player.burst=nil
        self:alert('recovery',playerId,{before=previousArmor,after=armor,
            health=health,duration=elapsed(now,player.previousAt),samples=2,
            distance=math.sqrt(distance(pos,self.center)),syncAge=0})
    elseif armor < previousArmor or health < previousHealth then
        player.burst=nil
    end
    local burst=player.burst
    if burst and burst.sealed then
        burst.samplesAfter=burst.samplesAfter+1
    end
end

function Monitor:onHit(shooterId, targetId, weapon, amount, source)
    if not self.enabled or not id(shooterId) or not id(targetId) or shooterId==targetId then return end
    weapon=tonumber(weapon)
    if not number(weapon) or weapon<22 or weapon>34 or weapon%1~=0 then return end
    if source~='bullet' and source~='giveDamage' then return end
    if source=='giveDamage' and (not number(amount) or amount<=0 or amount>500) then return end
    local now, player=self.clock(),self.players[targetId]
    if not player or not self.center or player.armor<=0 or player.health<=0
        or elapsed(now,player.since)<self.config.warmup
        or elapsed(now,player.at)>500 or distance(player.pos,self.center)>self.config.radius^2 then return end
    if player.lastHit and player.lastHit.shooter==shooterId and elapsed(now,player.lastHit.at)<100 then return end
    player.lastHit={shooter=shooterId,at=now}
    local burst=player.burst
    if not burst or elapsed(now,burst.first)>self.config.hitWindow then
        burst={first=now,beforeArmor=player.armor,beforeHealth=player.health,hits=0,
            reports=0,amount=0,samplesAfter=0,shooters={}}
        player.burst=burst
    end
    if burst.sealed then return end
    burst.hits=burst.hits+1
    burst.weapon=weapon
    burst.shooters[shooterId]=true
    if source=='giveDamage' then burst.reports=burst.reports+1;burst.amount=burst.amount+amount end
    if burst.hits>=self.config.hits then burst.sealed=now end
end

function Monitor:update()
    if not self.enabled then return end
    local now=self.clock()
    for playerId,player in pairs(self.players) do
        if not self.center or elapsed(now,player.at)>self.config.maxGap
            or distance(player.pos,self.center)>self.config.radius^2 then
            self:remove(playerId)
        else
            local burst=player.burst
            if burst and burst.sealed and elapsed(now,burst.sealed)>=self.config.damageWait then
                player.burst=nil
                if elapsed(now,player.at)<=500 and burst.samplesAfter>=2
                    and player.armor==burst.beforeArmor and player.health==burst.beforeHealth
                    then
                    self:alert('block',playerId,{armor=player.armor,health=player.health,
                        hits=burst.hits,reports=burst.reports,amount=burst.amount,weapon=burst.weapon,
                        duration=elapsed(now,burst.first),samples=burst.samplesAfter,
                        distance=math.sqrt(distance(player.pos,self.center)),shooters=burst.shooters,
                        syncAge=elapsed(now,player.at)})
                end
            elseif burst and elapsed(now,burst.first)>self.config.hitWindow then
                player.burst=nil
            end
        end
    end
end

function Monitor:stats()
    local result={tracked=0,withArmor=0,warming=0,analyzing=0}
    if not self.enabled or not self.center then return result end
    local now=self.clock()
    for _,player in pairs(self.players) do
        if elapsed(now,player.at)<=self.config.maxGap
            and distance(player.pos,self.center)<=self.config.radius^2
            and player.health>0 then
            result.tracked=result.tracked+1
            if player.armor>0 then
                result.withArmor=result.withArmor+1
                if elapsed(now,player.since)<self.config.warmup then
                    result.warming=result.warming+1
                else
                    result.analyzing=result.analyzing+1
                end
            end
        end
    end
    return result
end

function Monitor:takeAlerts()
    local alerts=self.alerts
    self.alerts={}
    return alerts
end

return Monitor
