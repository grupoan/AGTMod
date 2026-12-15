-- AdminGT: prints de evento (CF, X5, CAMP).
-- Print pelo F8 do SA-MP, envio ao armazenamento configurado pela API pelo curl.exe do Windows (sem janela)
-- e registro em um .txt por semana, separado por data.
local ffi = require 'ffi'
local R2 = require 'lib.BulletTrack.r2_prints'
local M = {}

local user
local kernel

-- Publica o arquivo completo. Uma falha de escrita preserva a copia anterior.
local function writeAtomic(path, content)
    local temporary = path .. '.tmp'
    local file, openError = io.open(temporary, 'wb')
    if not file then return nil, openError end
    local written, writeError = file:write(content)
    local closed, closeError = file:close()
    if not written or not closed then return nil, writeError or closeError end
    if not kernel then
        pcall(ffi.cdef, 'int __stdcall MoveFileExA(const char*, const char*, unsigned long);')
        kernel = ffi.load('kernel32')
    end
    if kernel.MoveFileExA(temporary, path, 9) == 0 then
        return nil, 'nao foi possivel publicar ' .. path
    end
    return true
end

local function user32()
    if user then return user end
    pcall(ffi.cdef, 'void __stdcall keybd_event(unsigned char, unsigned char, unsigned long, unsigned long);')
    user = ffi.load('user32')
    return user
end

local function fileSize(path)
    local file = io.open(path, 'rb')
    if not file then return nil end
    local size = file:seek('end')
    file:close()
    return size
end

-- Pasta onde o SA-MP grava os prints do F8.
function M.screensDir()
    local documents
    if type(getFolderPath) == 'function' then
        local ok, path = pcall(getFolderPath, 5)
        if ok and type(path) == 'string' and path ~= '' then documents = path end
    end
    documents = documents or ((os.getenv('USERPROFILE') or 'C:') .. '\\Documents')
    return documents .. '\\GTA San Andreas User Files\\SAMP\\screens'
end

-- Nomes dos prints existentes. O SA-MP pode reaproveitar numeros livres,
-- entao o print novo e o nome que nao existia antes, nao o maior numero.
function M.listScreenshots(dir)
    local names = {}
    if type(findFirstFile) ~= 'function' then return names end
    local handle, name = findFirstFile(dir .. '\\sa-mp-*.png')
    while handle and name do
        names[name:lower()] = true
        name = findNextFile(handle)
    end
    if handle then findClose(handle) end
    return names
end

function M.findNewScreenshot(dir, before)
    for name in pairs(M.listScreenshots(dir)) do
        if not before[name] then return dir .. '\\' .. name end
    end
    return nil
end

-- Pronto quando o tamanho para de mudar entre duas leituras.
function M.fileReady(path, lastSize)
    local size = fileSize(path)
    return size ~= nil and size > 0 and size == lastSize, size
end

function M.pressScreenshotKey(down)
    user32().keybd_event(0x77, 0x42, down and 0 or 2, 0)
end

M.startUpload = R2.start
M.pollUpload = R2.poll

-- Um arquivo por semana, comecando na segunda-feira.
function M.weekFile(dir, time)
    local t = os.date('*t', time)
    local back = (t.wday + 5) % 7
    local monday = os.time({year = t.year, month = t.month, day = t.day - back, hour = 12})
    return dir .. '\\Prints_semana_' .. os.date('%d-%m-%Y', monday) .. '.txt'
end

-- Prepara a linha exata para persistir antes de publicar o TXT semanal.
local function prepareEntry(path, event, startText, endText)
    local header = '== ' .. os.date('%d/%m/%Y', event.time) .. ' =='
    local detail = string.format('(%s) - %s vs %s - (%s e %s) - (%s)',
        event.kind, event.teamA, event.teamB, startText, endText, event.day)
    local count, lastHeader = 0, nil
    local content = ''
    local file, readError, readCode = io.open(path, 'r')
    if not file and readCode ~= 2 then return nil, readError end
    if file then
        content = file:read('*a')
        file:close()
        if not content then return nil, 'falha ao ler o TXT semanal' end
        for line in content:gmatch('[^\r\n]+') do
            if line:match('^== .+ ==$') then
                lastHeader, count = line, 0
            elseif line:match('^%d+ %- ') then
                -- Somente a linha reservada por este evento identifica uma repeticao.
                if lastHeader == header and line == event.entryLine then
                    return line
                end
                count = count + 1
            end
        end
    end
    if content ~= '' and content:sub(-1) ~= '\n' then content = content .. '\n' end
    if lastHeader ~= header then
        content = content .. (lastHeader and '\n' or '') .. header .. '\n'
        count = 0
    end
    local line = tostring(count + 1) .. ' - ' .. detail
    event.entryLine = line
    return line, content .. line .. '\n'
end

function M.prepareEntry(path, event, startText, endText)
    local line, contentOrError = prepareEntry(path, event, startText, endText)
    if not line then return nil, contentOrError end
    return line
end

-- Acrescenta a linha do evento na secao do dia; a numeracao recomeca a cada dia.
function M.appendEntry(path, event, startText, endText)
    local line, contentOrError = prepareEntry(path, event, startText, endText)
    if not line then return nil, contentOrError end
    if not contentOrError then return line end
    local written, writeError = writeAtomic(path, contentOrError)
    if not written then return nil, writeError end
    return line
end

-- O mesmo arquivo guarda o evento aberto e todos os encerramentos pendentes.
-- Arquivos antigos, sem secoes, continuam sendo lidos como um evento aberto.
local stateFields = {'kind', 'teamA', 'teamB', 'day', 'time', 'finished',
    'startPath', 'startLink', 'startError', 'endPath', 'endLink', 'endError', 'entryLine', 'agendaId'}

function M.saveState(path, event, pending)
    local lines = {'# BulletTrack eventos v2\n'}
    local function record(section, value)
        lines[#lines + 1] = section .. '\n'
        for _, key in ipairs(stateFields) do
            if value[key] ~= nil then
                lines[#lines + 1] = key .. '=' .. tostring(value[key]):gsub('[\r\n]', ' ') .. '\n'
            end
        end
    end
    if event then record('[aberto]', event) end
    for _, value in ipairs(pending or {}) do record('[pendente]', value) end
    return writeAtomic(path, table.concat(lines))
end

function M.loadState(path)
    local file = io.open(path, 'r')
    if not file then return nil, {} end
    local event, pending, current = nil, {}, nil
    local function finishRecord()
        if not current then return end
        current.time = tonumber(current.time)
        current.finished = current.finished == 'true' or current.finished == '1'
        if current.kind and current.teamA and current.teamB and current.day and current.time then
            if current.finished then pending[#pending + 1] = current else event = current end
        end
    end
    for line in file:lines() do
        if line == '[aberto]' or line == '[pendente]' then
            finishRecord()
            current = {finished = line == '[pendente]' and 'true' or 'false'}
        else
            local key, value = line:match('^(%w+)=(.*)$')
            if key then
                current = current or {}
                current[key] = value
            end
        end
    end
    file:close()
    finishRecord()
    return event, pending
end

return M
