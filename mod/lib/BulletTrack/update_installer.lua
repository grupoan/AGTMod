-- Lua-only version store and bootstrap protocol 1. No external installer.
local M={protocol=1};local Store={};Store.__index=Store
local names={'cf_monitor','cf_panel','curl_job','event_prints','f11_gesture','grade_cf','ip_lookup','noreload_history','obs_bridge','obs_codec','print_share','r2_prints','sprint_monitor','voice_device','voice_message','weapon_monitor','forum_direct','forum_html','github_source','github_io','cf_schedule','cf_agenda','update_policy','mod_update','update_installer'}
local paths={['core.lua']=true};for _,name in ipairs(names)do paths['lib/BulletTrack/'..name..'.lua']=true end
local prefix='https://github.com/grupoan/AGTMod/releases/download/'
local function version(v)return type(v)=='string'and #v<=32 and v:match('^%d+%.%d+%.%d+$')~=nil end
local function newer(a,b)
 local x,y={},{};for n in a:gmatch('%d+')do x[#x+1]=tonumber(n)end;for n in b:gmatch('%d+')do y[#y+1]=tonumber(n)end
 for i=1,3 do if x[i]~=y[i]then return x[i]>y[i]end end;return false
end
local function read(path,limit)
 local f=io.open(path,'rb');if not f then return end
 local data=f:read((limit or 2097152)+1);f:close()
 if data and #data<=(limit or 2097152)then return data end
end
local ffi,win
local function windows()
 if win then return win end
 ffi=require 'ffi'
 for _,decl in ipairs{
  'unsigned long __stdcall GetFileAttributesA(const char*);','int __stdcall CreateDirectoryA(const char*,void*);',
  'int __stdcall MoveFileExA(const char*,const char*,unsigned long);',
  'long __stdcall BCryptOpenAlgorithmProvider(void**,const wchar_t*,const wchar_t*,unsigned long);',
  'long __stdcall BCryptCreateHash(void*,void**,unsigned char*,unsigned long,unsigned char*,unsigned long,unsigned long);',
  'long __stdcall BCryptHashData(void*,const unsigned char*,unsigned long,unsigned long);',
  'long __stdcall BCryptFinishHash(void*,unsigned char*,unsigned long,unsigned long);',
  'long __stdcall BCryptDestroyHash(void*);','long __stdcall BCryptCloseAlgorithmProvider(void*,unsigned long);'
 }do pcall(ffi.cdef,decl)end
 win=ffi.load('kernel32');return win
end
local function safeChain(path)
 local k=windows();local current=''
 for part in path:gsub('\\','/'):gmatch('[^/]+')do
  current=current==''and part or current..'/'..part
  local attr=tonumber(k.GetFileAttributesA(current))
  if attr~=4294967295 and bit.band(attr,1024)~=0 then return nil,'Pasta redirecionada nao permitida'end
 end
 return true
end
local function mkdir(path)
 local k=windows();assert(safeChain(path),'Pasta redirecionada')
 local a=tonumber(k.GetFileAttributesA(path))
 if a~=4294967295 then assert(bit.band(a,16)~=0,'Destino nao e uma pasta');return true end
 local parent=path:match('^(.*)[/\\][^/\\]+$');if parent and parent~=''then mkdir(parent)end
 assert(k.CreateDirectoryA(path,nil)~=0,'Nao foi possivel criar '..path);return true
end
local function atomic(path,data)
 if not safeChain(path)or not safeChain(path..'.tmp')then return nil end
 local f=io.open(path..'.tmp','wb');if not f then return nil end
 local ok=f:write(data);local closed=f:close()
 if not ok or not closed then return nil end
 return windows().MoveFileExA(path..'.tmp',path,9)~=0
end
local function sha(path)
 windows();local f=io.open(path,'rb');if not f then return end
 local b=ffi.load('bcrypt');local alg,hash=ffi.new('void*[1]'),ffi.new('void*[1]')
 local name=ffi.new('wchar_t[7]',{83,72,65,50,53,54,0});local digest
 if b.BCryptOpenAlgorithmProvider(alg,name,nil,0)==0 then
  if b.BCryptCreateHash(alg[0],hash,nil,0,nil,0,0)==0 then
   local good=true
   while true do local block,err=f:read(262144);if not block then good=not err;break end
    if b.BCryptHashData(hash[0],block,#block,0)~=0 then good=false;break end
   end
   local bytes=ffi.new('unsigned char[32]')
   if good and b.BCryptFinishHash(hash[0],bytes,32,0)==0 then digest=ffi.string(bytes,32):gsub('.',function(c)return string.format('%02x',c:byte())end)end
   b.BCryptDestroyHash(hash[0])
  end
  b.BCryptCloseAlgorithmProvider(alg[0],0)
 end
 f:close();return digest
end
M.native={read=read,mkdir=mkdir,atomic=atomic,sha=sha,safe=safeChain,move=function(a,b)
 if not safeChain(a)or not safeChain(b)then return false end
 return windows().MoveFileExA(a,b,8)~=0
end}
function M.new(root,options)
 options=options or{}
 assert(type(root)=='string'and root~=''and not root:find('[%c]'),'Raiz invalida')
 return setmetatable({root=root:gsub('[/\\]+$',''),io=options.io or M.native,decode=options.decode or decodeJson,encode=options.encode or encodeJson},Store)
end
function Store:folder(v)assert(version(v),'Versao invalida');return self.root..'/AdminGT/versions/'..v end
function Store:statePath()return self.root..'/config/AdminGT/loader.ini'end
function Store:state()
 local data=self.io.read(self:statePath(),4096);if not data then return nil end
 local values={};local keys={ActiveVersion=true,PreviousVersion=true,PendingVersion=true,AttemptingVersion=true,FailedVersion=true}
 for line in data:gmatch('[^\r\n]+')do
  local k,v=line:match('^([%a]+)=(.-)%s*$')
  if k then
   if not keys[k]or values[k]~=nil or(v~=''and not version(v))then return nil,'INI do inicializador invalido'end
   values[k]=v
  elseif not line:match('^%s*$')and line~='[Loader]'then return nil,'INI do inicializador invalido'end
 end
 if not version(values.ActiveVersion)then return nil,'Versao ativa invalida'end
 return values
end
function Store:save(values)
 if not version(values.ActiveVersion)then return nil end
 self.io.mkdir(self.root..'/config/AdminGT')
 local lines={'[Loader]'}
 for _,key in ipairs{'ActiveVersion','PreviousVersion','PendingVersion','AttemptingVersion','FailedVersion'}do
  local value=values[key]or'';if value~=''and not version(value)then return nil end
  lines[#lines+1]=key..'='..value
 end
 return self.io.atomic(self:statePath(),table.concat(lines,'\r\n')..'\r\n')
end
function Store:manifest(data)
 if type(data)~='table'or data.schema~=2 or data.loader_protocol~=1 or data.channel~='normal'or not version(data.version)
 or type(data.version_number)~='number'or data.version_number<1 or data.version_number%1~=0 or type(data.files)~='table'or #data.files~=26 then return nil,'Manifesto invalido'end
 local seen,total={},0
 for _,f in ipairs(data.files)do
  if type(f)~='table'or not paths[f.path]or seen[f.path]or type(f.sha256)~='string'or #f.sha256~=64 or not f.sha256:match('^%x+$')
  or type(f.size)~='number'or f.size<1 or f.size>2097152 or f.size%1~=0
  or f.url~=prefix..'v'..data.version..'/lua__'..f.path:gsub('/','__')then return nil,'Arquivo invalido no manifesto'end
  seen[f.path]=true;total=total+f.size
 end
 if total>12582912 then return nil,'Versao muito grande'end
 for path in pairs(paths)do if not seen[path]then return nil,'Versao incompleta'end end
 return data
end
function Store:verify(folder,data)
 local valid,err=self:manifest(data);if not valid then return nil,err end
 for _,f in ipairs(valid.files)do
  local path=folder..'/'..f.path
  if not self.io.safe(path)then return nil,'Arquivo redirecionado'end
  local body=self.io.read(path,f.size)
  if not body or #body~=f.size or self.io.sha(path)~=f.sha256:lower()then return nil,'Arquivo ausente ou alterado: '..f.path end
  if not loadstring(body,'@'..path)then return nil,'Lua incompativel: '..f.path end
  if f.path=='core.lua'and not body:find('script_version("'..data.version..'")',1,true)then return nil,'Versao do nucleo incorreta'end
 end
 return valid
end
function Store:installed(v)
 if not version(v)then return nil,'Versao invalida'end
 local folder=self:folder(v);local body=self.io.read(folder..'/release.json',131072)
 if not body then return nil,'Manifesto local ausente'end
 local ok,data=pcall(self.decode,body);if not ok or type(data)~='table'or data.version~=v then return nil,'Manifesto local invalido'end
 return self:verify(folder,data)
end
function Store:seed(seed)
 local data=assert(self:manifest(seed.manifest));local folder=self:folder(data.version)
 if self:installed(data.version)then return data end
 for _,f in ipairs(data.files)do
  local bytes=f.path=='core.lua'and seed.core or self.io.read(self.root..'/'..f.path,f.size)
  assert(bytes and #bytes==f.size,'Transicao incompleta: '..f.path)
  local path=folder..'/'..f.path;self.io.mkdir(path:match('^(.*)/[^/]+$'))
  assert(self.io.atomic(path,bytes),'Falha ao gravar a primeira versao')
 end
 assert(self:verify(folder,data),'A primeira versao nao confere')
 assert(self.io.atomic(folder..'/release.json',self.encode(data)),'Falha ao salvar manifesto local')
 return data
end
function Store:select(seed)
 local state,err=self:state()
 if not state then
  if err then print('[AdminGT Loader] '..err..'; preparando versao inicial verificada.')end
  local data=self:seed(seed);state={ActiveVersion=data.version}
  assert(self:save(state),'Nao foi possivel salvar loader.ini')
 end
 if seed and seed.manifest and version(seed.manifest.version)and newer(seed.manifest.version,state.ActiveVersion)and state.FailedVersion~=seed.manifest.version then
  self:seed(seed)
  state={ActiveVersion=seed.manifest.version,PreviousVersion=state.ActiveVersion,PendingVersion=seed.manifest.version}
  assert(self:save(state),'Falha ao selecionar transicao manual')
 end
 local active=state.ActiveVersion
 local valid,message=self:installed(active)
 local interrupted=state.PendingVersion==active and state.AttemptingVersion==active
 if not valid or interrupted then
  local previous=state.PreviousVersion
  assert(previous~=active and self:installed(previous),'Versao ativa falhou e nao ha versao anterior valida: '..tostring(message))
  print('[AdminGT Loader] Voltando de '..active..' para '..previous..'.')
  state={ActiveVersion=previous,FailedVersion=active};assert(self:save(state),'Falha ao salvar retorno de versao')
  active=previous
 end
 if state.PendingVersion==active then state.AttemptingVersion=active;assert(self:save(state),'Falha ao registrar inicio da versao')end
 self.running=active;return active
end
function Store:healthy()
 local state=self:state();if not state or state.ActiveVersion~=self.running then return nil end
 if state.PendingVersion~=self.running then return true end
 state.PendingVersion='';state.AttemptingVersion='';return self:save(state)
end
function Store:failed()
 local state=self:state()
 if not state or state.ActiveVersion~=self.running or state.PendingVersion~=self.running then return nil end
 local previous=state.PreviousVersion
 if previous==self.running or not self:installed(previous)then return nil end
 return self:save{ActiveVersion=previous,FailedVersion=self.running}
end
function Store:activate(data,stage,current)
 assert(self:verify(stage,data),'A versao baixada nao confere')
 local state=assert(self:state(),'INI ausente')
 assert(state.ActiveVersion==current and self.running==current,'Outra versao ja foi selecionada')
 local dest=self:folder(data.version)
 if self:installed(data.version)then
  assert(self:verify(dest,data),'Conflito na pasta da versao')
 else
  assert(self.io.atomic(stage..'/release.json',self.encode(data)),'Falha ao gravar manifesto')
  assert(self.io.move(stage,dest),'Nao foi possivel mover a pasta da nova versao')
 end
 assert(self:installed(data.version),'Versao promovida nao confere')
 assert(self:save{ActiveVersion=data.version,PreviousVersion=current,PendingVersion=data.version},'Falha ao alterar loader.ini; versao atual preservada')
 return true
end
function Store:bind(v)
 local folder=self:folder(v)
 table.insert(package.loaders,1,function(name)
  if name=='lib.BulletTrack.autoolhar_private'then
   for _,suffix in ipairs{'.lua','.luac'}do local chunk=loadfile(self.root..'/lib/BulletTrack/autoolhar_private'..suffix);if chunk then return chunk end end
   return '\n\tmodulo privado opcional ausente'
  end
  if name:match('^lib%.BulletTrack%.')then
   local path=name:gsub('%.','/')..'.lua'
   assert(paths[path],'Modulo fora da versao: '..name)
   return assert(loadfile(folder..'/'..path),'Modulo da versao ausente: '..path)
  end
  return '\n\tnao e modulo AdminGT'
 end)
end
M.paths=paths
return M
