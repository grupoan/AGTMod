local ffi = require 'ffi'
local CurlJob = require 'lib.BulletTrack.curl_job'
local M = {}
local PRINT = {folder = 'prints', extension = '.png', mime = 'image/png'}
local VOICE = {folder = 'voice', extension = '.wav', mime = 'audio/wav'}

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

local function safePath(path)
    return type(path) == 'string' and path ~= '' and not path:find('["%c]')
end

local function readConfig(readOnly)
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
    local url = config.endpoint .. '/' .. config.bucket .. '/' .. key
    -- Treat brackets in the GTA installation path as literal characters.
    local args = string.format('--globoff --config "%s" --aws-sigv4 "aws:amz:auto:s3" --fail-with-body --include ' ..
        '--suppress-connect-headers --connect-timeout 10 --retry 2 --header "Expect:" ' ..
        '--header "Content-Type: %s" --header "x-amz-content-sha256: %s" --upload-file "%s" --url "%s"',
        config.credentials, asset.mime, digest, path, url)
    local transfer, err = CurlJob.start(args, outPath, 180)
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
    if job.link or job.error then return true end
    local transfer = job.transfer
    if not CurlJob.poll(transfer) then return false end

    local status = responseStatus(transfer)
    if transfer.exitCode ~= 0 or not status or status < 200 or status >= 300 then
        local detail = job.phase == 'put' and 'Envio S3' or 'Leitura publica'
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

return M
