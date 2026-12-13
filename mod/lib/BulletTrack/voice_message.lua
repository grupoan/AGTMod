local R2 = require 'lib.BulletTrack.r2_prints'
local CurlJob = require 'lib.BulletTrack.curl_job'
local Device = require 'lib.BulletTrack.voice_device'
local clock = require 'lib.BulletTrack.obs_codec'
local M = {}
local Voice = {}
Voice.__index = Voice

local MAX_FILE = Device.maxBytes + 44
local MAX_QUEUE = 5
local MAX_AGE = 45
local MARKER = '[AGT-A1]'
-- Sender playback enabled again for audio delivery tests.
local PLAY_OWN_MESSAGES = true

local function littleEndian(value, width)
    local bytes = {}
    for i = 1, width do
        bytes[i] = string.char(value % 256)
        value = math.floor(value / 256)
    end
    return table.concat(bytes)
end

local function wavHeader(bytes)
    return 'RIFF' .. littleEndian(bytes + 36, 4) .. 'WAVEfmt '
        .. littleEndian(16, 4) .. littleEndian(1, 2) .. littleEndian(1, 2)
        .. littleEndian(Device.rate, 4) .. littleEndian(Device.rate * 2, 4)
        .. littleEndian(2, 2) .. littleEndian(16, 2) .. 'data' .. littleEndian(bytes, 4)
end

