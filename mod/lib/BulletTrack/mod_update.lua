local Remote=require 'lib.BulletTrack.github_io'
local Source=require 'lib.BulletTrack.github_source'
local Policy=require 'lib.BulletTrack.update_policy'
local Installer=require 'lib.BulletTrack.update_installer'
local Update={};Update.__index=Update
function Update.new(options)
 options=options or{}
 return setmetatable({root=options.root or((os.getenv('LOCALAPPDATA')or'.')..'\\AdminGT\\Updates'),target=options.target,
  now=options.now or os.time,encodePath=options.encodePath or tostring,enabled=false,status='Atualizacao automatica pelo GitHub.',phase='idle',launch=options.launch},Update)
end
function Update:setEnabled(value)self.enabled=value==true end
function Update:takeNotice()local text=self.notice;self.notice=nil;return text end
function Update:check()
 if not self.enabled then self.status='Ative Atualizacao automatica em /agt config.';return false end
 if self.job or self.phase=='ready'or self.phase=='waiting'then return end
 self.notice=nil;Remote.mkdir(self.root);self.lastCheck=self.now();self.job=Remote.start(Source.manifest,131072)
 self.phase='manifest';self.status='Verificando atualizacoes...'
 if not self.job then self:fail('Nao foi possivel iniciar a consulta ao GitHub.')end
end
function Update:fail(message)self.job=nil;self.phase='idle';self.status=message..' A versao atual foi preservada.';self.notice=self.status end
function Update:nextFile()
 local f=self.manifest.files[self.index]
 if not f then
  local plan={channel='normal',version=self.manifest.version,target=self.encodePath(self.target or getWorkingDirectory()),files=self.files}
  local text=encodeJson(plan)
  if not Remote.write(self.stage..'\\plan.json',text)or not Remote.write(self.stage..'\\apply.ps1',Installer)then return self:fail('Falha ao preparar o instalador.')end
  self.phase='ready';self.launchAttempted=false;self.status='Atualizacao '..plan.version..' pronta para instalar ao fechar o GTA.';return
 end
 self.status=string.format('Baixando AdminGT %s: arquivo %d/%d.',self.manifest.version,self.index,#self.manifest.files)
 if self.index==1 then self.notice='Nova versao '..self.manifest.version..' encontrada. Baixando '..#self.manifest.files..' arquivos; acompanhe em /agt config.' end
 self.job=Remote.start(f.url,2097152);self.phase='file'
 if not self.job then self:fail('Falha ao iniciar o download.')end
end
function Update:install()
 if self.phase~='ready'then return nil end
 self.launchAttempted=true
 local plan=self.stage..'\\plan.json';local script=self.stage..'\\apply.ps1'
 local ok
 if self.launch then ok=self.launch(script,plan)
 else
  local ffi=require 'ffi'
  pcall(ffi.cdef,'unsigned long __stdcall GetCurrentProcessId(void);')
  pcall(ffi.cdef,'void* __stdcall ShellExecuteA(void*,const char*,const char*,const char*,const char*,int);')
  assert(not(script..plan):find('["%c]'),'Caminho invalido')
  local target=self.target or getWorkingDirectory();local probe=io.open(target..'\\.agt-update-probe','wb')
  local protected=false
  for _,name in ipairs({'ProgramFiles','ProgramFiles(x86)'})do local dir=os.getenv(name);if dir and target:lower():sub(1,#dir)==dir:lower()then protected=true end end
  local verb=probe and not protected and'open'or'runas';if probe then probe:close();os.remove(target..'\\.agt-update-probe')end
  local args='-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "'..script..'" -Plan "'..plan..'" -WaitPid '..tonumber(ffi.load('kernel32').GetCurrentProcessId())
  local result=ffi.load('shell32').ShellExecuteA(nil,verb,'powershell.exe',args,nil,0)
  ok=tonumber(ffi.cast('intptr_t',result))>32
 end
 if ok then self.phase='waiting';self.status='Atualizacao agendada. Feche o GTA normalmente para instalar.'
 else self.status='Instalador nao iniciado. Use /agt update para tentar novamente.'end
 self.notice=self.status
 return ok
end
function Update:process()
 if not self.enabled then return end
 if not self.job and self.phase=='idle'and(not self.lastCheck or self.now()-self.lastCheck>=21600)then self:check()end
 if self.job then
  local finished,body,code=Remote.poll(self.job,self.phase=='manifest'and 131072 or 2097152)
  if finished then
   self.job=nil
   if not body then return self:fail('Falha no '..(self.phase=='manifest'and 'acesso ao GitHub' or ('download do arquivo '..self.index..'/'..#self.manifest.files))..' (curl '..tostring(code or '?')..'). Tente /agt update novamente.')end
   if self.phase=='manifest'then
    local data=Remote.json(body)
    if data and data.channel=='normal'and data.version==Source.version then self.phase='idle';self.status='AdminGT '..Source.version..' ja esta atualizado.';self.notice=self.status;return end
    local valid=Policy.validate(data,Source)
    if not valid then return self:fail('Manifesto sem uma nova versao normal valida.')end
    self.manifest=valid;self.stage=self.root..'\\v'..valid.version:gsub('%.','_');Remote.mkdir(self.stage)
    self.files={};self.index=1;self:nextFile()
   else
    local f=self.manifest.files[self.index];local slot='file_'..self.index..'.lua';local path=self.stage..'\\'..slot
    if #body~=f.size or not Remote.write(path,body)or Remote.sha(path)~=f.sha256:lower()then return self:fail('Download incompleto ou SHA-256 incorreto.')end
    local compiled=loadstring(body,'@'..f.path);if not compiled then return self:fail('Arquivo Lua incompativel.')end
    if f.path=='AdminGT.lua'and(not body:find('script_version("'..self.manifest.version..'")',1,true)or body:find('script_version("'..self.manifest.version..'-',1,true))then return self:fail('A atualizacao nao e a versao normal esperada.')end
    local before=Remote.sha((self.target or getWorkingDirectory())..'\\'..f.path)
    self.files[#self.files+1]={path=f.path,slot=slot,sha256=f.sha256:lower(),size=f.size,before=before}
    self.index=self.index+1;self:nextFile()
   end
  end
 end
 if self.phase=='ready'and not self.launchAttempted then self:install()end
 if self.phase=='waiting'then
  local result=Remote.json(Remote.read(self.stage..'\\result.json',4096))
  if result and result.status=='failed'then self.phase='ready';self.status='Falha no instalador: '..tostring(result.message);self.notice=self.status end
 end
end
function Update:poll()
 local ok,err=pcall(self.process,self);if not ok then print('[AdminGT Update] '..tostring(err));self:fail('Falha ao preparar a atualizacao. Tente /agt update novamente.')end
end
function Update:statusText()return self.status end
return Update
