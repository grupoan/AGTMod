local Monitor = require 'lib.BulletTrack.cf_monitor'
local clock = require 'lib.BulletTrack.obs_codec'
local function wrapped(ui, text)
    ui.PushTextWrapPos(0)
    ui.TextUnformatted(text)
    ui.PopTextWrapPos()
end
local Panel = {}
Panel.__index = Panel
local function clean(value)
    return tostring(value or ''):gsub('{%x+}',''):gsub('[%c|]',' '):sub(1,240)
end

function Panel.new(ui, encode, chat, options)
    options=options or {}
    local root=(os.getenv('LOCALAPPDATA') or os.getenv('TEMP') or '.') .. '\\AdminGT\\CF'
    return setmetatable({ui=ui,encode=encode,chat=chat,root=options.root or root,
        monitor=Monitor.new(options.clock or clock.tick),window=ui.ImBool(false),
        filter=ui.ImBuffer(192),follow=ui.ImBool(true),rows={},pending={},
        nickname=options.nickname or function(id) return sampGetPlayerNickname(id) end,
        ping=options.ping or function(id) return sampGetPlayerPing(id) end,
        ready=false,scroll=true}, Panel)
end

function Panel:init()
    if self.ready then return true end
    local parent=self.root:match('^(.*)\\[^\\]+$')
    if parent and not doesDirectoryExist(parent) then createDirectory(parent) end
    if not doesDirectoryExist(self.root) then createDirectory(self.root) end
    local file=io.open(self.root .. '\\CFSettings.ini','r')
    local limits={radius={25,500},damageWait={1000,4000}}
    if file then
        for line in file:lines() do
            local key,value=line:match('^([%w_]+)=(%d+)$')
            local bounds=key and limits[key]
            value=tonumber(value)
            if bounds and value and value>=bounds[1] and value<=bounds[2] then self.monitor.config[key]=value end
        end
        file:close()
    end
    self.path=self.root .. '\\CF.log'
    local probe,problem=io.open(self.path,'a')
    if not probe then self.chat('Nao foi possivel abrir o LOG CF: ' .. clean(problem));return false end
    probe:close()
    self.ready=true
    self:saveSettings()
    self:loadHistory()
    return true
end

function Panel:saveSettings()
    local file=io.open(self.root .. '\\CFSettings.ini','w')
    if not file then return false end
    local written=true
    for _,key in ipairs({'radius','rise','hits','damageWait'}) do
        if not file:write(key .. '=' .. self.monitor.config[key] .. '\n') then written=false end
    end
    if not file:write('overlay=0\n') then written=false end
    return file:close() and written
end

