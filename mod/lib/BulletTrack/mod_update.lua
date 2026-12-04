local Source=require 'lib.BulletTrack.github_source'
local Policy=require 'lib.BulletTrack.update_policy'
local Update={};Update.__index=Update
local function request(url,path,limit,clock)
 assert(type(downloadUrlToFile)=='function','Download nativo indisponivel no MoonLoader')
 assert(url:match('^https://github%.com/grupoan/AGTMod/releases/')and not url:find('[%c ]'),'Origem invalida')
 local job={out=path,limit=limit,started=clock()}
 local ok,id=pcall(downloadUrlToFile,url,path,function(_,status,current,total)
  if job.cancelled then return false end
  if status==4 or status==5 or status==6 then job.received=tonumber(current)or 0;job.total=tonumber(total)or 0 end
  if (status==4 or status==5 or status==6)and((tonumber(current)or 0)>limit or(tonumber(total)or 0)>limit)then job.error='Download excedeu o limite';job.done=true;job.cancelled=true;return false end
  if status==58 then job.done=true end -- MoonLoader STATUSEX_ENDDOWNLOAD
 end)
 if not ok or type(id)~='number'or id<0 then return nil,'Nao foi possivel iniciar download nativo'end
 job.id=id;return job
end
function Update.new(options)
 options=options or{}
 local context=rawget(_G,'AdminGTLoader')
 return setmetatable({store=options.store or(context and context.store),now=options.now or os.time,
  request=options.request or request,reload=options.reload or function()thisScript():reload()end,
  enabled=false,phase='idle',status='Atualizacao Lua pelo GitHub.'},Update)
end
function Update:setEnabled(v)self.enabled=v==true end
function Update:takeNotice()local t=self.notice;self.notice=nil;return t end
function Update:fail(message)
 if self.job then self.job.cancelled=true end
 self.job=nil;self.phase='idle';self.status=message..' A versao atual foi preservada.';self.notice=self.status;self.overlayUntil=self.now()+15;self.overlayError=true
end
function Update:start(url,path,limit)
 local job,err=self.request(url,path,limit,self.now)
 if not job then self:fail(err or'Falha ao iniciar download');return nil end
 self.job=job;return true
end
function Update:check(manual)
 if not self.enabled then self.status='Ative Atualizacao automatica em /agt config.';return end
 if self.job or self.phase=='ready'then return end
 assert(self.store,'Inicializador 3.x nao carregado')
 self.manual=manual~=false;self.lastCheck=self.now();self.notice=nil;self.overlayError=false;self.completedBytes=0;self.totalBytes=0
 self.root=self.store.root..'/AdminGT/downloads';self.store.io.mkdir(self.root)
 self.serial=(self.serial or 0)+1
 self.phase='manifest';self.status='Verificando atualizacoes...'
 self:start(Source.luaManifest..'?agt='..self.now()..'-'..self.serial,self.root..'/manifest-'..self.now()..'-'..self.serial..'.json',131072)
