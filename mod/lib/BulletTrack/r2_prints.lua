local ffi = require 'ffi'
local CurlJob = require 'lib.BulletTrack.curl_job'
local M = {}
local PRINT = {folder = 'prints', extension = '.png', mime = 'image/png'}
local VOICE = {folder = 'voice', extension = '.wav', mime = 'audio/wav'}
local LEGACY_PUBLIC='https://pub-7fcc46ca4fed4786aab3139dbb3c67b7.r2.dev'
local function oracleBase(value,upload)
 if type(value)~='string'or#value>2048 then return false end
 local host,path=value:match('^https://(objectstorage%.[a-z][a-z0-9%-]*%.oraclecloud%.com)(/.*)$')
 if not host then return false end
 if path:sub(1,3)=='/p/'then
  path=path:match('^/p/[%w_%-]+(/n/.*)$');if not path then return false end
 elseif upload then return false end
 return path:match('^/n/[%w_%-]+/b/[%w_%-]+/o/admingt$')~=nil
end

local function media(kind)
    if kind == nil then return PRINT end
    if kind == 'voice' then return VOICE end
end

local function objectKey(asset, digest)
    return asset.folder .. '/' .. digest:lower() .. asset.extension
end

local function configDirectory()
    local root = type(getWorkingDirectory) == 'function' and getWorkingDirectory() or 'moonloader'
    return root .. '\\config\\BulletTrack\\'
end

local function validConnection(c)
    return type(c)=='table' and type(c.Endpoint)=='string' and c.Endpoint:match('^https://[%w%.%-]+/?$')
        and type(c.Token)=='string' and #c.Token>=32 and #c.Token<=256 and not c.Token:find('[^%w%._%-]')
end

function M.saveConnection(c)
    if not validConnection(c)then return false end
    M.clientConnection={Endpoint=c.Endpoint,Token=c.Token}
    local path=configDirectory()..'ApiConnection.lua';local temp=path..'.tmp'
    local file=io.open(temp,'wb');if not file then return false end
    local ok=file:write('return {Endpoint="'..c.Endpoint..'",Token="'..c.Token..'"}\n');file:close()
    if not ok then os.remove(temp);return false end
    pcall(ffi.cdef,'int __stdcall MoveFileExA(const char*,const char*,unsigned long);')
    local moved=ffi.load('kernel32').MoveFileExA(temp,path,9)~=0
    if not moved then os.remove(temp)end;return moved
end

local function savedConnection()
    local file=io.open(configDirectory()..'ApiConnection.lua','rb');if not file then return end
    local source=file:read(1025)or'';file:close();if#source>1024 then return end
    -- Parse only our data literal. Never execute downloaded or locally edited Lua.
    local endpoint,token=source:match('^%s*return%s*{%s*Endpoint%s*=%s*"([^"]+)"%s*,%s*Token%s*=%s*"([^"]+)"%s*}%s*$')
    local c={Endpoint=endpoint,Token=token};if validConnection(c)then return c end
end

-- Migrate installed credentials to local Lua data. R2 keys are still obtained
-- from the authenticated API at login; updates never carry real credentials.
function M.onlineConfig()
    if validConnection(M.clientConnection)then return M.clientConnection end
    local embedded=rawget(_G,'AdminGTConnection')
    if not M.skipSaved then
        if validConnection(embedded)then M.saveConnection(embedded);return M.clientConnection end
        local saved=savedConnection();if saved then M.clientConnection=saved;return saved end
    end
    if M.legacyConnection then return M.legacyConnection end
    -- Compatibility with older packages; never ask inicfg to load a missing INI.
    local file=not M.skipSaved and io.open(configDirectory()..'AdminOnline.ini','r')
    if file then
        file:close()
        local ok,config=pcall(function()return require('inicfg').load({Online={Endpoint='',Token=''}},'BulletTrack/AdminOnline.ini')end)
        if ok and config and validConnection(config.Online)then M.legacyConnection=config.Online;M.saveConnection(config.Online);return M.legacyConnection end
    end
    return {Endpoint='https://agtmod-api.vercel.app',Token=''}
end

