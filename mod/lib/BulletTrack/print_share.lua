local R2 = require 'lib.BulletTrack.r2_prints'
local CurlJob = require 'lib.BulletTrack.curl_job'
local EventPrints = require 'lib.BulletTrack.event_prints'
local ffi = require 'ffi'
local Share = {}
Share.__index = Share

local PNG = '\137PNG\r\n\26\n'
local MAX_BYTES = 16 * 1024 * 1024
local MAX_SIDE = 4096
local MARKER = '[AGT-P2]'
-- Sender preview is disabled in the published mod.
local SHOW_OWN_PRINTS = false
local SHARE_KEYS = {0x71, 0x72, 0x7A}
Share.keys = SHARE_KEYS
Share.cursorKey = 0x7B

function Share.validKey(code)
    for _, key in ipairs(SHARE_KEYS) do
        if code == key then return true end
    end
    return false
end

function Share.keyName(code)
    return 'F' .. tostring(code - 0x6F)
end

local function playerName(value)
    local text = tostring(value or ''):gsub('[^%w%[%]_%.$@=%(%)%-]', ''):sub(1, 23)
    return text ~= '' and text or '-'
end

-- Only the server's admin-chat envelope and a fixed hash are accepted.
function Share.parse(text)
    if type(text) ~= 'string' or #text > 512 then return end
    text = text:gsub('{%x%x%x%x%x%x%x?%x?}', '')
    local payload = text:match('^%s*%*%* Chat dos Admins?:%s*(.-)%s*%*%*%s*$')
    if not payload then return end
    local envelope, digest, id = payload:match('^(.-)%[AGT%-P2%]%s+(%x+)%s+(%d+)$')
    if not digest then envelope, digest = payload:match('^(.-)%[AGT%-P2%]%s+(%x+)$') end
    local sender, target
    if digest then
        if id then
            if #id > 5 or tonumber(id) > 65534 then return end
            target = 'ID ' .. id
        end
    else
        -- Existing complete v1 announcements remain readable during the update.
        envelope, digest, sender, target = payload:match('^(.-)%[AGT%-PRINT:1%]%s+(%x+)%s+(%S+)%s+(%S+)$')
        if not digest or playerName(sender) ~= sender or playerName(target) ~= target then return end
    end
    if #digest ~= 64 then return end
    if envelope ~= '' then
        local nick = envelope:match('^([^%s:]+)%s*:%s*$')
            or envelope:match('^([^%s:]+)%s+%(%d+%)%s*:%s*$')
        if not nick then return end
        sender = playerName((nick:gsub('%(%d+%)$', '')))
    end
    return {digest = digest:lower(), sender = sender or 'Um admin', target = target or '-'}
end

function Share.new(imgui, encode, message)
    return setmetatable({
        imgui = imgui, encode = encode, message = message, notice = {}, seen = {},
        viewer = imgui.ImBool(false), serial = 0, generation = 0
    }, Share)
end

function Share:receive(text)
    local item = Share.parse(text)
    if item then self:notify(item) end
end

