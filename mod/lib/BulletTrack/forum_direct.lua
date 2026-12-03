-- Direct asynchronous forum integration. Password is used only for login;
-- the personal cookie jar and event outbox stay in LOCALAPPDATA.
local codec=require 'lib.BulletTrack.obs_codec'
local Curl=require 'lib.BulletTrack.curl_job'
local Html=require 'lib.BulletTrack.forum_html'
local Forum={};Forum.__index=Forum
local ORIGIN='https://www.gtatorcidas.net'
local LOGIN=ORIGIN..'/forum/login/'
local MEDIA='https://pub-7fcc46ca4fed4786aab3139dbb3c67b7.r2.dev/prints/'
local function quote(value)assert(not value:find('["\r\n]'),'Caminho invalido');return '"'..value..'"'end
local function encode(s)return tostring(s):gsub('[^%w%._~%-]',function(c)return string.format('%%%02X',c:byte())end)end
local function formData(values)
    local keys,out={},{};for key in pairs(values)do keys[#keys+1]=key end;table.sort(keys)
    for _,key in ipairs(keys)do out[#out+1]=encode(key)..'='..encode(values[key])end;return table.concat(out,'&')
end
local function absolute(value,base)
    value=Html.decode(value or '')
    if value:sub(1,2)=='//' then value='https:'..value elseif value:sub(1,1)=='/' then value=ORIGIN..value
    elseif value:sub(1,1)=='?' then value=(base or LOGIN):gsub('[?#].*','')..value end
    if value:sub(1,#ORIGIN+7)~=ORIGIN..'/forum/' or value:find('["\r\n ]') then return nil end
    return value
end
local function topicURL(value)
    value=tostring(value or ''):match('^%s*(.-)%s*$'):gsub('[?#].*','')
    if value:sub(-1)~='/'then value=value..'/'end
    local segment=value:match('^https://www%.gtatorcidas%.net/forum/topic/([^/]+)/$')
    if not absolute(value) or not segment or not(segment:match('^%d+$')or segment:match('^%d+%-'))then return nil end
    return value
end
local function fileExists(path)local f=io.open(path,'rb');if f then f:close();return true end;return false end
local function weekKey(topic,member,week)return 't'..topic..'_m'..member..'_w'..week:gsub('%-','')end
local function validLink(value)return type(value)=='string' and value:sub(1,#MEDIA)==MEDIA and value:sub(#MEDIA+1):match('^[%w_%-%.]+%.png$')~=nil end
local function makeDirectories(path)
    local parent=path:match('^(.*)\\[^\\]+$');if parent and not doesDirectoryExist(parent)then createDirectory(parent)end
    if not doesDirectoryExist(path)then createDirectory(path)end
end
function Forum.new(options)
    options=options or {}
    return setmetatable({root=options.root or ((os.getenv('LOCALAPPDATA')or'.')..'\\AdminGT\\Forum'),
        encode=options.encode or tostring,decode=options.decode or tostring,list=options.list,ui=options.ui,
        topic='',username='',memberId=nil,enabled=false,ready=false,
        jobs={},weeks={},statusText='Vincule sua conta em /agt forum.',revision=0},Forum)
end
function Forum:message(value)self.statusText=value;self.revision=self.revision+1 end
function Forum:init()
    if self.ready then return true end
    local ok,err=pcall(function()makeDirectories(self.root);makeDirectories(self.root..'\\outbox');makeDirectories(self.root..'\\backups')end)
    if not ok then return nil,tostring(err)end
    self.cookies=self.root..'\\cookies.secret';self.config=self.root..'\\account.txt';self.ready=true
    local settings=codec.read(self.config)
    if settings then self.topic=topicURL(settings.topic)or self.topic;self.username=settings.username or self.username;self.memberId=tonumber(settings.memberId)or self.memberId end
    self.topicId=self.topic:match('/topic/(%d+)');self.weeks=codec.read(self.root..'\\weeks.txt')or{}
    self.needsLogin=not fileExists(self.cookies);self:scan();return true
end
function Forum:setEnabled(enabled)
    local ok,err=self:init();if not ok then self:message('Forum indisponivel: verifique a pasta local.');return nil,err end
    self.enabled=enabled==true;return true
end
function Forum:files()
    if self.list then return self.list(self.root..'\\outbox')end
    local files={};if type(findFirstFile)~='function'then return files end
    local h,name=findFirstFile(self.root..'\\outbox\\event_*.txt')
    while h and name do if name:match('^event_[%d_]+%.txt$')then files[#files+1]=name end;name=findNextFile(h)end
    if h then findClose(h)end;return files
end
function Forum:scan()
    for _,name in ipairs(self:files())do
        if not self.jobs[name]then local record=codec.read(self.root..'\\outbox\\'..name)
            local time=record and tonumber(record.time)
            if record and record.version=='2'and time and time>1577836800 and time<4102444800 and record.topic and record.memberId then self.jobs[name]={file=name,record=record}end
        end
    end
end
function Forum:save(job)return codec.atomic(self.root..'\\outbox\\'..job.file,job.record)end
function Forum:enqueue(event,nick)
    local ready,err=self:init();if not ready then return nil,err end
    if not self.topicId or not self.memberId then
        self:message('Forum nao vinculado. Evento preservado no TXT local; use /agt forum para vincular os proximos.');return true
    end
    local raw=table.concat({event.kind,event.teamA,event.teamB,event.startPath or'',event.endPath or''},'|')
    local hash=5381;for i=1,#raw do hash=(hash*33+raw:byte(i))%4294967296 end
    local name=string.format('event_%u_%u.txt',event.time,hash)
    if self.jobs[name]then return true end
    local record={version='2',kind=event.kind,teamA=self.encode(event.teamA),teamB=self.encode(event.teamB),time=tostring(event.time),
        startLink=event.startLink or'',endLink=event.endLink or'',nick=self.encode(nick or''),topic=self.topic,memberId=tostring(self.memberId),status='pending'}
    local job={file=name,record=record};local ok,problem=self:save(job);if not ok then return nil,problem end
    self.jobs[name]=job;self:message('Evento guardado para atualizar a resposta da semana.');return true
end
function Forum:fail(message,login)
    if self.active then local r=self.active.record;r.attempts=tostring((tonumber(r.attempts)or 0)+1)
        r.retryAt=tostring(os.time()+math.min(300,15*tonumber(r.attempts)));pcall(self.save,self,self.active)end
    self.active=nil;if login then self.needsLogin=true end;self:message(message)
end
function Forum:request(url,fields,callback,redirects)
    url=absolute(url);if not url then return self:fail('Destino do forum invalido.')end
    local header=Curl.tempFile('.hdr');if not header then return self:fail('Falha ao preparar a consulta do forum.')end
    local input
    local arguments='--proto "=https" --max-filesize 1048576 -b '..quote(self.cookies)..' -c '..quote(self.cookies)..' -D '..quote(header)..' -e '..quote(url)..' -A "AdminGT/2.4.9" '
    if fields then
        input=formData(fields)
        arguments=arguments..'-H "Content-Type: application/x-www-form-urlencoded" --data-binary @- '
    end
    local job=Curl.start(arguments..quote(url),'.html',25,false,input)
    if not job then os.remove(header);return self:fail('Nao foi possivel consultar o forum.')end
    self.network={job=job,header=header,url=url,callback=callback,redirects=redirects or 0}
end
function Forum:processNetwork()
    local n=self.network;if not n or not Curl.poll(n.job)then return end;self.network=nil
    local f=io.open(n.header,'rb');local headers=f and f:read('*a')or'';if f then f:close()end
    os.remove(n.header)
    if n.job.exitCode~=0 then return self:fail('Forum sem resposta. Evento mantido para nova tentativa.')end
    local code;for value in headers:gmatch('HTTP/[%d%.]+%s+(%d%d%d)')do code=tonumber(value)end
    if code and code>=300 and code<400 then
        local location=headers:match('[\r\n][Ll][Oo][Cc][Aa][Tt][Ii][Oo][Nn]:%s*([^\r\n]+)');location=absolute(location,n.url)
        if not location or n.redirects>=4 or code==307 or code==308 then return self:fail('Redirecionamento de login nao confirmado.',true)end
        return self:request(location,nil,n.callback,n.redirects+1)
    end
    if code~=200 then return self:fail('Forum indisponivel (HTTP '..tostring(code or'?')..').')end
    local body=n.job.body or''
    if body:find('cf%-chl%-')or body:find('g%-recaptcha')or body:find('hcaptcha')then return self:fail('O forum pediu uma verificacao adicional. Vinculacao nao concluida.',true)end
    local ok=pcall(n.callback,body);if not ok then self:fail('Resposta do forum nao reconhecida. Evento preservado.')end
end
function Forum:authenticated(html)
    if Html.member(html)~=self.memberId then self:fail('Entre na conta vinculada usando /agt forum.',true);return false end;return true
end
function Forum:login(username,password,topic)
    local ready,problem=self:init();if not ready then return nil,'Nao foi possivel abrir a configuracao local do forum.'end
    if self.network or self.active then return nil,'Aguarde a consulta atual terminar.'end
    topic=topicURL(topic or self.topic);if not topic or username==''or password==''then return nil,'Informe o topico, usuario e senha.'end
    self.needsLogin=true;os.remove(self.cookies);self:message('Vinculando a conta do forum...')
    self:request(LOGIN,nil,function(html)
        local form=Html.form(html,'auth');if not form or not form.fields.password then return self:fail('Formulario de login nao encontrado.',true)end
        form.fields.auth=username;form.fields.password=password;form.fields.remember_me='1'
        self:request(absolute(form.action,LOGIN),form.fields,function()
            self:request(topic,nil,function(page)
                local member=Html.member(page);if not member then return self:fail('Login nao confirmado. Confira o usuario e a senha.',true)end
                self.topic,self.topicId,self.memberId,self.username=topic,topic:match('/topic/(%d+)'),member,username
                local ok=codec.atomic(self.config,{topic=topic,username=username,memberId=member})
                if not ok then return self:fail('Nao foi possivel guardar a vinculacao local.',true)end
                self.needsLogin=false;self.justLinked=true;self:message('Forum vinculado. Os proximos FIM atualizam a resposta da semana.')
            end)
        end)
        password=nil;form.fields.password=nil
    end);return true
end
function Forum:article(html,id)
    for _,a in ipairs(Html.articles(html))do if a.id==tonumber(id)and a.member==self.memberId then return a end end
end
function Forum:confirm(id)
    local ctx=self.active
    self:request(self.topic..'?do=findComment&comment='..id,nil,function(html)
        if not self:authenticated(html)then return end
        local a=self:article(html,id)
        if not a or not Html.contains(a.html,ctx.record)then return self:fail('Forum ainda nao confirmou os dois prints. Vou conferir novamente.')end
        self.weeks[ctx.key]=tostring(id)
        if not codec.atomic(self.root..'\\weeks.txt',self.weeks)then return self:fail('Falha ao salvar a confirmacao local do forum.')end
        ctx.record.status,ctx.record.postId='posted',tostring(id)
        if not self:save(ctx)then ctx.record.status='pending';return self:fail('Falha ao salvar a confirmacao local do forum.')end
        self.active=nil;self:message('Forum atualizado: '..ctx.record.kind..' '..self.decode(ctx.record.teamA)..' x '..self.decode(ctx.record.teamB)..'.')
    end)
end
function Forum:post(form,field,html,id)
    if not self.enabled then return self:fail('Publicacao no forum pausada nas configuracoes.')end
    local ctx=self.active;local backup=self.root..'\\backups\\'..ctx.file..'_'..os.time()..'.html'
    local f=io.open(backup,'wb');if not f then return self:fail('Nao foi possivel guardar a copia da resposta anterior.')end
    local written=f:write(form.fields[field]or'');local closed=f:close();if not written or not closed then return self:fail('Falha na copia da resposta anterior.')end
    if not id then
        if ctx.record.creationAttempted=='1'then return self:fail('Criacao semanal sem confirmacao. Confira o topico antes de uma nova resposta.')end
        ctx.record.creationAttempted='1';if not self:save(ctx)then return self:fail('Falha ao guardar o envio pendente.')end
    end
    form.fields[field]=html;if form.fields.comment_edit_reason~=nil then form.fields.comment_edit_reason='AdminGT: confronto encerrado'end
    self:request(absolute(form.action,self.topic),form.fields,function()if id then self:confirm(id)else self:findWeekly(true)end end)
end
function Forum:edit(id)
    local ctx=self.active;local address=self.topic..'?do=editComment&comment='..id
    self:request(self.topic..'?do=findComment&comment='..id,nil,function(page)
        if not self:authenticated(page)then return end
        if not self:article(page,id)then return self:fail('A resposta semanal nao pertence a conta vinculada.')end
        self:request(address,nil,function(html)
            if not self:authenticated(html)then return end
            local form=Html.form(html,'comment_value');if not form then return self:fail('Sem permissao para editar a resposta semanal.')end
            local content,changed=Html.append(form.fields.comment_value,ctx.record)
            if not changed then return self:confirm(id)end
            self:request(address,nil,function(latest)
                if not self:authenticated(latest)then return end
                local fresh=Html.form(latest,'comment_value');if not fresh then return self:fail('Edicao da resposta indisponivel.')end
                content,changed=Html.append(fresh.fields.comment_value,ctx.record)
                if changed then self:post(fresh,'comment_value',content,id)else self:confirm(id)end
            end)
        end)
    end)
end
function Forum:findWeekly(verifyOnly)
    local ctx=self.active
    self:request(self.topic,nil,function(html)
        if not self:authenticated(html)then return end
        local function inspect(page)
            for _,a in ipairs(Html.articles(page))do if a.member==self.memberId then
                if Html.contains(a.html,ctx.record)then self:confirm(a.id);return true end
                local match=a.text:find('Semana de '..ctx.week:sub(9,10)..'/'..ctx.week:sub(6,7)..'/'..ctx.week:sub(1,4),1,true)
                if a.posted and Html.week(a.posted)==ctx.week then match=true end
                for date in a.text:gmatch('==%s*(%d%d/%d%d/%d%d%d%d)%s*==')do
                    local d,m,y=date:match('(%d+)/(%d+)/(%d+)');if Html.week(os.time({year=tonumber(y),month=tonumber(m),day=tonumber(d),hour=12}))==ctx.week then match=true end
                end
                if match and not verifyOnly then self.weeks[ctx.key]=tostring(a.id);self:edit(a.id);return true end
            end end
        end
        if inspect(html)then return end
        local function create(page)
            if verifyOnly or ctx.record.creationAttempted=='1'then return self:fail('Criacao semanal sem confirmacao. Confira o topico antes de nova resposta.')end
            local field='topic_comment_'..self.topicId;local form=Html.form(page,field)
            if not form then return self:fail('Nao foi possivel abrir a resposta semanal nova.')end
            local e=Html.escape;local label=ctx.week:sub(9,10)..'/'..ctx.week:sub(6,7)..'/'..ctx.week:sub(1,4)
            local head='<p style="text-align:center;"><strong>Semana de '..label..'</strong></p><p style="text-align:center;">Seu nick in-game: '..e(ctx.record.nick)..'</p><p style="text-align:center;">Confrontos:</p>'
            self:post(form,field,Html.append(head,ctx.record),nil)
        end
        local last=Html.lastPage(html)
        if last then self:request(absolute(last,self.topic),nil,function(page)if not self:authenticated(page)then return end;if not inspect(page)then create(page)end end)
        else create(html)end
    end)
end
function Forum:nextJob()
    if not self.enabled or self.needsLogin or self.network or self.active then return end
    self:scan();local list,creating={},{}
    for _,job in pairs(self.jobs)do local r=job.record
        if r.status~='posted'and r.creationAttempted=='1'and r.topic==self.topic and tonumber(r.memberId)==self.memberId then creating[Html.week(tonumber(r.time))]=job end
    end
    for _,job in pairs(self.jobs)do local r=job.record
        local week=Html.week(tonumber(r.time))
        if r.status~='posted'and r.topic==self.topic and tonumber(r.memberId)==self.memberId and(tonumber(r.retryAt)or 0)<=os.time()and(not creating[week]or creating[week]==job)then list[#list+1]=job end
    end
    table.sort(list,function(a,b)return tonumber(a.record.time)<tonumber(b.record.time)end)
    local job=list[1];if not job then return end;local r=job.record
    if not validLink(r.startLink)or not validLink(r.endLink)or not({CF=true,X5=true,CAMP=true})[r.kind]then
        r.retryAt=tostring(os.time()+300);self:save(job);return self:message('Evento aguardando os links dos dois prints para o forum.')
    end
    job.week,r.date=Html.week(tonumber(r.time));r.day=r.date:sub(1,5);job.key=weekKey(self.topicId,self.memberId,job.week)
    self.active=job;self:message('Atualizando a resposta da semana no forum...')
    local id=self.weeks[job.key];if id then self:edit(id)else self:findWeekly(false)end
end
function Forum:poll()
    if not self.ready then return nil end
    local now=codec.tick();if not self.lastPoll or codec.elapsed(now,self.lastPoll)>=100 then
        self.lastPoll=now;local ok=pcall(function()self:processNetwork();self:nextJob()end)
        if not ok then self:fail('Falha na integracao do forum. Evento preservado.')end
    end
    if self.announced~=self.revision then self.announced=self.revision;return self.statusText end
end
function Forum:status()return self.statusText end
function Forum:isOpen()return self.window and self.window.v or false end
function Forum:open()
    self:init();local ui=self.ui;if not ui then return end
    if not self.window then self.window=ui.ImBool(false);self.user=ui.ImBuffer(128);self.pass=ui.ImBuffer(256);self.target=ui.ImBuffer(512)end
    self.user.v=self.username;self.target.v=self.topic;self.pass.v='';self.window.v=not self.window.v
end
function Forum:draw()
    if not self.window or not self.window.v then return end
    local ui=self.ui;ui.SetNextWindowSize(ui.ImVec2(600,260),ui.Cond.FirstUseEver)
    local visible=ui.Begin('Forum | AdminGT',self.window)
    if visible then
        ui.TextUnformatted(self.encode('Vincular conta para atualizar a resposta semanal de confrontos.'))
        ui.InputText('Topico',self.target);ui.InputText('Usuario',self.user)
        ui.InputText('Senha',self.pass,ui.InputTextFlags.Password)
        if ui.Button('Vincular')then local password=self.pass.v;self.pass.v=''
            local ok,err=self:login(self.user.v,password,self.target.v);password=nil;if not ok then self:message(err)end
        end
        ui.SameLine()
        if ui.Button('Desvincular')then
            if self.network or self.active then self:message('Aguarde a consulta atual terminar.')else os.remove(self.cookies);self.needsLogin=true;self:message('Conta desvinculada. Eventos pendentes preservados.')end
        end
        ui.PushTextWrapPos(0);ui.TextUnformatted(self.encode(self.statusText));ui.PopTextWrapPos()
        ui.TextDisabled('A senha nao e salva. A sessao fica apenas neste computador.')
    end
    ui.End()
end
return Forum