function Panel:loadHistory()
    self.rows={}
    local file=io.open(self.path,'rb')
    if not file then return end
    local length=file:seek('end') or 0
    file:seek('set',math.max(0,length-1048576))
    if length>1048576 then file:read('*l') end
    for line in file:lines() do
        self.rows[#self.rows+1]=line
        if #self.rows>1000 then table.remove(self.rows,1) end
    end
    file:close()
    self.scroll=true
end

function Panel:write(kind, text)
    local line=self.encode(string.format('[%s] [%s] %s',os.date('%d/%m/%Y %H:%M:%S'),kind,text))
    self.rows[#self.rows+1]=line
    if #self.rows>1000 then table.remove(self.rows,1) end
    self.scroll=true
    self.pending[#self.pending+1]=line
end

function Panel:flush()
    if not self.ready or #self.pending==0 then return end
    local file=io.open(self.path,'a')
    if not file then
        if not self.diskWarning then self.chat('Falha ao gravar LOG CF. As linhas pendentes serao tentadas novamente.');self.diskWarning=true end
        if self.monitor.enabled then self.monitor:setEnabled(false);self.chat('Modo CF desativado: LOG indisponivel.') end
        return
    end
    local written=file:write(table.concat(self.pending,'\n') .. '\n')
    local closed=file:close()
    if written and closed then self.pending={};self.diskWarning=false
    elseif not self.diskWarning then self.diskWarning=true;self.chat('Falha ao salvar LOG CF; confira o disco.') end
end

function Panel:setEnabled(enabled, reason)
    if not self:init() then return false end
    if self.monitor.enabled==enabled then return true end
    self.monitor:setEnabled(enabled)
    self:write('MODO',string.format('%s | %s | raio=%dm | aumento_min=%d | relatos_min=%d | espera=%dms',
        enabled and 'ATIVADO' or 'DESATIVADO',clean(reason or 'comando /agt modocf'),
        self.monitor.config.radius,self.monitor.config.rise,self.monitor.config.hits,self.monitor.config.damageWait))
    self:flush()
    if enabled and not self.monitor.enabled then return false end
    self.chat(enabled and 'Modo CF ATIVADO. Monitorando jogadores proximos. /agt logcf abre o historico.'
        or 'Modo CF DESATIVADO. Historico preservado em /agt logcf.')
    return true
end

function Panel:command(args, allowed)
    local lower=tostring(args):lower()
    if lower=='logcf' then
        if self:init() then self.window.v=not self.window.v;self.scroll=true end
        return true
    end
    if lower=='modocf' or lower=='modocf on' or lower=='modocf off' then
        local enabled=lower=='modocf on' or (lower=='modocf' and not self.monitor.enabled)
        if enabled and not allowed then self.chat('Ative o mod com DEL antes do modo CF.');return true end
        self:setEnabled(enabled)
        return true
    end
    return false
end

function Panel:process(center)
    if not self.ready then return end
    if self.monitor.enabled then self.monitor:setCenter(center);self.monitor:update() end
    for _,alert in ipairs(self.monitor:takeAlerts()) do
        local ok,nick=pcall(self.nickname,alert.id)
        nick=clean(ok and nick or ('ID ' .. alert.id))
        local label=string.format('%s [%d]',nick,alert.id)
        local summary,details,kind
        if alert.kind=='recovery' then
            kind='RECUPERACAO'
            summary=string.format('%s: recuperacao de colete %d -> %d (+%d).',label,alert.before,alert.after,alert.after-alert.before)
            details=string.format('vida=%d | amostras=%d | intervalo_sync=%dms | distancia=%.1fm | sem prova de cheat; conferir recuperacoes permitidas',
                alert.health,alert.samples,alert.duration,alert.distance)
        else
            kind='POSSIVEL BLOQUEIO'
            summary=string.format('%s: possivel bloqueio de dano; %d relatos, colete %d sem queda.',label,alert.hits,alert.armor)
            local shooters={}
            for shooter in pairs(alert.shooters) do shooters[#shooters+1]=shooter end
            table.sort(shooters)
            for index,value in ipairs(shooters) do shooters[index]=tostring(value) end
            details=string.format('vida=%d | arma=%d | relatos_locais=%d | dano_local_reportado=%.2f | atiradores=%s | janela=%dms | amostras_apos=%d | distancia=%.1fm | dano aplicado nao confirmado pelo servidor',
                alert.health,alert.weapon,alert.reports,alert.amount,table.concat(shooters,','),alert.duration,alert.samples,alert.distance)
        end
        local pingOk,ping=pcall(self.ping,alert.id)
        details=details .. string.format(' | ping=%s | idade_sync=%dms',
            clean(pingOk and ping or '?'),alert.syncAge or 0)
        self:write(kind,summary .. ' | ' .. details)
        if self.onAlert then pcall(self.onAlert,nick,kind,summary)end
        self.chat(summary .. ' Evidencias em /agt logcf.')
    end
    self:flush()
end

function Panel:draw()
    if not self.window.v then return end
    local ui=self.ui
    ui.SetNextWindowSize(ui.ImVec2(800,540),ui.Cond.FirstUseEver)
    local visible=ui.Begin('LOG CF | AdminGT',self.window)
    if visible then
        ui.TextUnformatted(self.encode('Modo CF: ' .. (self.monitor.enabled and 'ATIVO' or 'DESATIVADO') .. ' | /agt modocf alterna'))
        local stats=self.monitor:stats()
        ui.TextUnformatted(self.encode(string.format('Jogadores monitorados: %d | Com colete: %d | Em analise: %d | Aquecendo: %d | Raio: %dm',
            stats.tracked,stats.withArmor,stats.analyzing,stats.warming,self.monitor.config.radius)))
        ui.TextDisabled('Contagem local no raio configurado; participacao no CF nao confirmada pela mochila.')
        ui.TextDisabled('Exibicao 3D suspensa por instabilidade. Deteccoes CF preservadas.')
        wrapped(ui,self.encode('Alertas indicam suspeitas. Acertos reportados nao confirmam dano aplicado no servidor.'))
        if ui.CollapsingHeader('Parametros de analise') then
            local changed=false
            ui.TextUnformatted('Recuperacao: qualquer aumento recebido, sem espera ou minimo adicional.')
            ui.TextUnformatted('Possivel bloqueio: 1 relato de acerto, aguardando a sincronizacao.')
            for _,option in ipairs({{'radius','Raio (metros)',25,500},
                {'damageWait','Espera apos acerto (ms)',1000,4000}}) do
                local value=ui.ImInt(self.monitor.config[option[1]])
                if ui.SliderInt(option[2],value,option[3],option[4]) then self.monitor.config[option[1]]=value.v;changed=true end
            end
            if changed then
                self.monitor.players={}
                self:write('PARAMETROS',string.format('raio=%d | aumento_min=%d | relatos_min=%d | espera=%dms; bases reiniciadas',
                    self.monitor.config.radius,self.monitor.config.rise,self.monitor.config.hits,self.monitor.config.damageWait))
                self:saveSettings()
            end
        end
        ui.InputText('Filtro: nick, ID ou texto',self.filter)
        ui.SameLine()
        ui.Checkbox('Acompanhar novas linhas',self.follow)
        ui.Separator()
        ui.BeginChild('historico_cf',ui.ImVec2(0,-48),true)
        local filter=tostring(self.filter.v):lower()
        for _,line in ipairs(self.rows) do
            if filter=='' or line:lower():find(filter,1,true) then wrapped(ui,line) end
        end
        if #self.rows==0 then ui.TextUnformatted('Nenhuma ocorrencia registrada.') end
        if self.follow.v and self.scroll then ui.SetScrollHere(1);self.scroll=false end
        ui.EndChild()
        wrapped(ui,self.encode('Ultimas 1000 linhas na tela. Historico completo: ' .. self.path))
    end
    ui.End()
end

function Panel:close(reason)
    if self.monitor.enabled then self:setEnabled(false,reason or 'script encerrado') end
    self:flush()
end

return Panel
