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

function Voice:enqueue(digest, sender, now, own)
    local item = {digest = digest, sender = sender, expires = now + MAX_AGE, own = own}
    if own then
        if #self.queue >= MAX_QUEUE then table.remove(self.queue, #self.queue) end
        table.insert(self.queue, 1, item)
    else
        self.queue[#self.queue + 1] = item
    end
end

function Voice:reset()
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
        if download.discard or expired or not enabled or (not self.playing and not self.record) then
            self.download = nil
            if not download.discard and enabled and not expired then
                local wav, duration
                if download.job.exitCode == 0 then wav, duration = M.readWav(download.job.out) end
                if wav and R2.fileDigest(download.job.out) == download.item.digest then
                    local buffer = Device.play(wav)
                    if buffer then
                        self.playing = {buffer = buffer, started = now, duration = duration}
                        self.message(download.item.own and 'Reproduzindo seu audio.' or ('Audio de ' .. download.item.sender .. '.'))
                    else
                        self.message('O Windows nao conseguiu reproduzir o audio.')
                    end
                else
                    self.message(download.item.own and 'Nao foi possivel carregar seu audio.'
                        or ('Nao foi possivel carregar o audio de ' .. download.item.sender .. '.'))
                end
            end
            os.remove(download.job.out)
        end
    end

    if enabled and not self.download and #self.queue > 0 then
        local item = table.remove(self.queue, 1)
        if os.time() <= item.expires then
            local url, err = R2.publicLink(item.digest, 'voice')
            if url then
                self.serial = self.serial + 1
                local path = directory .. '\\voice-recv-' .. self.serial .. '.wav'
                local args = string.format('--fail --proto "=https" --connect-timeout 8 --max-filesize %d --url "%s"', MAX_FILE, url)
                local job, problem = CurlJob.start(args, path, 20, true)
                if job then self.download = {job = job, item = item} else self.message(problem) end
            else
                self.message(err)
            end
        end
    end
end

function Voice:close()
    self:reset()
    self:stopRecording(false)
    self:stopPlayback()
end

return M