local function existingCredentials()
    local file=io.open(configDirectory()..'R2Credentials.curl','rb');if not file then return end
    local source=file:read(4097)or'';file:close();if#source>4096 then return end
    local key,secret=source:match('^%s*user%s*=%s*"([%w%-_]+):([%w%-_]+)"%s*$')
    if key and#key>=16 and#key<=128 and secret and#secret>=32 and#secret<=256 then return'user = "'..key..':'..secret..'"\n'end
end

local function safePath(path)
    return type(path) == 'string' and path ~= '' and not path:find('["%c]')
end

local function readConfig(readOnly)
    if M.remote then return M.remote end
    if M.remoteSession then return nil,M.remoteStatus or 'Aguardando o armazenamento pela API.'end
    local dir = configDirectory()
    local file = io.open(dir .. 'R2Prints.ini', 'r')
    if not file then
        if readOnly then return {publicUrl = 'https://pub-7fcc46ca4fed4786aab3139dbb3c67b7.r2.dev'} end
        return nil, 'configure R2Prints.ini na pasta config/BulletTrack'
    end
    local fields = {}
    for line in file:lines() do
        local key, value = line:match('^%s*([%w_]+)%s*=%s*(.-)%s*$')
        if key then fields[key] = value end
    end
    file:close()
    local publicUrl = (fields.PublicUrl or ''):gsub('/+$', '')
    local publicHost = publicUrl:match('^https://([a-zA-Z0-9%.%-]+)$')
    if not publicHost or not publicHost:find('.', 1, true) then
        return nil, 'PublicUrl invalida em R2Prints.ini'
    end

    if readOnly then return {publicUrl = publicUrl} end

    local endpoint = (fields.Endpoint or ''):gsub('/+$', '')
    local account, suffix = endpoint:match('^https://(%x+)(.*)$')
    if not account or #account ~= 32 or (suffix ~= '.r2.cloudflarestorage.com'
        and suffix ~= '.eu.r2.cloudflarestorage.com' and suffix ~= '.us.r2.cloudflarestorage.com'
        and suffix ~= '.fedramp.r2.cloudflarestorage.com') then
        return nil, 'Endpoint S3 invalido em R2Prints.ini'
    end
    local bucket = fields.Bucket or ''
    if #bucket < 3 or #bucket > 63 or not bucket:match('^[a-z0-9][a-z0-9%-]*[a-z0-9]$') then
        return nil, 'Bucket invalido em R2Prints.ini'
    end
    local credentials = dir .. 'R2Credentials.curl'
    if not safePath(credentials) then return nil, 'caminho das credenciais invalido' end
    file = io.open(credentials, 'r')
    if not file then return nil, 'preencha R2Credentials.curl com a chave S3 do bucket' end
    local key, secret = file:read('*a'):match('^%s*user%s*=%s*"([%w%-_]+):([%w%-_]+)"%s*$')
    file:close()
    if not key or #key < 16 or #secret < 32 or key == 'ACCESS_KEY_ID' then
        return nil, 'preencha R2Credentials.curl com a chave S3 do bucket'
    end
    return {endpoint = endpoint, bucket = bucket, publicUrl = publicUrl, credentials = credentials}
end

