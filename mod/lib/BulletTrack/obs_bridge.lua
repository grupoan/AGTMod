local codec = require 'lib.BulletTrack.obs_codec'
local M,Bridge = {},{}
Bridge.__index=Bridge

function M.new(options)
    options=options or {}
    return setmetatable({root=options.root or codec.root(),encode=options.encode or tostring,
        decode=options.decode or tostring,clock=options.clock or codec.tick,now=options.now or os.time,
        epoch=tostring(os.time())..'_'..tostring({}):gsub('[^%w]',''),serial=0,events={},completed={},
        evidence={},seen={},ready=false,dirty=true,recordingOffset=0,status={}},Bridge)
end

function Bridge:init()
    self.ready=true
    -- One initial scan; later polls only read newly completed recordings.
    self:readRecordings()
end

function Bridge:readRecordings()
    local rows,offset=codec.lines(self.root..'/recordings.log',self.recordingOffset)
    self.recordingOffset=offset
    for _,row in ipairs(rows) do
        if row.type=='recording' and row.nick and row.path and row.session and row.complete=='1' then
            local unique=row.session..'|'..row.path
            if not self.seen[unique] then
                self.seen[unique]=true
                local key=row.nick:lower()
                self.evidence[key]=self.evidence[key] or {}
                local list=self.evidence[key];list[#list+1]=row
                if #list>10 then table.remove(list,1) end
                if self.loaded then self.completed[#self.completed+1]=row end
            end
        end
    end
    self.loaded=true
end

function Bridge:observe(profile)
    local nick=self.encode(profile.nickname or '')
    local key=tostring(profile.id)..'|'..nick:lower()
    if self.desired and self.desired.active=='1' and self.desired.key==key then
        local reason,reporter=self.encode(profile.reason or ''),self.encode(profile.reporter or '--')
        if self.desired.reason~=reason or self.desired.reporter~=reporter then
            self.desired.reason,self.desired.reporter=reason,reporter
            self:mark('denuncia atualizada',reason)
            self.dirty=true
        end
        return
    end
    self:stop('troca de alvo')
    self.serial=self.serial+1
    self.desired={active='1',key=key,session=self.epoch..'_'..self.serial,nick=nick,
        player_id=tostring(profile.id),reason=self.encode(profile.reason or ''),reporter=self.encode(profile.reporter or '--'),
        confirmed_at=os.date('%d/%m/%Y %H:%M:%S'),controller=self.epoch}
    self.dirty=true
    self:mark('inicio do olhar','espectador confirmado')
end

function Bridge:stop(reason)
    if self.desired and self.desired.active=='1' then
        self:mark('fim do olhar',reason or 'observacao encerrada')
        self.desired.active='0';self.desired.stop_reason=self.encode(reason or 'observacao encerrada')
        self.dirty=true
    end
end

function Bridge:mark(kind,detail)
    if not self.desired or self.desired.active~='1' then return end
    self.events[#self.events+1]={type='event',session=self.desired.session,kind=self.encode(kind),
        detail=self.encode(detail or ''),at=os.date('%d/%m/%Y %H:%M:%S'),tick=tostring(self.clock())}
    if #self.events>256 then table.remove(self.events,1) end
end

function Bridge:process(force)
    if not self.ready then return end
    local tick=self.clock()
    if not force and not self.dirty and self.lastPoll and codec.elapsed(tick,self.lastPoll)<250 then return end
    self.lastPoll=tick
    if self.dirty or not self.lastWrite or codec.elapsed(tick,self.lastWrite)>=500 then
        local desired=self.desired or {active='0',controller=self.epoch}
        desired.heartbeat=tostring(self.now())
        desired.heartbeat_tick=tostring(tick)
        local ok,err=codec.atomic(self.root..'/desired.state',desired)
        self.error=not ok and tostring(err) or nil
        if ok then self.lastWrite=tick;self.dirty=false end
    end
    while #self.events>0 do
        local ok,err=codec.append(self.root..'/events.log',self.events[1])
        if not ok then self.error=tostring(err);break end
        table.remove(self.events,1)
    end
    -- Uma leitura indisponivel nao invalida o ultimo estado confirmado.
    self.status=codec.read(self.root..'/obs.state') or self.status
    self:readRecordings()
end

function Bridge:takeCompleted()
    local completed=self.completed;self.completed={};return completed
end

function Bridge:videos(nickname)
    local rows=self.evidence[self.encode(nickname or ''):lower()] or {}
    local result={}
    for index=#rows,1,-1 do result[#result+1]=rows[index] end
    return result
end

function Bridge:view(nickname)
    local state=self.status
    local age=self.now()-(tonumber(state.heartbeat) or 0)
    if tonumber(state.heartbeat_tick) then
        age=codec.elapsed(self.clock(),tonumber(state.heartbeat_tick))/1000
    end
    local connected=age>=0 and age<=3 and state.protocol=='1'
    local labels={idle='PARADO',starting='INICIANDO',recording='GRAVANDO',paused='PAUSADO',
        stopping='FINALIZANDO',manual='GRAVACAO MANUAL',error='ERRO',reconnecting='RECONECTANDO'}
    local label=connected and (labels[state.state] or 'AGUARDANDO') or 'DESCONECTADO'
    local mine=self.desired and state.session==self.desired.session
    local active=connected and mine and (state.state=='recording' or state.state=='paused' or state.state=='reconnecting')
    if connected and (active or state.state=='manual') then
        label=label..' '..codec.timecode(state.duration_ms):sub(1,8)
    end
    local rows=nickname and self:videos(nickname) or {}
    local previous=rows[1]
    for _,row in ipairs(rows) do if (tonumber(row.nr_count) or 0)>0 then previous=row;break end end
    return {label=label,connected=connected,active=active,paused=active and state.state=='paused',
        reconnecting=active and state.state=='reconnecting',
        error=self.error or (connected and state.error~='' and state.error or nil),
        file=mine and codec.basename(state.path) or '--',previous=previous,
        previousLabel=previous and (codec.basename(previous.path)..' @ '..codec.timecode(previous.nr_last_ms):sub(1,8)) or '--'}
end

function Bridge:close(reason)
    self:stop(reason or 'script encerrado');self:process(true)
end
return M