end
function Update:nextFile()
 local f=self.manifest.files[self.index]
 if not f then
  self.store:activate(self.manifest,self.stage,Source.version)
  self.phase='ready';self.status='AdminGT '..self.manifest.version..' pronto. /agt update recarrega; ou abra o GTA novamente.';self.notice=self.status;self.overlayUntil=self.now()+20;return
 end
 local path=self.stage..'/'..f.path
 self.store.io.mkdir(path:match('^(.*)/[^/]+$'))
 self.status=string.format('Baixando AdminGT %s: arquivo %d/%d.',self.manifest.version,self.index,#self.manifest.files)
 self:start(f.url,path..'.download',f.size)
end
function Update:install()
 if self.phase~='ready'then return nil end
 self.reloadRequested=true;self.status='Recarregamento solicitado. Saia do /olhar e finalize eventos ou envios em andamento.';self.overlayUntil=self.now()+20;return true
end
function Update:process()
 if not self.enabled then return end
 if self.phase=='idle'and(not self.lastCheck or self.now()-self.lastCheck>=21600)then self:check(false)end
 local job=self.job
 if job then
  if not job.done and self.now()-job.started>=45 then return self:fail('Tempo esgotado ao baixar. Tente /agt update novamente.')end
  if not job.done then return end
  self.job=nil
  if job.error then return self:fail(job.error)end
  local body=self.store.io.read(job.out,job.limit);os.remove(job.out)
  if not body then return self:fail('Download incompleto ou inacessivel. Tente /agt update novamente.')end
  if self.phase=='manifest'then
   local ok,data=pcall(self.store.decode,body)
   if not ok then return self:fail('Resposta do GitHub invalida.')end
   local valid,err=Policy.validate(data,Source,true)
   if not valid then return self:fail(err)end
   if not Policy.newer(data.version,Source.version)then
    self.phase='idle';self.status='AdminGT '..Source.version..' ja esta atualizado.';self.notice=self.status;self.overlayUntil=self.now()+6;return
   end
   valid,err=Policy.validate(data,Source);if not valid then return self:fail(err)end
   local state=self.store:state()
   if not self.manual and state and state.FailedVersion==data.version then
    self.phase='idle';self.status='A versao '..data.version..' falhou ao iniciar antes. Mantida '..Source.version..'; /agt update tenta novamente.';self.notice=self.status;return
   end
   self.manifest=valid;self.index=1;self.completedBytes=0;self.totalBytes=0
   for _,file in ipairs(valid.files)do self.totalBytes=self.totalBytes+file.size end
   self.stage=self.root..'/v'..valid.version..'-'..self.now()..'-'..self.serial
   self.store.io.mkdir(self.stage);self.phase='file'
   self.notice='Nova versao '..valid.version..'. Baixando '..#valid.files..' arquivos pelo MoonLoader.'
   self:nextFile()
  elseif self.phase=='file'then
   local f=self.manifest.files[self.index];local path=self.stage..'/'..f.path
   if #body~=f.size or not loadstring(body,'@'..f.path)or not self.store.io.atomic(path,body)or self.store.io.sha(path)~=f.sha256:lower()then
    return self:fail('Arquivo incompleto, alterado ou Lua incompativel: '..f.path)
   end
   self.completedBytes=self.completedBytes+f.size;self.index=self.index+1;self:nextFile()
  end
 end
 if self.phase=='ready'and self.reloadRequested then
  if self.canReload and not self.canReload()then return end
  self.reloadRequested=false
  local state=assert(self.store:state(),'INI ausente')
  assert(state.ActiveVersion==self.manifest.version and self.store:installed(state.ActiveVersion),'Versao pronta alterada')
  self.status='Recarregando AdminGT '..state.ActiveVersion..'...';self.reload()
 end
end
function Update:poll()
 local ok,err=pcall(self.process,self)
 if not ok then print('[AdminGT Update] '..tostring(err));self:fail('Falha ao preparar a atualizacao Lua. Tente /agt update novamente.')end
end
function Update:progress()
 if self.phase=='manifest'then return nil end
 if self.phase=='ready'then return 1 end
 if self.phase=='file'then
  local current=self.manifest.files[self.index]
  return math.min(0.99,((self.completedBytes or 0)+math.min(current.size,self.job and self.job.received or 0))/math.max(1,self.totalBytes or 0))
 end
 return self.overlayError and 0 or 1
end
function Update:draw()
 if not self.enabled or type(renderCreateFont)~='function'or(type(isPauseMenuActive)=='function'and isPauseMenuActive())then return end
 local active=self.phase=='manifest'or self.phase=='file'
 if not active and (not self.overlayUntil or self.now()>self.overlayUntil)then return end
 local sw,sh=getScreenResolution();local width=math.min(440,sw-32);local height=88
 if width<180 then return end
 if not self.font then self.font=renderCreateFont('Tahoma',math.max(8,math.min(11,math.floor(sh/90))),5)end
 local x,y=math.floor((sw-width)/2),math.max(0,math.min(sh-height-16,math.floor(sh*0.80)))
 local accent=self.overlayError and 0xFFFF6B6B or self.phase=='ready'and 0xFF66D9A3 or 0xFF5AD5E6
 local function fit(text,space)
  text=tostring(text or'')
  while #text>0 and renderGetFontDrawTextLength(self.font,text)>space do text=text:sub(1,-2)end
  return text
 end
 renderDrawBox(x,y,width,height,0xEA111923);renderDrawBox(x,y,3,height,accent)
 local title=self.phase=='ready'and'ATUALIZACAO PRONTA'or self.phase=='file'and'ATUALIZANDO ADMINGT'or'ADMINGT | ATUALIZACAO'
 renderFontDrawText(self.font,title,x+14,y+10,accent)
 local progress=self:progress();local label=progress and(string.format('%d%%',math.floor(progress*100)))or'CONSULTANDO'
 renderFontDrawText(self.font,label,x+width-14-renderGetFontDrawTextLength(self.font,label),y+10,0xFFFFFFFF)
 local detail=self.phase=='file'and string.format('%s -> %s | arquivo %d/%d',Source.version,self.manifest.version,self.index,#self.manifest.files)or self.status
 renderFontDrawText(self.font,fit(detail,width-28),x+14,y+32,0xFFE3EAF2)
 local track=width-28
 renderDrawBox(x+14,y+58,track,7,0xFF293746)
 if progress then renderDrawBox(x+14,y+58,math.floor(track*math.max(0,math.min(1,progress))),7,accent)
 else
  local tick=type(getGameTimer)=='function'and getGameTimer()or math.floor(os.clock()*1000)
  local segment=math.floor(track/5);local offset=math.floor((tick%1400)/1400*(track-segment))
  renderDrawBox(x+14+offset,y+58,segment,7,accent)
 end
 local footer=self.phase=='ready'and'/agt update para aplicar | ou na proxima abertura'or self.phase=='file'and'Download nativo Lua | sem PowerShell'or'Versao atual: '..Source.version
 renderFontDrawText(self.font,fit(footer,width-28),x+14,y+70,0xFF91A3B6)
end
function Update:close()
 if self.job then self.job.cancelled=true end
 if self.font and type(renderReleaseFont)=='function'then renderReleaseFont(self.font);self.font=nil end
end
function Update:statusText()return self.status end
return Update