local bcrypt
local function sha256(file)
    if not bcrypt then
        ffi.cdef [[
            long __stdcall BCryptOpenAlgorithmProvider(void**, const wchar_t*, const wchar_t*, unsigned long);
            long __stdcall BCryptCreateHash(void*, void**, unsigned char*, unsigned long, unsigned char*, unsigned long, unsigned long);
            long __stdcall BCryptHashData(void*, const unsigned char*, unsigned long, unsigned long);
            long __stdcall BCryptFinishHash(void*, unsigned char*, unsigned long, unsigned long);
            long __stdcall BCryptDestroyHash(void*);
            long __stdcall BCryptCloseAlgorithmProvider(void*, unsigned long);
        ]]
        bcrypt = ffi.load('bcrypt')
    end
    local algorithm, hash = ffi.new('void*[1]'), ffi.new('void*[1]')
    local name = ffi.new('wchar_t[7]', {83, 72, 65, 50, 53, 54, 0})
    if bcrypt.BCryptOpenAlgorithmProvider(algorithm, name, nil, 0) ~= 0 then return nil end
    local digest
    if bcrypt.BCryptCreateHash(algorithm[0], hash, nil, 0, nil, 0, 0) == 0 then
        local ok = true
        while true do
            local block, readError = file:read(262144)
            if not block then
                ok = not readError
                break
            end
            if bcrypt.BCryptHashData(hash[0], block, #block, 0) ~= 0 then
                ok = false
                break
            end
        end
        local result = ffi.new('unsigned char[32]')
        if ok and bcrypt.BCryptFinishHash(hash[0], result, 32, 0) == 0 then
            digest = (ffi.string(result, 32):gsub('.', function(byte) return string.format('%02x', byte:byte()) end))
        end
        bcrypt.BCryptDestroyHash(hash[0])
    end
    bcrypt.BCryptCloseAlgorithmProvider(algorithm[0], 0)
    return digest
end

function M.canUpload()
    if M.remoteSession and not M.remote and M.remoteJob then return true end
    local config, err = readConfig()
    return config ~= nil, err
end

function M.publicLink(digest, kind)
    local asset = media(kind)
    if not asset then return nil, 'Tipo de arquivo invalido.' end
    if type(digest) ~= 'string' or #digest ~= 64 or not digest:match('^%x+$') then
        return nil, 'Identificador do arquivo invalido.'
    end
    local config, err = readConfig(true)
    if not config then return nil, err end
    return config.publicUrl .. '/' .. objectKey(asset, digest)
end

-- Read old hashes from R2 when they have not been copied to Oracle.
function M.publicLinks(digest,kind)
 local first,err=M.publicLink(digest,kind);if not first then return nil,err end
 local config=readConfig(true);local result={first};local asset=media(kind)
 for _,base in ipairs(config.fallbackPublicUrls or{})do result[#result+1]=base..'/'..objectKey(asset,digest)end
 return result
end
function M.isPublicLink(value)
 if type(value)~='string'then return false end
 if value:sub(1,#LEGACY_PUBLIC+8)==LEGACY_PUBLIC..'/prints/'then
  return value:sub(#LEGACY_PUBLIC+9):match('^[%w_%-%.]+%.png$')~=nil
 end
 local base,digest=value:match('^(https://.-)/prints/(%x+)%.png$')
 return base~=nil and#digest==64 and not base:find('/p/',1,true)and oracleBase(base,false)
end
function M.startDownload(digest,outPath,kind,maxBytes,timeout)
 local urls,err=M.publicLinks(digest,kind);if not urls then return nil,err end
 local function begin(url)
  local args=string.format('--globoff --fail --proto "=https" --connect-timeout 8 --max-filesize %d --url "%s"',maxBytes,url)
  return CurlJob.start(args,outPath,timeout,true)
 end
 local transfer;transfer,err=begin(urls[1]);if not transfer then return nil,err end
 return {transfer=transfer,out=transfer.out or outPath,urls=urls,index=1,begin=begin}
end
function M.pollDownload(job,discard)
 if not CurlJob.poll(job.transfer)then return false end
 if not discard and job.transfer.exitCode~=0 and job.index<#job.urls then
  job.index=job.index+1;local nextTransfer=job.begin(job.urls[job.index])
  if nextTransfer then os.remove(job.transfer.out);job.transfer=nextTransfer;job.out=nextTransfer.out or job.out;return false end
 end
 job.exitCode=job.transfer.exitCode;return true
end

function M.fileDigest(path)
    local file = io.open(path, 'rb')
    if not file then return nil end
    local ok, digest = pcall(sha256, file)
    file:close()
    if ok then return digest end
end

function M.start(path, outPath, kind)
    local asset = media(kind)
    if not asset then return nil, 'Tipo de arquivo invalido.' end
    local config, message = readConfig()
    if not config and M.remoteSession and M.remoteJob then return {phase='config',path=path,outPath=outPath,kind=kind,waitingAt=os.time()}end
    if not config then return nil, message end
    if not safePath(path) or path:lower():sub(-#asset.extension) ~= asset.extension or not safePath(outPath) then
        return nil, 'Caminho do arquivo invalido'
    end
    local file = io.open(path, 'rb')
    if not file then return nil, 'Arquivo local nao encontrado' end
    local header = file:read(12) or ''
    local valid = asset == PRINT and header:sub(1, 8) == '\137PNG\r\n\26\n'
        or asset == VOICE and header:sub(1, 4) == 'RIFF' and header:sub(9, 12) == 'WAVE'
    if not valid then file:close(); return nil, 'Formato do arquivo invalido' end
    file:seek('set', 0)
    local ok, digest = pcall(sha256, file)
    file:close()
    if not ok or not digest then return nil, 'Falha ao calcular SHA-256 do arquivo' end

    local key = objectKey(asset, digest)
    local url = config.provider=='oci'and(config.uploadUrl..'/'..key)or(config.endpoint..'/'..config.bucket..'/'..key)
    -- Treat brackets in the GTA installation path as literal characters.
    local args,input
    if config.provider=='oci'then
        args=string.format('--globoff --config - --fail-with-body --include --suppress-connect-headers ' ..
            '--connect-timeout 10 --retry 2 --header "Expect:" --header "Content-Type: %s" --upload-file "%s"',asset.mime,path)
        input='url = "'..url..'"\n'
    else
        args=string.format('--globoff --config "%s" --aws-sigv4 "aws:amz:auto:s3" --fail-with-body --include ' ..
            '--suppress-connect-headers --connect-timeout 10 --retry 2 --header "Expect:" ' ..
            '--header "Content-Type: %s" --header "x-amz-content-sha256: %s" --upload-file "%s" --url "%s"',
            config.inline and '-'or config.credentials,asset.mime,digest,path,url)
        input=config.inline
    end
    local transfer, err = CurlJob.start(args, outPath, 180,false,input)
    if not transfer then return nil, err end
    return {transfer = transfer, out = outPath, phase = 'put', digest = digest, mime = asset.mime, publicLink = config.publicUrl .. '/' .. key}
end

local function responseStatus(transfer)
    local status
    local body = transfer.body or ''
    for value in body:gmatch('HTTP/[%d%.]+ (%d%d%d)') do status = tonumber(value) end
    return status
end

function M.poll(job)
    if job.phase=='config'then
        if M.remote then
            local ready,err=M.start(job.path,job.outPath,job.kind)
            if not ready then job.error=err;return true end
            for key,value in pairs(ready)do job[key]=value end
        elseif not M.remoteSession or os.time()-job.waitingAt>30 then job.error=M.remoteStatus or'Falha ao obter o armazenamento na API.';return true
        else return false end
    end
    if job.link or job.error then return true end
    local transfer = job.transfer
    if not CurlJob.poll(transfer) then return false end

    local status = responseStatus(transfer)
    if transfer.exitCode ~= 0 or not status or status < 200 or status >= 300 then
        local detail = job.phase == 'put' and 'Envio ao armazenamento' or 'Leitura publica'
        local s3code = job.phase == 'put' and (transfer.body or ''):match('<Code>([%w_]+)</Code>') or nil
        job.error = string.format('%s falhou (HTTP %s, curl %s%s)', detail, tostring(status or '-'),
            tostring(transfer.exitCode), s3code and ', ' .. s3code or '')
        return true
    end

    if job.phase == 'put' then
        local args = string.format('--head --fail --suppress-connect-headers --connect-timeout 10 --url "%s"', job.publicLink)
        local nextTransfer, message = CurlJob.start(args, job.out, 30)
        if not nextTransfer then job.error = message; return true end
        job.transfer, job.phase = nextTransfer, 'head'
        return false
    end

    local mime = (transfer.body or ''):lower():match('\ncontent%-type:[ \t]*([^%s;]+)')
    if status ~= 200 or mime ~= job.mime then
        job.error = 'O endereco publico nao retornou o formato esperado'
    else
        job.link = job.publicLink
    end
    return true
end

function M.useRemote(value)
 if type(value)=='table'and value.provider=='oci'then
  if not oracleBase(value.uploadUrl,true)or not oracleBase(value.publicUrl,false)or value.publicUrl:find('/p/',1,true) then return false end
  local function resource(url)return url:match('(/n/.*)$')end
  if value.uploadUrl:match('^https://([^/]+)')~=value.publicUrl:match('^https://([^/]+)')or resource(value.uploadUrl)~=resource(value.publicUrl)then return false end
  local fallbacks={}
  if value.fallbackPublicUrls~=nil then
   if type(value.fallbackPublicUrls)~='table'or#value.fallbackPublicUrls>1 then return false end
   for _,url in ipairs(value.fallbackPublicUrls)do if url~=LEGACY_PUBLIC then return false end;fallbacks[#fallbacks+1]=url end
  end
  M.remote={provider='oci',uploadUrl=value.uploadUrl,publicUrl=value.publicUrl,fallbackPublicUrls=fallbacks}
  M.remoteStatus='Oracle Cloud configurada pela API (somente em memoria).';return true
 end
 if type(value)=='table'and value.provider~=nil and value.provider~='r2'then return false end
 if type(value)~='table'or type(value.accessKey)~='string'or not value.accessKey:match('^[%w_%-]+$')or#value.accessKey<16
 or type(value.secretKey)~='string'or#value.secretKey<32 or not value.secretKey:match('^[%w_%-]+$')
 or type(value.endpoint)~='string'or(not value.endpoint:match('^https://%x+%.r2%.cloudflarestorage%.com$')and not value.endpoint:match('^https://%x+%.[%a]+%.r2%.cloudflarestorage%.com$'))
 or type(value.bucket)~='string'or not value.bucket:match('^[a-z0-9][a-z0-9%-]+[a-z0-9]$')
 or type(value.publicUrl)~='string'or not value.publicUrl:match('^https://[%w%.%-]+$')then return false end
 M.remote={endpoint=value.endpoint,bucket=value.bucket,publicUrl=value.publicUrl,inline='user = "'..value.accessKey..':'..value.secretKey..'"\n'}
 M.remoteStatus='R2 configurado pela API (somente em memoria).';return true
end
function M.updateRemote(session)
 if M.remoteJob and CurlJob.poll(M.remoteJob)then
  local job=M.remoteJob;M.remoteJob=nil
  if job.session==M.remoteSession then
   local ok,data=pcall(decodeJson,job.body or'')
   if job.connect and job.exitCode==0 and ok and type(data)=='table'and validConnection(data.connection)then
    M.saveConnection(data.connection);M.remoteRetry=0
   elseif not job.connect and job.exitCode==0 and ok and type(data)=='table'and M.useRemote(data.storage)then
    M.remoteRetry=0
   else
    if ok and type(data)=='table'and data.error=='unauthorized'and not job.connect then M.clientConnection=nil;M.legacyConnection=nil;M.skipSaved=true end
    M.remoteStatus=job.connect and'Falha ao vincular a credencial instalada na API. Tentando novamente.'or'Armazenamento indisponivel na API. Confira as variaveis na Vercel.';M.remoteRetry=os.time()+30
   end
  end
 end
 if M.remoteSession~=session then M.remoteSession=session;M.remote=nil;M.remoteRetry=0 end
 if not session or M.remote or M.remoteJob or os.time()<(M.remoteRetry or 0)then return end
 M.remoteRetry=os.time()+30
 local cfg=M.onlineConfig()
 if not validConnection(cfg)then
  local credentials=existingCredentials()
  if not credentials then M.remoteStatus='Nenhuma credencial instalada para vincular a API.';return end
  M.remoteJob=CurlJob.start('--config - --basic --fail --proto "=https" --connect-timeout 5 --max-filesize 8192 "https://agtmod-api.vercel.app/api/connect"','.json',10,false,'request = "POST"\n'..credentials)
  if M.remoteJob then M.remoteJob.session=session;M.remoteJob.connect=true;M.remoteStatus='Vinculando automaticamente a credencial instalada...'end
  return
 end
 M.remoteJob=CurlJob.start('--config - --fail --proto "=https" --connect-timeout 5 --max-filesize 8192 "'..cfg.Endpoint:gsub('/$','')..'/api/storage"','.json',10,false,'request = "POST"\nheader = "Authorization: Bearer '..cfg.Token..'"\nheader = "X-AGT-Storage-Protocol: 2"\n')
 if M.remoteJob then M.remoteJob.session=session;M.remoteStatus='Buscando armazenamento na API...'end
end

return M