function Share:notify(item)
    local now = os.time()
    if not item.own and (self.seen[item.digest] or 0) > now then return end
    for digest, expiry in pairs(self.seen) do
        if expiry <= now then self.seen[digest] = nil end
    end
    self.seen[item.digest] = now + 60
    if item.own then
        table.insert(self.notice, 1, item)
    else
        self.notice[#self.notice + 1] = item
    end
    if #self.notice > 5 then
        table.remove(self.notice, item.own and #self.notice or 1)
    end
end

function Share:reset()
    self.generation = self.generation + 1
    self.notice, self.seen = {}, {}
    self.viewer.v, self.cursor = false, false
    if self.upload then self.upload.discard = true end
    if self.download then self.download.discard = true end
    self.openRequest = nil
end

function Share:toggleCursor()
    if self.viewer.v then
        self.viewer.v, self.cursor = false, false
    elseif #self.notice > 0 then
        self.cursor = not self.cursor
    end
end

function Share:start(directory, sender, target)
    if self.capturing or self.upload then return end
    if self.lastCapture and os.time() - self.lastCapture < 4 then return end
    local configured, err = R2.canUpload()
    if not configured then self.message(err); return end

    self.lastCapture = os.time()
    self.capturing = true
    local generation = self.generation
    lua_thread.create(function()
        local ok, failure = pcall(function()
            local screens = EventPrints.screensDir()
            wait(50)
            if generation ~= self.generation then return end
            local before = EventPrints.listScreenshots(screens)
            EventPrints.pressScreenshotKey(true)
            wait(80)
            EventPrints.pressScreenshotKey(false)
            local path, lastSize
            for _ = 1, 40 do
                if generation ~= self.generation then return end
                wait(250)
                if generation ~= self.generation then return end
                local found
                for name in pairs(EventPrints.listScreenshots(screens)) do
                    if not before[name] then
                        if found then error('Dois prints foram criados juntos. Tente novamente.', 0) end
                        found = screens .. '\\' .. name
                    end
                end
                if path ~= found then lastSize = nil end
                path = found
                if path then
                    local ready, size = EventPrints.fileReady(path, lastSize)
                    lastSize = size
                    if ready then
                        self.capturing = false
                        local job, uploadError = R2.start(path, directory .. '\\share-upload.txt')
                        if not job then error(uploadError, 0) end
                        self.upload = {job = job, sender = playerName(sender), target = target}
                        self.message('Print capturado. Enviando ao R2...')
                        return
                    end
                end
            end
            error('O SA-MP nao criou o print.', 0)
        end)
        self.capturing = false
        if not ok and generation == self.generation then self.message(tostring(failure)) end
    end)
end

local function pngSize(path)
    local file = io.open(path, 'rb')
    if not file then return end
    local count = file:seek('end')
    file:seek('set', 0)
    local header = file:read(24)
    file:close()
    if not count or count > MAX_BYTES or not header or #header ~= 24 or header:sub(1, 16) ~= PNG .. '\0\0\0\13IHDR' then return end
    local function uint32(offset)
        local a, b, c, d = header:byte(offset, offset + 3)
        return ((a * 256 + b) * 256 + c) * 256 + d
    end
    local width, height = uint32(17), uint32(21)
    if width < 1 or height < 1 or width > MAX_SIDE or height > MAX_SIDE or width * height > 12000000 then return end
    return width, height
end

function Share:releaseTexture()
    if self.texture then self.imgui.ReleaseTexture(self.texture); self.texture = nil end
end

function Share:update(directory)
    local upload = self.upload
    if upload and R2.poll(upload.job) then
        self.upload = nil
        if not upload.discard then
            if upload.job.link and upload.job.digest then
                local line = string.format('@%s %s', MARKER, upload.job.digest)
                if upload.target then line = line .. ' ' .. tostring(upload.target) end
                self.seen[upload.job.digest] = os.time() + 60
                local ok, result = pcall(sampSendChat, line)
                local sent = ok and result ~= false
                if sent and SHOW_OWN_PRINTS then
                    local target = upload.target and ('ID ' .. upload.target) or '-'
                    self:notify({digest = upload.job.digest, sender = upload.sender, target = target, own = true})
                end
                self.message(sent and 'Print enviado no chat dos admins.' or 'Falha ao avisar os admins.')
            else
                self.message(upload.job.error or 'Falha ao enviar print.')
            end
        end
    end

    if not self.viewer.v then self:releaseTexture() end
    if self.openRequest and not self.download then
        local item = self.openRequest
        self.openRequest = nil
        local url, err = R2.publicLink(item.digest)
        if url then
            self.serial = self.serial + 1
            local path = directory .. '\\share-view-' .. tostring(self.serial) .. '.png'
            local args = string.format('--fail --proto "=https" --connect-timeout 8 --max-filesize %d --url "%s"', MAX_BYTES, url)
            local job, downloadError = CurlJob.start(args, path, 30, true)
            if job then self.download = job else self.viewerStatus = downloadError end
        else
            self.viewerStatus = err
        end
    end

    local download = self.download
    if not download or not CurlJob.poll(download) then return end
    self.download = nil
    if not download.discard and self.viewer.v then
        local width, height
        if download.exitCode == 0 then width, height = pngSize(download.out) end
        if width and R2.fileDigest(download.out) == self.viewItem.digest then
            local ok, texture = pcall(self.imgui.CreateTextureFromFile, download.out)
            if ok and texture and texture ~= ffi.NULL then
                self.texture, self.width, self.height = texture, width, height
            end
        end
        if not self.texture then self.viewerStatus = 'Nao foi possivel carregar este print.' end
    end
    os.remove(download.out)
end

function Share:open(item)
    if self.download or self.openRequest then return end
    self.viewerStatus = 'Carregando print...'
    self.viewItem, self.openRequest = item, item
    self.viewer.v = true
end

function Share:draw(sw, sh, interactive)
    if self.capturing then return end
    local ui = self.imgui
    if self.viewer.v then
        local factor = math.min((sw * 0.88 - 26) / (self.width or 800), (sh * 0.84 - 75) / (self.height or 450), 1)
        local width, height = (self.width or 800) * factor, (self.height or 450) * factor
        ui.SetNextWindowPos(ui.ImVec2(sw / 2, sh / 2), ui.Cond.Always, ui.ImVec2(0.5, 0.5))
        ui.SetNextWindowSize(ui.ImVec2(math.max(220, width + 24), height + 65), ui.Cond.Always)
        if ui.Begin('Print de ' .. self.viewItem.sender .. '###AGTPrintViewer', self.viewer,
            bit.bor(ui.WindowFlags.NoResize, ui.WindowFlags.NoCollapse, ui.WindowFlags.NoSavedSettings)) then
            if self.texture then
                ui.Image(self.texture, ui.ImVec2(width, height))
            else
                ui.TextUnformatted(self.encode(self.viewerStatus))
            end
        end
        ui.End()
        return
    end

    local item = self.notice[1]
    if not item then return end
    local flags = bit.bor(ui.WindowFlags.NoTitleBar, ui.WindowFlags.NoMove, ui.WindowFlags.NoResize,
        ui.WindowFlags.NoSavedSettings, ui.WindowFlags.NoFocusOnAppearing)
    if not interactive then flags = bit.bor(flags, ui.WindowFlags.NoInputs) end
    local scale = math.max(1, math.min(2, sh / 1080))
    local width = math.min(380 * scale, sw - 36)
    local height = 164
    if item.target ~= '-' then height = height + 28 end
    if #self.notice > 1 then height = height + 28 end
    -- MoonImGui 1.52 skips auto-fit when a size is set for the current frame.
    ui.SetNextWindowPos(ui.ImVec2(sw - width - 18, 18), ui.Cond.Always)
    ui.SetNextWindowSize(ui.ImVec2(width, height * scale), ui.Cond.Always)
    ui.PushStyleVar(ui.StyleVar.WindowPadding, ui.ImVec2(16 * scale, 14 * scale))
    ui.PushStyleVar(ui.StyleVar.WindowRounding, 8 * scale)
    ui.PushStyleVar(ui.StyleVar.ItemSpacing, ui.ImVec2(10 * scale, 8 * scale))
    if ui.Begin('##AGTPrintNotice', nil, flags) then
        ui.SetWindowFontScale(1.3 * scale)
        ui.TextColored(ui.ImVec4(0.48, 0.8, 1, 1), item.own and 'Seu print foi enviado' or 'Novo print dos admins')
        ui.Separator()
        if item.own then
            ui.TextUnformatted(self.encode('Disponivel para visualizar'))
        else
            ui.TextWrapped('%s', self.encode(item.sender .. ' enviou um print.'))
        end
        if item.target ~= '-' then ui.TextUnformatted(self.encode('Observando ' .. item.target)) end
        if #self.notice > 1 then ui.TextUnformatted(self.encode(tostring(#self.notice) .. ' prints na fila')) end
        if interactive then
            local buttonWidth = math.min(126 * scale, (width - 46 * scale) / 2)
            if ui.Button('Exibir', ui.ImVec2(buttonWidth, 36 * scale)) then self:open(item) end
            ui.SameLine()
            if ui.Button('Dispensar', ui.ImVec2(buttonWidth, 36 * scale)) then
                table.remove(self.notice, 1)
                if #self.notice == 0 then self.cursor = false end
            end
        else
            ui.TextUnformatted(self.encode((self.cursorLabel and self.cursorLabel()or'F12')..' para clicar em Exibir'))
        end
    end
    ui.End()
    ui.PopStyleVar(3)
end

return Share