function M.readWav(path)
    local file = io.open(path, 'rb')
    if not file then return end
    local data = file:read(MAX_FILE + 1)
    file:close()
    if not data or #data <= 44 or #data > MAX_FILE or #data % 2 ~= 0 then return end
    if data:sub(1, 44) ~= wavHeader(#data - 44) then return end
    return data, math.ceil((#data - 44) * 1000 / (Device.rate * 2))
end

function M.parse(text)
    if type(text) ~= 'string' or #text > 512 then return end
    text = text:gsub('{%x%x%x%x%x%x%x?%x?}', '')
    local prefix, digest = text:match('^%s*%*%* Chat dos Admins?:%s*(.-)%[AGT%-A1%]%s+(%x+)%s*%*%*%s*$')
    if not digest or #digest ~= 64 then return end
    local sender = prefix:match('^([^%s:]+)%s*:%s*$')
        or prefix:match('^([^%s:]+)%s+%(%d+%)%s*:%s*$')
    if prefix ~= '' and not sender then return end
    if sender then sender = (sender:gsub('%(%d+%)$', '')):sub(1, 24) end
    return digest:lower(), sender or 'Um admin'
end

function M.new(message)
    return setmetatable({message = message, queue = {}, seen = {}, serial = 0}, Voice)
end

function Voice:receive(text)
    local digest, sender = M.parse(text)
    if not digest then return end
    local now = os.time()
    if (self.seen[digest] or 0) > now or #self.queue >= MAX_QUEUE then return end
    for hash, expires in pairs(self.seen) do
        if expires <= now then self.seen[hash] = nil end
    end
    self.seen[digest] = now + 60
    self:enqueue(digest, sender, now)
end

function Voice:onlineReceipt(item,status,code)
    if self.online then pcall(self.online.receipt,self.online,item,status,code)end
end

function Voice:enqueue(digest, sender, now, own)
    local item = {digest = digest, sender = sender, expires = now + MAX_AGE, own = own}
    self:onlineReceipt(item,'received')
    if own then
        if #self.queue >= MAX_QUEUE then table.remove(self.queue, #self.queue) end
        table.insert(self.queue, 1, item)
    else
        self.queue[#self.queue + 1] = item
    end
end

function Voice:reset()
    for _,item in ipairs(self.queue)do self:onlineReceipt(item,'failed','cancelled')end
    if self.download then self:onlineReceipt(self.download.item,'failed','cancelled')end
    self.queue, self.seen = {}, {}
    self.cancelRequested = true
    if self.upload then self.upload.discard = true end
    if self.download then self.download.discard = true end
end

function Voice:stopPlayback()
    if self.playing and Device.stopPlayback() then
        self.playing = nil
        return true
    end
    return not self.playing
end

function Voice:stopRecording(send)
    local record = self.record
    if not record then return true end
    local data, code = Device.stop(record.device, send and not record.discard)
    if not data then
        record.discard = true
        if record.stopError ~= code then self.message('Falha ao liberar microfone (Windows ' .. tostring(code) .. ').') end
        record.stopError = code
        return false
    end
    self.record = nil
    if type(data) ~= 'string' then return true end
    if #data < Device.rate then self.message('Segure '..(self.keyLabel and self.keyLabel()or'F11')..' por pelo menos meio segundo.'); return true end

    local path, tempError = CurlJob.tempFile('.wav')
    if not path then self.message(tempError); return true end
    record.path = path
    local file = io.open(record.path, 'wb')
    if not file then
        os.remove(record.path)
        self.message('Nao foi possivel salvar o audio temporario.')
        return true
    end
    local written = file:write(wavHeader(#data), data)
    local closed = file:close()
    if not written or not closed then
        os.remove(record.path)
        self.message('Nao foi possivel salvar o audio temporario.')
        return true
    end
    local job, err = R2.start(record.path, record.path .. '.response', 'voice')
    if not job then
        os.remove(record.path)
        self.message(err)
    else
        self.upload = {job = job, path = record.path}
        self.message('Enviando audio...')
    end
    return true
end

function Voice:startRecording(directory, now)
    if self.upload then self.message('Aguarde o envio do audio anterior.'); return end
    local allowed, err = R2.canUpload()
    if not allowed then self.message(err); return end
    if not self:stopPlayback() then self.message('Aguarde o audio atual terminar.'); return end
    local device, code, unfinished = Device.start()
    if not device then
        if unfinished then self.record = {device = unfinished, discard = true, started = now} end
        self.message('Microfone indisponivel (Windows ' .. tostring(code) .. ').')
        return
    end
    self.record = {device = device, started = now}
    self.message('Gravando. Solte '..(self.keyLabel and self.keyLabel()or'F11')..' para enviar (ate 20 s).')
end

function Voice:update(held, enabled, canRecord, directory)
    local pressed = held and self.keyHeld == false
    self.keyHeld = held
    local now = clock.tick()
    if not enabled or self.cancelRequested then
        self:reset()
        local recordClosed = self:stopRecording(false)
        local playbackStopped = self:stopPlayback()
        self.cancelRequested = not (recordClosed and playbackStopped)
        pressed = false
    end

    if self.record then
        if not canRecord or self.record.discard then
            self:stopRecording(false)
        elseif not held or clock.elapsed(now, self.record.started) >= Device.maxSeconds * 1000 then
            self:stopRecording(true)
        end
    elseif enabled and canRecord and pressed and not self.cancelRequested then
        self:startRecording(directory, now)
    end

    local upload = self.upload
    if upload and R2.poll(upload.job) then
        self.upload = nil
        os.remove(upload.path)
        if not upload.discard and enabled then
            local digest = upload.job.digest
            if upload.job.link and digest then
                self.seen[digest] = os.time() + 60
                local ok, result = pcall(sampSendChat, '@' .. MARKER .. ' ' .. digest)
                local sent = ok and result ~= false
                if sent and self.online then pcall(self.online.published,self.online,digest)end
                if sent and PLAY_OWN_MESSAGES then self:enqueue(digest, nil, os.time(), true) end
                self.message(sent and 'Audio enviado no chat dos admins.' or 'Falha ao avisar os admins.')
            else
                self.message(upload.job.error or 'Falha ao enviar audio.')
            end
        end
    end

    if self.playing and clock.elapsed(now, self.playing.started) >= self.playing.duration + 150 then self:stopPlayback() end
    local download = self.download
    if download and CurlJob.poll(download.job) then
        local expired = os.time() > download.item.expires
        if expired then self:onlineReceipt(download.item,'failed','expired')end
        if download.discard or expired or not enabled or (not self.playing and not self.record) then
            self.download = nil
            if not download.discard and enabled and not expired then
                local wav, duration
                if download.job.exitCode == 0 then wav, duration = M.readWav(download.job.out) end
                if wav and R2.fileDigest(download.job.out) == download.item.digest then
                    self:onlineReceipt(download.item,'downloaded')
                    local buffer = Device.play(wav)
                    if buffer then
                        self.playing = {buffer = buffer, started = now, duration = duration}
                        self:onlineReceipt(download.item,'playing')
                        self.message(download.item.own and 'Reproduzindo seu audio.' or ('Audio de ' .. download.item.sender .. '.'))
                    else
                        self:onlineReceipt(download.item,'failed','device')
                        self.message('O Windows nao conseguiu reproduzir o audio.')
                    end
                else
                    self:onlineReceipt(download.item,'failed',download.job.exitCode==0 and'invalid_wav'or'download')
                    self.message(download.item.own and 'Nao foi possivel carregar seu audio.'
                        or ('Nao foi possivel carregar o audio de ' .. download.item.sender .. '.'))
                end
            end
            os.remove(download.job.out)
        end
    end

    for index=#self.queue,1,-1 do if os.time()>self.queue[index].expires then self:onlineReceipt(self.queue[index],'failed','expired');table.remove(self.queue,index)end end
    if enabled and not self.download and #self.queue > 0 and not(R2.remoteSession and not R2.remote)then
        local item = table.remove(self.queue, 1)
        if os.time() <= item.expires then
            local url, err = R2.publicLink(item.digest, 'voice')
            if url then
                self.serial = self.serial + 1
                local path = directory .. '\\voice-recv-' .. self.serial .. '.wav'
                local args = string.format('--fail --proto "=https" --connect-timeout 8 --max-filesize %d --url "%s"', MAX_FILE, url)
                local job, problem = CurlJob.start(args, path, 20, true)
                if job then self.download = {job = job, item = item} else self:onlineReceipt(item,'failed','download');self.message(problem) end
            else
                self:onlineReceipt(item,'failed','download');self.message(err)
            end
        else self:onlineReceipt(item,'failed','expired')end
    end
end

function Voice:close()
    self:reset()
    self:stopRecording(false)
    self:stopPlayback()
end

-- Presence and audio receipts share the voice module to preserve the loader allowlist.
local Presence={};Presence.__index=Presence
local receiptRank={received=1,downloaded=2,failed=3,playing=4}
function M.onlineId()
 local ffi=require 'ffi'
 pcall(ffi.cdef,'long __stdcall BCryptGenRandom(void*,unsigned char*,unsigned long,unsigned long);')
 local bytes=ffi.new('unsigned char[16]')
 if ffi.load('bcrypt').BCryptGenRandom(nil,bytes,16,2)~=0 then return nil end
 return(ffi.string(bytes,16):gsub('.',function(c)return string.format('%02x',c:byte())end))
end
function M.newPresence(options)
 options=options or{}
 return setmetatable({ui=options.ui,encode=options.encode or tostring,decode=options.decode or tostring,
  now=options.now or clock.tick,wall=options.wall or os.time,id=options.id or M.onlineId,
  start=options.start or CurlJob.start,poll=options.poll or CurlJob.poll,
  readConfig=options.readConfig or R2.onlineConfig or function()return{}end,version=options.version or'0.0.0',
  window=options.ui and options.ui.ImBool(false)or{v=false},admins={},pending={},bindings={},publishQueue={},receipts={},
  status='Aguardando conexao.',nextAt=0,retryAt=0,failures=0},Presence)
end
function Presence:reset()
 if self.team then self.team:reset()end
 if self.job then self.job.discard=true end
 self.room=nil;self.session=nil;self.admins={};self.pending={};self.bindings={};self.receipts={};self.publishQueue={};self.delivery=nil;self.lastSent=nil
 self.lastSuccess=nil;self.nextAt=0;self.retryAt=0;self.failures=0;self.lastStart=nil;self.status='Sem conexao com o servidor.'
end
function Presence:configure()
 local ok,config=pcall(self.readConfig)
 if not ok or type(config)~='table'then config={}end
 local endpoint=config.Endpoint;local token=config.Token
 if type(endpoint)~='string'or not endpoint:match('^https://[%w%.%-]+/?$')or type(token)~='string'or#token<32 or#token>256 or token:find('[^%w%._%-]')then
  self.status=R2.remoteStatus or'Aguardando vinculo automatico com a API.';return false
 end
 self.endpoint=endpoint:gsub('/$','');self.token=token;return true
end
function Presence:published(digest)
 if not self.session or type(digest)~='string'or#digest~=64 then return end
 local id=self.id();if not id then return end
 self.lastSent=id;self.delivery=nil
 self.publishQueue[#self.publishQueue+1]={id=id,digest=digest,queued=self.now()}
 while#self.publishQueue>5 do table.remove(self.publishQueue,1)end
 self.nextAt=0
 return id
end
function Presence:receipt(item,status,errorCode)
 if not self.session or not item or item.own or not receiptRank[status]or type(item.digest)~='string'or type(item.sender)~='string'then return end
 local key=item.digest..':'..item.sender:lower();local old=self.pending[key]
 if status=='received'then self.bindings[key]=nil end
 local binding=self.bindings[key]
 if binding and clock.elapsed(self.now(),binding.queued)<=90000 then
  if self:receiptCount()<30 then self.receipts[binding.id..':'..status]={id=binding.id,status=status,error=errorCode};self.nextAt=0 end
  return
 end
 if not old and self:pendingCount()>=20 then return end
 if old and receiptRank[old.status]>receiptRank[status]then return end
 self.pending[key]={digest=item.digest,sender=item.sender,status=status,error=errorCode,queued=old and old.queued or self.now()}
 self.nextAt=0
end
function Presence:pendingCount()local n=0;for _ in pairs(self.pending)do n=n+1 end;return n end
function Presence:open()self.window.v=not self.window.v;self.nextAt=0 end
function Presence:activeRows()
 if not self.lastSuccess or clock.elapsed(self.now(),self.lastSuccess)>=120000 then return{}end
 local rows={}
 for _,row in ipairs(self.admins)do
  if type(row)=='table'and type(row.nick)=='string'and#row.nick<=24 and row.nick:match('^[%w_%[%]%(%)%.$@=%-]+$')and type(row.version)=='string'and row.version:match('^%d+%.%d+%.%d+$')and(row.mode=='admin'or row.mode=='cbf')and type(row.voice)=='boolean'and type(row.lastSeen)=='number'and self.serverTime-row.lastSeen+clock.elapsed(self.now(),self.lastSuccess)<120000 then rows[#rows+1]=row end
 end
 return rows
end
function Presence:resolve(messages,serverTime)
 for key,event in pairs(self.pending)do
  local age=clock.elapsed(self.now(),event.queued)
  if age>90000 then self.pending[key]=nil
  else
   local selected
   for _,message in ipairs(messages)do
    if type(message)=='table'and message.digest==event.digest and type(message.sender)=='string'and message.sender:lower()==event.sender:lower()
      and type(message.id)=='string'and#message.id==32 and message.id:match('^%x+$')and type(message.createdAt)=='number'
      and serverTime-message.createdAt>=0 and serverTime-message.createdAt<=age+30000 and(not selected or message.createdAt>selected.createdAt)then selected=message end
   end
   if selected then
    local r={id=selected.id,status=event.status,error=event.error};local id=r.id..':'..r.status
    if not self.receipts[id]and self:receiptCount()<30 then self.receipts[id]=r end
    self.bindings[key]={id=r.id,queued=event.queued}
    self.pending[key]=nil;self.nextAt=0
   end
  end
 end
end
function Presence:receiptCount()local n=0;for _ in pairs(self.receipts)do n=n+1 end;return n end
function Presence:fail()
 self.failures=math.min(self.failures+1,4);self.retryAt=self.wall()+math.min(120,10*2^(self.failures-1))
 self.status='API indisponivel; tentando novamente. Lista antiga expira automaticamente.'
end
function Presence:update(actor,enabled)
 if self.team then self.team:tick()end
 local now=self.now()
 if self.job and self.poll(self.job)then
  local job=self.job;self.job=nil
  if not job.discard and self.room then
   local ok,data=pcall(decodeJson,job.body or'')
   if job.exitCode==0 and ok and type(data)=='table'and data.schema==1 and type(data.serverTime)=='number'and type(data.admins)=='table'and type(data.messages)=='table'and type(data.accepted)=='table'then
    self.failures=0;self.retryAt=0;self.lastSuccess=now;self.serverTime=data.serverTime
    if job.wantAdmins then self.admins=data.admins end
    self.delivery=type(data.delivery)=='table'and data.delivery or nil
    local accepted={};for _,id in ipairs(data.accepted.publish or{})do accepted[id]=true end
    for i=#self.publishQueue,1,-1 do if accepted[self.publishQueue[i].id]then table.remove(self.publishQueue,i)end end
    for _,id in ipairs(data.accepted.receipts or{})do self.receipts[id]=nil end
    self:resolve(data.messages,data.serverTime)
    if self.team then self.team:onSync(data.team,job)end
    self.status='Conectado. Presenca informada pelos mods; nao e a lista oficial de cargos.'
    self.nextAt=self.wall()+(self.team and(actor and actor.mode=='cbf'and 2 or 10)or(self.window.v and 10 or 60))
   else self:fail()end
  end
 end
 if not enabled or type(actor)~='table'or not actor.room or not actor.nick then
  if self.room then self:reset()end
  if not enabled then self.status='Presenca desativada em /agt config.'end
  return
 end
 if self.room and R2.clientConnection and self.token~=R2.clientConnection.Token then
  if self:configure()then self.retryAt=0 end
 end
 if not self.room and R2.clientConnection then self.retryAt=0 end
 if self.wall()<self.retryAt then return end
 for key,event in pairs(self.pending)do if clock.elapsed(now,event.queued)>90000 then self.pending[key]=nil end end
 for key,event in pairs(self.bindings)do if clock.elapsed(now,event.queued)>90000 then self.bindings[key]=nil end end
 if self.room~=actor.room then
  self:reset();if not self:configure()then self.retryAt=self.wall()+30;return end
  self.session=self.id();if not self.session then self.status='Falha ao gerar sessao.';self.retryAt=self.wall()+30;return end
  self.room=actor.room
 end
 if self.job or self.wall()<self.retryAt then return end
 if self.lastStart and clock.elapsed(now,self.lastStart)<2000 then return end
 local receipts={};for _,r in pairs(self.receipts)do receipts[#receipts+1]=r;if#receipts>=10 then break end end
 local publishes={};for i=#self.publishQueue,1,-1 do if clock.elapsed(now,self.publishQueue[i].queued)>90000 then table.remove(self.publishQueue,i)end end
 for i=1,math.min(2,#self.publishQueue)do local p=self.publishQueue[i];publishes[#publishes+1]={id=p.id,digest=p.digest}end
 local urgent=#receipts>0 or#publishes>0 or self:pendingCount()>0 or(self.team and#self.team.actions>0)
 if not urgent and self.wall()<self.nextAt then return end
 local body={schema=1,room=self.room,actor={session=self.session,nick=actor.nick,version=self.version,mode=actor.mode or'admin',voice=actor.voice==true},
  publish=publishes,receipts=receipts,wantAdmins=self.window.v==true,lastSent=self.lastSent}
 if self.team then
  local key=self.team:key()
  if key then body.actor.ownerKey=key;body.actor.clan=actor.clan or'';body.team=self.team:request()end
 end
 local ok,json=pcall(encodeJson,body);if not ok or type(json)~='string'or#json>32768 then self:fail();return end
 json=json:gsub('("publish"%s*:%s*){}','%1[]'):gsub('("receipts"%s*:%s*){}','%1[]'):gsub('("actions"%s*:%s*){}','%1[]')
 local function quoted(s)return'"'..s:gsub('\\','\\\\'):gsub('"','\\"'):gsub('\r','\\r'):gsub('\n','\\n')..'"'end
 local config='header = '..quoted('Authorization: Bearer '..self.token)..'\nheader = "Content-Type: application/json"\nrequest = "POST"\ndata = '..quoted(json)..'\n'
 self.job=self.start('--config - --fail --proto "=https" --connect-timeout 5 --max-filesize 262144 "'..self.endpoint..'/api/sync"','.json',10,false,config)
 self.lastStart=now
 if self.job then self.job.teamGeneration=self.team and self.team.generation;self.job.wantAdmins=body.wantAdmins;self.status='Sincronizando admins...'else self:fail()end
end
function Presence:draw()
 if not self.window.v or not self.ui then return end
 local ui=self.ui;local sw,sh=getScreenResolution();local width=math.min(540,sw-24)
 ui.SetNextWindowPos(ui.ImVec2(sw/2,sh/2),ui.Cond.FirstUseEver,ui.ImVec2(.5,.5))
 ui.SetNextWindowSize(ui.ImVec2(width,math.min(400,sh-32)),ui.Cond.FirstUseEver)
 local visible=ui.Begin('ADMINS ONLINE | AdminGT',self.window,ui.WindowFlags.NoCollapse)
 if visible then
  if self.team and self.team:tabs()then self.team:draw();ui.End();return end
  local rows=self:activeRows()
  ui.TextColored(ui.ImVec4(.35,.85,.95,1),tostring(#rows)..' admins com o mod ativo')
  ui.PushTextWrapPos(0);ui.TextDisabled(self.encode(self.status));ui.PopTextWrapPos()
  if ui.Button('Atualizar')then self.nextAt=0;self.retryAt=0 end
  ui.SameLine();ui.TextDisabled('Ativo: contato nos ultimos 2 minutos')
  ui.Separator();ui.BeginChild('##AdminGTOnlineRows',ui.ImVec2(0,math.max(80,math.min(190,sh*.30))),true)
  ui.Columns(4,'##admins-columns',false)
  local inner=math.max(180,(type(ui.GetWindowWidth)=='function'and ui.GetWindowWidth()or width)-30)
  ui.SetColumnWidth(0,inner*.48);ui.SetColumnWidth(1,inner*.20);ui.SetColumnWidth(2,inner*.17)
  for _,label in ipairs{'ADMIN','VERSAO','MODO','VOZ'}do ui.TextDisabled(label);ui.NextColumn()end
  ui.Separator()
  for _,row in ipairs(rows)do
   ui.TextUnformatted(self.encode(row.nick));ui.NextColumn()
   ui.TextColored(row.version==self.version and ui.ImVec4(.45,.9,.65,1)or ui.ImVec4(1,.75,.35,1),row.version);ui.NextColumn()
   ui.TextUnformatted(row.mode:upper());ui.NextColumn();ui.TextUnformatted(row.voice and'ON'or'OFF');ui.NextColumn()
  end
  ui.Columns(1)
  if#rows==0 then ui.TextDisabled('Nenhum admin confirmado pela API.')end
  ui.EndChild();ui.TextDisabled('Versao diferente da sua aparece em amarelo.')
  if self.lastSent then
   ui.Separator()
   local labels={pending='Aguardando',received='Recebido',downloaded='Baixado',playing='Reproducao iniciada',failed='Falhou'}
   if self.delivery and type(self.delivery.recipients)=='table'then
    local n=0;for _,r in ipairs(self.delivery.recipients)do if r.status=='playing'then n=n+1 end end
    if ui.CollapsingHeader('Ultimo audio: '..n..'/'..#self.delivery.recipients..' iniciaram reproducao')then
     for i,r in ipairs(self.delivery.recipients)do if i>200 then break end
      if type(r.nick)=='string'and#r.nick<=24 then ui.TextUnformatted(self.encode(r.nick)..' - '..(labels[r.status]or'Sem confirmacao'))end
     end
    end
   else ui.TextDisabled('Ultimo audio: aguardando confirmacao da API.')end
  end
 end
 ui.End()
end
local Team={};Team.__index=Team
function M.attachTeam(parent,options)
 local t=setmetatable({parent=parent,options=options or{},actions={},data={notices={},claims={},help={},profiles={},matches={}},ready=false,tab='Admins',generation=0,seen={},toasts={},status='Aguardando API da equipe.'},Team)
 parent.team=t;return t
end
function Team:key()return self.options.identity and self.options.identity()end
function Team:queue(op,fields,callback)
 if not self.parent.session or not self:key()or not self.ready then self.status='Aguarde a sincronizacao da equipe.';return false end
 if#self.actions>=12 then self.status='Aguarde as operacoes pendentes.';return false end
 local a={op=op,requestId=self.parent.id()};if not a.requestId then self.status='Falha ao gerar identificador da operacao.';return false end
 for k,v in pairs(fields or{})do a[k]=v end
 self.actions[#self.actions+1]={value=a,callback=callback,at=self.parent.now()};self.parent.nextAt=0;return a.requestId
end
function Team:reset()
 local actions=self.actions;self.actions={};self.ready=false;self.generation=self.generation+1
 self.data={notices={},claims={},help={},profiles={},matches={}};self.seen={};self.toasts={};self.waiting=nil
 for _,a in ipairs(actions)do if a.callback then pcall(a.callback,{ok=false,code='disconnected'})end end
end
function Team:tick()
 for i=#self.actions,1,-1 do local a=self.actions[i]
  if clock.elapsed(self.parent.now(),a.at)>60000 then table.remove(self.actions,i);self.status='Operacao sem confirmacao. Confira antes de repetir.';if a.callback then pcall(a.callback,{ok=false,code='timeout'})end end
 end
 if self.options.tick then self.options.tick(self)end
end
function Team:request()
 local actions={};if self.actions[1]then actions[1]=self.actions[1].value end
 return{schema=1,wantBoard=true,wantProfiles=self.tab=='Perfis',actions=actions}
end
local teamErrors={claim_taken='RPT ja esta com outro admin.',report_finished='RPT ja foi concluido.',own_clan='RPT da sua torcida bloqueado.',not_owner='Essa operacao pertence a outro admin.',help_taken='Outro admin ja aceitou.',own_request='Seu pedido precisa de outro admin.',profile_conflict='O perfil mudou. Atualize a lista antes de salvar.',profile_not_found='Perfil nao encontrado.',cbf_conflict='A partida mudou. Confira o placar e repita a acao.',cbf_game_active='Ja existe um jogo neste estadio. O painel sera sincronizado.',cbf_game_changed='A partida foi encerrada ou alterada.',cbf_uncertain='Envio incerto: confira o LOG e a partida.',timeout='API sem confirmacao; confira antes de repetir.'}
function Team:onSync(data,job)
 if job.teamGeneration~=self.generation then return end
 if type(data)~='table'or data.schema~=1 then self.ready=false;self.status='A API precisa da atualizacao da equipe.';return end
 self.ready=true
 for _,name in ipairs{'notices','claims','help','profiles','matches'}do if type(data[name])=='table'then
  local rows=data[name]
  if(name=='claims'or name=='help')and self.options.allowed then local visible={};for _,row in ipairs(rows)do if type(row)=='table'and self.options.allowed(row.nickname)then visible[#visible+1]=row end end;rows=visible end
  self.data[name]=rows
 end end
 for _,r in ipairs(type(data.results)=='table'and data.results or{})do
  for i=#self.actions,1,-1 do local a=self.actions[i]
   if a.value.requestId==r.requestId then
    table.remove(self.actions,i);self.status=r.ok and'Operacao sincronizada.'or(teamErrors[r.code]or'Nao foi possivel concluir a operacao.')
    if a.callback then local ok=pcall(a.callback,r);if not ok then self.status='Falha local apos sincronizar. Confira o LOG.'end end
   end
  end
 end
 for _,n in ipairs(self.data.notices)do if type(n)=='table'and not n.read and not n.mine and not self.seen[n.id]then self.seen[n.id]=true;self:toast('NOVO RECADO',tostring(n.author)..': '..tostring(n.title))end end
 for _,h in ipairs(self.data.help)do if type(h)=='table'and not h.mine and h.status=='open'and not self.seen[h.id]then self.seen[h.id]=true;self:toast('SEGUNDA OPINIAO',tostring(h.author)..' pede ajuda com '..tostring(h.nickname),h.nickname)end end
 if self.options.board then self.options.board(self)end
end
function Team:toast(title,text,target)
 if#self.toasts<5 then self.toasts[#self.toasts+1]={title=title,text=text:sub(1,200),target=target}end
end
function Team:hasToast()
 if self.toastItem and clock.elapsed(self.parent.now(),self.toastItem.at)>6500 then self.toastItem=nil end
 if self.toastItem and self.toastItem.target and self.options.allowed and not self.options.allowed(self.toastItem.target)then self.toastItem=nil end
 while not self.toastItem and#self.toasts>0 do local item=table.remove(self.toasts,1)
  if not item.target or not self.options.allowed or self.options.allowed(item.target)then self.toastItem=item;self.toastItem.at=self.parent.now()end
 end
 return self.toastItem~=nil
end
function Team:drawToast(hidden)
 if self.toastItem and self.toastItem.target and self.options.allowed and not self.options.allowed(self.toastItem.target)then self.toastItem=nil end
 if hidden or not self:hasToast()then return end
 local ui=self.parent.ui;local sw,sh=getScreenResolution();local f=ui.WindowFlags
 ui.SetNextWindowPos(ui.ImVec2(sw/2,sh*.24),ui.Cond.Always,ui.ImVec2(.5,0));ui.SetNextWindowSize(ui.ImVec2(math.min(400,sw-24),0),ui.Cond.Always)
 local show=ui.Begin('##AdminGTEquipeAviso',nil,f.NoTitleBar+f.NoResize+f.NoMove+f.NoInputs+f.NoSavedSettings+f.AlwaysAutoResize+f.NoFocusOnAppearing)
 if show then ui.PushTextWrapPos(0);ui.TextUnformatted(self.toastItem.title);ui.Separator();ui.TextUnformatted(self.toastItem.text);ui.TextDisabled('/agt recados ou /agt ajuda');ui.PopTextWrapPos()end;ui.End()
end
function Team:match(city)
 for _,m in ipairs(self.data.matches)do if m.city==city then return m end end
end
function Team:claim(nickname)
 if self.options.allowed and not self.options.allowed(nickname)then return end
 for _,c in ipairs(self.data.claims)do if type(c.nickname)=='string'and c.nickname:lower()==tostring(nickname):lower()then return c end end
end
function Team:reportTime(info)
 local p=self.parent;local delta=clock.elapsed(info and info.receivedTick or p.now(),p.lastSuccess or p.now());if delta>2147483647 then delta=delta-4294967296 end
 return math.floor((p.serverTime or p.wall()*1000)+delta)
end
function Team:closed(info)
 if not self.ready or not info then return false end
 local c=self:claim(info.nickname);return c and c.status=='closed'and self:reportTime(info)<=c.closedAt or false
end
function Team:unavailable(info)
 if not self.ready or not self.parent.lastSuccess or clock.elapsed(self.parent.now(),self.parent.lastSuccess)>120000 then return false end
 local c=self:claim(info and info.nickname)
 return c and((c.status=='claimed'and not c.mine and c.leaseUntil>((self.parent.serverTime or 0)+clock.elapsed(self.parent.now(),self.parent.lastSuccess)))or(c.status=='closed'and self:reportTime(info)<=c.closedAt))or false
end
function Team:acquire(id,info,callback)
 return self:queue('claim_acquire',{nickname=info.nickname,targetId=id,reason=self.parent.encode((info.reason or'Atendimento'):sub(1,120)),reportedAt=self:reportTime(info)},callback)
end
function Team:open(tab)self.tab=tab or'Admins';self.parent.window.v=true;self.parent.nextAt=0 end
function Team:buffers()
 if self.title then return end;local ui=self.parent.ui
 self.title=ui.ImBuffer(256);self.body=ui.ImBuffer(2048);self.helpReason=ui.ImBuffer(768);self.profileName=ui.ImBuffer(128);self.profileName.v='Meu PC';self.linkCode=ui.ImBuffer(129)
end
function Team:tabs()
 self:buffers();local ui=self.parent.ui
 for i,name in ipairs{'Admins','RPTs','Ajuda','Recados','Perfis','CBF'}do
  if i>1 then ui.SameLine()end
  if ui.Button((self.tab==name and'['..name..']'or name)..'##teamtab'..i)then self.tab=name;self.parent.nextAt=0 end
 end
 ui.Separator();return self.tab~='Admins'
end
function Team:draw()
 if self.options.allowed then for _,kind in ipairs{'claims','help'}do local visible={};for _,row in ipairs(self.data[kind])do if self.options.allowed(row.nickname)then visible[#visible+1]=row end end;self.data[kind]=visible end end
 local ui=self.parent.ui;local encode=function(v)return tostring(v or'')end
 ui.PushTextWrapPos(0);ui.TextDisabled(encode(self.status));ui.PopTextWrapPos()
 if not self.ready then ui.TextDisabled('Aguardando API atualizada e identificacao individual.');return end
 if self.tab=='Recados'then
  if ui.CollapsingHeader('Novo recado')then
   ui.InputText('Titulo',self.title);ui.InputTextMultiline('Mensagem',self.body,ui.ImVec2(-1,65))
   if ui.Button('Publicar recado')then self:queue('notice_post',{title=self.title.v,body=self.body.v},function(r)if r.ok then self.title.v='';self.body.v=''end end)end
  end
  ui.BeginChild('##teamNotices',ui.ImVec2(0,0),true);ui.PushTextWrapPos(0)
  for _,n in ipairs(self.data.notices)do
   ui.TextUnformatted(encode(tostring(n.title)..' | '..tostring(n.author)));ui.TextUnformatted(encode(tostring(n.body)))
   ui.TextDisabled(tostring(n.readCount or 0)..' leituras')
   if not n.read then if ui.Button('Confirmar leitura##'..n.id)then self:queue('notice_read',{id=n.id})end else ui.TextDisabled('Leitura confirmada')end
   if n.mine then if ui.Button('Encerrar recado##'..n.id)then self:queue('notice_close',{id=n.id})end end;ui.Separator()
  end
  ui.PopTextWrapPos();ui.EndChild()
 elseif self.tab=='RPTs'then
  ui.TextDisabled('O * assume um RPT livre. O responsavel e confirmado pela API.')
  ui.BeginChild('##teamClaims',ui.ImVec2(0,0),true);ui.PushTextWrapPos(0)
  for _,c in ipairs(self.data.claims)do
   ui.TextUnformatted(encode(c.nickname..' | '..(c.status=='closed'and'Concluido'or c.owner)))
   if c.mine and c.status=='claimed'then
    if ui.Button('Concluir##'..c.nickname)then self:queue('claim_finish',{nickname=c.nickname,result='Atendimento concluido'})end
    ui.SameLine();if ui.Button('Liberar##'..c.nickname)then self:queue('claim_release',{nickname=c.nickname})end
   end
   ui.Separator()
  end
  ui.PopTextWrapPos();ui.EndChild()
 elseif self.tab=='Ajuda'then
  if ui.Button('Usar jogador observado')and self.options.target then self.helpTarget=self.options.target();if self.helpTarget then self.helpReason.v=encode(self.helpTarget.reason or'Preciso de uma segunda opiniao.')end end
  if self.helpTarget then
   ui.TextUnformatted(encode(self.helpTarget.nickname));ui.InputText('Motivo',self.helpReason)
   if ui.Button('Pedir segunda opiniao')then self:queue('help_post',{nickname=self.helpTarget.nickname,targetId=self.helpTarget.id,reason=self.helpReason.v},function(r)if r.ok then self.helpTarget=nil;self.helpReason.v=''end end)end
  end
  ui.Separator();ui.BeginChild('##teamHelp',ui.ImVec2(0,0),true);ui.PushTextWrapPos(0)
  for _,h in ipairs(self.data.help)do
   ui.TextUnformatted(encode(h.author..' | '..h.nickname));ui.TextUnformatted(encode(h.reason))
   if h.status=='open'and not h.mine then
    if ui.Button('Aceitar e observar##'..h.id)then self:queue('help_accept',{id=h.id},function(r)if r.ok and self.options.observe then self.options.observe(h.targetId,h.nickname,h.reason)end end)end
   elseif h.helper~=''then ui.TextDisabled(encode('Acompanhando: '..h.helper))end
   if h.mine or h.helping then if ui.Button('Encerrar pedido##'..h.id)then self:queue('help_close',{id=h.id})end end;ui.Separator()
  end
  ui.PopTextWrapPos();ui.EndChild()
 elseif self.tab=='Perfis'then self:drawProfiles()
 elseif self.tab=='CBF'then
  for i,city in ipairs{'ls','sf','lv'}do if i>1 then ui.SameLine()end;if ui.Button('Estadio '..city:upper())and self.options.joinMatch then self.options.joinMatch(city)end end
  if ui.Button('Compartilhar partida local')and self.options.publishMatch then self.options.publishMatch()end
  ui.PushTextWrapPos(0)
  for _,m in ipairs(self.data.matches)do
   local s=m.state or{};ui.TextUnformatted(encode(m.city:upper()..' | '..tostring(s.teamA)..' ['..tostring(s.scoreA)..']X['..tostring(s.scoreB)..'] '..tostring(s.teamB)))
   ui.TextDisabled(s.finished=='1'and'Encerrado'or'Em andamento')
   if ui.CollapsingHeader('Cartoes compartilhados##'..m.city)then
    for key,value in pairs(s)do
     local hex=key:match('^yellow_(%x+)$')or key:match('^expelled_(%x+)$')
     if hex and key:match('^yellow_')then
      local nickname=s['name_'..hex]or hex:gsub('%x%x',function(b)return string.char(tonumber(b,16))end)
      ui.TextUnformatted(nickname..' | Amarelos: '..tostring(value)..(s['expelled_'..hex]=='1'and' | EXPULSO'or''))
     elseif hex and s['yellow_'..hex]==nil and value=='1'then
      local nickname=s['name_'..hex]or hex:gsub('%x%x',function(b)return string.char(tonumber(b,16))end);ui.TextUnformatted(nickname..' | VERMELHO / EXPULSO')
     end
    end
   end
   if ui.Button('Acompanhar '..m.city:upper())and self.options.joinMatch then self.options.joinMatch(m.city)end
   for _,e in ipairs(m.events or{})do ui.TextUnformatted(encode(tostring(e.author)..' | '..tostring(e.kind)..' '..tostring(e.detail or'')..' | '..tostring(e.status)))end
   ui.Separator()
  end
  ui.PopTextWrapPos()
 end
end
function Team:drawProfiles()
 local ui=self.parent.ui;local encode=function(v)return tostring(v or'')end
 ui.InputText('Nome do perfil',self.profileName)
 if ui.Button('Salvar configuracao atual')and self.options.capture then
  local snapshot=self.options.capture();local revision=0
  for _,p in ipairs(self.data.profiles)do if p.name:lower()==self.profileName.v:lower()then revision=p.revision end end
  self:queue('profile_save',{name=self.profileName.v,revision=revision,snapshot=snapshot})
 end
 for _,profile in ipairs(self.data.profiles)do
  ui.TextUnformatted(encode(profile.name)..' (v'..profile.revision..')');ui.SameLine()
  if ui.Button('Carregar##'..profile.name)then self:queue('profile_load',{name=profile.name},function(r)if r.ok then self.preview=r.profile end end)end
  ui.SameLine();if ui.Button('Excluir##'..profile.name)then self.deleteName=profile.name end
 end
 if self.preview then
  ui.Separator();ui.TextUnformatted(encode('Restaurar: '..self.preview.name..'? Teclas, modulos e paineis.'))
  if ui.Button('Confirmar restauracao')and self.options.apply then local ok,err=self.options.apply(self.preview.snapshot);self.status=ok and'Configuracao salva. Recarregando o mod...'or(err or'Falha ao restaurar.');if ok then self.preview=nil end end
  ui.SameLine();if ui.Button('Cancelar restauracao')then self.preview=nil end
 end
 if self.deleteName then if ui.Button('Confirmar exclusao do perfil')then self:queue('profile_delete',{name=self.deleteName});self.deleteName=nil end end
 if ui.CollapsingHeader('Vincular outro computador')then
  ui.PushTextWrapPos(0);ui.TextUnformatted('Use o mesmo codigo nos seus computadores. Esse codigo da acesso somente aos seus perfis e operacoes da equipe.');ui.PopTextWrapPos()
  if ui.Button(self.showCode and'Ocultar meu codigo'or'Mostrar meu codigo')then self.showCode=not self.showCode end
  if self.showCode then self.codeDisplay=self.codeDisplay or ui.ImBuffer(129);self.codeDisplay.v=self:key()or'';ui.InputText('Seu codigo (Ctrl+C)',self.codeDisplay,ui.InputTextFlags.ReadOnly)end
  ui.InputText('Codigo de vinculo',self.linkCode,ui.InputTextFlags.Password)
  if ui.Button('Vincular este computador')and self.options.link then
   local key=self.linkCode.v:lower()
   if#key~=64 or not key:match('^%x+$')then self.status='Codigo invalido.'
   elseif self.options.link(key)then self:reset();self.linkCode.v='';self.parent.nextAt=0;self.status='Computador vinculado.'else self.status='Nao foi possivel salvar o vinculo.'end
  end
 end
end
M.Team=Team

M.Presence=Presence
-- End presence and audio receipts.

return M
