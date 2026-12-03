-- BulletTrack: localizacao aproximada de um IP pelo ip-api.com (gratis, sem chave, ate 45 consultas por minuto).
-- A localizacao por IP e a do provedor: pais e estado costumam acertar, cidade as vezes, bairro raramente.
local CurlJob = require 'lib.BulletTrack.curl_job'
local codec = require 'lib.BulletTrack.obs_codec'
local M = {}

local FIELDS = 'status,message,country,regionName,city,district,isp,mobile,proxy,hosting'

function M.validIp(ip)
    local parts = {tostring(ip):match('^(%d+)%.(%d+)%.(%d+)%.(%d+)$')}
    if #parts ~= 4 then return false end
    for _, part in ipairs(parts) do
        if #part > 3 or tonumber(part) > 255 then return false end
    end
    return true
end

-- Aceita a resposta antiga com IPv4 e a nova com MD5, com ou sem [ADMIN].
function M.parseServerMessage(message)
    local clean = tostring(message or ''):gsub('{%x+}', ''):match('^%s*(.-)%s*$')
    clean = clean:gsub('^%[ADMIN%]:%s*', '')
    local nickname, identifier = clean:match('^O jogador (.-) est.- conectado .-IP:%s*(%S+)$')
    if not nickname then return nil end
    nickname = nickname:match('^%s*(.-)%s*$')
    identifier = identifier:gsub('%.$', '')
    if nickname == '' then return nil end
    if M.validIp(identifier) then return nickname, identifier, 'ipv4' end
    if #identifier == 32 and identifier:match('^%x+$') then
        return nickname, identifier:upper(), 'md5'
    end
end

function M.start(ip, outPath)
    -- Somente IPv4 validado entra na linha de comando.
    if not M.validIp(ip) then return nil, 'IP invalido' end
    return CurlJob.start(string.format('"http://ip-api.com/json/%s?fields=%s&lang=pt-BR"', ip, FIELDS), outPath, 15)
end

M.poll = CurlJob.poll

function M.startHash(hash, outPath)
    if type(hash) ~= 'string' or #hash ~= 32 or not hash:match('^%x+$') then
        return nil, 'hash invalido'
    end
    local root = type(getWorkingDirectory) == 'function' and getWorkingDirectory() or 'moonloader'
    local file = io.open(root .. '\\config\\BulletTrack\\GeoIPLocal.ini', 'r')
    if not file then return nil, 'API local nao configurada em GeoIPLocal.ini' end
    local config = {}
    for line in file:lines() do
        local key, value = line:match('^%s*([%w_]+)%s*=%s*(.-)%s*$')
        if key then config[key] = value end
    end
    file:close()
    local url, token = config.ApiUrl or '', config.ReadToken or ''
    if not url:match('^https?://[%w%.%-]+:%d+$') or #token ~= 64 or not token:match('^%x+$') then
        return nil, 'endereco ou chave da API local invalidos'
    end
    return CurlJob.start(string.format('-H "Authorization: Bearer %s" "%s/v1/locations/%s?format=bullettrack"',
        token, url, hash:upper()), outPath, 15)
end

function M.parseHash(job)
    if job.exitCode ~= 0 then return nil, 'API local indisponivel (curl ' .. tostring(job.exitCode) .. ')' end
    local data = codec.unpack(job.body or '')
    if not data or not data.status then return nil, 'resposta invalida da API local' end
    if data.status == 'not_found' then return nil, data.message or 'hash sem correspondencia local', 'not_found' end
    if data.status ~= 'success' then return nil, data.message or 'resposta invalida da API local' end
    return {country=data.country or '',region=data.region or '',city=data.city or '',isp=data.isp or '',
        proxyType=data.proxy_type or '',locationBasis=data.location_basis or '',source=data.location_source or '',
        sourceLastSeen=data.source_last_seen or '',historical=data.historical=='1'}
end

local function utf8char(code)
    if code < 0x80 then return string.char(code) end
    if code < 0x800 then return string.char(0xC0 + math.floor(code / 64), 0x80 + code % 64) end
    return string.char(0xE0 + math.floor(code / 4096), 0x80 + math.floor(code / 64) % 64, 0x80 + code % 64)
end

local function text(body, key)
    local value = body:match('"' .. key .. '"%s*:%s*"([^"]*)"')
    if not value then return '' end
    value = value:gsub('\\u(%x%x%x%x)', function(hex) return utf8char(tonumber(hex, 16)) end)
    return (value:gsub('\\(.)', function(c) return (c == 'n' or c == 'r' or c == 't') and ' ' or c end))
end

local function flag(body, key)
    return body:match('"' .. key .. '"%s*:%s*(%a+)') == 'true'
end

-- Textos em UTF-8, como o ip-api devolve.
function M.parse(job)
    if job.exitCode ~= 0 then return nil, 'curl ' .. tostring(job.exitCode) end
    local body = job.body or ''
    if text(body, 'status') ~= 'success' then
        local message = text(body, 'message')
        return nil, message ~= '' and message or 'resposta invalida'
    end
    return {country = text(body, 'country'), region = text(body, 'regionName'), city = text(body, 'city'),
        district = text(body, 'district'), isp = text(body, 'isp'),
        mobile = flag(body, 'mobile'), proxy = flag(body, 'proxy'), hosting = flag(body, 'hosting')}
end

return M
