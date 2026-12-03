
local bit = require 'bit'

local M, Monitor = {}, {}
Monitor.__index = Monitor

-- Configuracoes gerais
local LIMIT_MS = 40000
local GAP_MS = 1000

-- Deteccao mobile (calibracao inicial)
local MOBILE_SPRINT_MIN_SPEED = 0.145
local MOBILE_START_CONFIRM_MS = 1800

-- Analise de velocidade
local CALIBRATION_MS = 3000
local SPEED_KEEP_RATIO = 0.80
local CONFIRM_MS = 3000
local SPEED_DROP_CONFIRM_MS = 1200
local MIN_MOVEMENT_SPEED = 0.02

-- Bits de controle
local KEY_SPRINT = 8
local KEY_CROUCH = 2
local KEY_JUMP = 32
local KEY_WALK = 1024

-- Animacoes de sprint
local sprintAnimations = {
    [462] = true,
    [910] = true,
    [1246] = true,
    [1247] = true,
    [1248] = true
}

local function elapsed(now, before)
    return (now - before) % 4294967296
end

local function finite(n)
    return type(n) == 'number'
        and n == n
        and n > -math.huge
        and n < math.huge
end

local function integer(n, low, high)
    return finite(n)
        and n % 1 == 0
        and n >= low
        and n <= high
end

local function vector(v)
    local kind = type(v)

    return (kind == 'table' or kind == 'cdata')
        and finite(v.x)
        and finite(v.y)
        and finite(v.z)
end

-- Mediana: reduz influencia de picos de velocidade.
local function median(values)
    if not values or #values == 0 then
        return nil
    end

    local copy = {}

    for i, v in ipairs(values) do
        copy[i] = v
    end

    table.sort(copy)

    local n = #copy

    if n % 2 == 1 then
        return copy[(n + 1) / 2]
    end

    return (copy[n / 2] + copy[n / 2 + 1]) / 2
end

function M.new(clock)
    return setmetatable({
        clock = clock,
        target = nil,

        incidents = 0,
        peakMs = 0,
        durationMs = 0,

        pendingAlerts = {},

        status = 'aguardando corrida',

        -- Diagnostico
        syncCount = 0,
        debug = nil,

        -- Controle interno
        candidateSpeeds = {},
        speedSamples = {}
    }, Monitor)
end

-- Encerra somente a observacao atual.
function Monitor:clearRun(reason)
    self.input = nil

    self.startedAt = nil
    self.candidateSince = nil

    self.candidateSpeeds = {}
    self.speedSamples = {}

    self.baselineSpeed = nil
    self.filteredSpeed = nil

    self.speedCheckSince = nil
    self.lowSpeedSince = nil

    self.durationMs = 0
    self.flagged = false

    self.status = reason or 'aguardando corrida'
end

-- Interrupcao completa.
function Monitor:reset(reason)
    self:clearRun(reason)

    self.previous = nil
    self.lastAccepted = nil
    self.checkedAt = nil
end

function Monitor:setTarget(id)
    if self.target == id then
        return
    end

    self.target = id
    self.incidents = 0
    self.peakMs = 0

    self.syncCount = 0
    self.debug = nil
    self.pendingAlerts = {}

    self:reset()
end

function Monitor:interrupt(id, reason)
    if self.target == id then
        self:reset(reason)
    end
end

-- Inicializa uma corrida confirmada.
function Monitor:beginRun(at, samples)
    self.startedAt = at

    self.candidateSince = nil
    self.candidateSpeeds = {}

    self.speedSamples = {}

    for i, speed in ipairs(samples or {}) do
        self.speedSamples[i] = speed
    end

    self.baselineSpeed = nil
    self.filteredSpeed = median(self.speedSamples)

    self.speedCheckSince = nil
    self.lowSpeedSince = nil

    self.durationMs = 0
    self.flagged = false

    self.status = 'calibrando velocidade'
end

-- Recepcao das sincronizacoes.
function Monitor:onSync(id, data)
    if id ~= self.target then
        return
    end

    self.syncCount = self.syncCount + 1

    if type(data) ~= 'table' then
        self:reset('dados invalidos')
        self.debug = {reason = 'dados invalidos'}
        return
    end

    local keysData = data.keysData

    -- Mobile pode nao informar bits de controle.
    if keysData == nil then
        keysData = 0
    end

    if not integer(keysData, 0, 65535)
        or not finite(data.health)
        or data.health <= 0
        or data.specialAction ~= 0
        or not vector(data.moveSpeed)
        or not vector(data.position) then

        self:reset('dados de corrida indisponiveis')
        self.debug = {reason = 'dados invalidos'}
        return
    end

    local animation = data.animationId

    if animation ~= nil
        and not integer(animation, 0, 65535) then

        self:reset('animacao invalida')
        self.debug = {reason = 'animacao invalida'}
        return
    end

    local sprintKey =
        bit.band(keysData, KEY_SPRINT) ~= 0

    local sprintAnimation =
        animation ~= nil
        and animation ~= 0
        and sprintAnimations[animation] == true

    local manualWalk =
        bit.band(keysData, KEY_WALK) ~= 0

    local blockedKeys =
        bit.band(keysData, KEY_CROUCH + KEY_JUMP)

    local vx = data.moveSpeed.x
    local vy = data.moveSpeed.y

    local speed2 = vx * vx + vy * vy
    local speed = math.sqrt(speed2)

    local surf = data.surfingVehicleId

    self.debug = {
        keysData = keysData,
        blockedKeys = blockedKeys,
        speed = speed,
        surf = surf,
        sprintKey = sprintKey,
        sprintAnimation = sprintAnimation,
        manualWalk = manualWalk
    }

    -- Veiculo ou superficie.
    if surf ~= nil and surf ~= 0 and surf ~= 65535 then
        self:reset('veiculo/superficie')
        self.debug.reason = 'veiculo/superficie'
        return
    end

    -- Pulo ou agachamento.
    if blockedKeys ~= 0 then
        self:reset('movimento interrompido')
        self.debug.reason = 'movimento interrompido'
        return
    end

    -- Uma animacao explicita de caminhada/corrida comum interrompe o sprint,
    -- mesmo que o jogador continue segurando a tecla de sprint.
    if animation and animation ~= 0 and not sprintAnimation then
        self:reset('sem animacao de sprint')
        self.debug.reason = 'sem animacao de sprint'
        return
    end

    local now = self.clock()
    local previous = self.previous

    -- Verifica intervalo entre sincronizacoes.
    if previous and elapsed(now, previous.at) > GAP_MS then
        self:reset('sincronizacao interrompida')
        previous = nil
    end

    local x = data.position.x
    local y = data.position.y

    if previous then
        local displacement2 =
            (x - previous.x)^2 +
            (y - previous.y)^2

        local delta = elapsed(now, previous.at)
        local maxStep = 10 + 20 * delta / 1000

        if displacement2 > maxStep^2 then
            self:reset('posicao descontinua')
            previous = nil

        elseif displacement2 <= 0.001^2 then
            self:clearRun('jogador parado')

            self.previous = {
                x = x,
                y = y,
                at = now
            }

            self.debug.reason = 'jogador parado'
            return
        end
    end

    self.previous = {
        x = x,
        y = y,
        at = now
    }

    -- Primeira sincronizacao: aguarda a proxima.
    if not previous then
        self.input = nil
        self.debug.reason = 'aguardando sincronizacao'
        return
    end

    if speed2 <= MIN_MOVEMENT_SPEED^2 then
        self:clearRun('jogador parado')
        self.debug.reason = 'velocidade baixa'
        return
    end

    -- Sem animacao no Sync, a velocidade sustentada confirma o candidato.
    self.input = {
        at = now,
        speed = speed,
        sprintKey = sprintKey,
        sprintAnimation = sprintAnimation,
        manualWalk = manualWalk
    }
end

-- Analise principal.
function Monitor:update()
    local now = self.clock()

    if self.checkedAt
        and elapsed(now, self.checkedAt) > GAP_MS then

        self:reset('observacao interrompida')
        return
    end

    self.checkedAt = now

    local input = self.input

    if not input then
        return
    end

    if elapsed(now, input.at) > GAP_MS then
        self:reset('sincronizacao interrompida')
        return
    end

    if self.lastAccepted == input.at then
        return
    end

    self.lastAccepted = input.at

    -- Modo caminhada manual.
    if input.manualWalk then
        self:clearRun('caminhada')
        return
    end

    if input.speed < MOBILE_SPRINT_MIN_SPEED then
        self:clearRun('velocidade abaixo de sprint')
        return
    end

    local startedThisSample = false

    -- Identificacao inicial da corrida.
    if not self.startedAt then

        if input.sprintAnimation then
            -- Animacao e velocidade confirmam o inicio.
            self:beginRun(input.at, {input.speed})
            startedThisSample = true

        elseif input.speed >= MOBILE_SPRINT_MIN_SPEED then

            -- Mobile: velocidade sustentada.
            if not self.candidateSince then
                self.candidateSince = input.at
                self.candidateSpeeds = {}
            end

            self.candidateSpeeds[
                #self.candidateSpeeds + 1
            ] = input.speed

            if elapsed(input.at, self.candidateSince)
                >= MOBILE_START_CONFIRM_MS then

                local samples = self.candidateSpeeds
                local startAt = self.candidateSince

                self:beginRun(startAt, samples)
                startedThisSample = true

            else
                self.status = 'confirmando sprint mobile'
                return
            end

        else
            self.candidateSince = nil
            self.candidateSpeeds = {}

            self.status = 'caminhada'
            return
        end
    end

    -- Atualiza velocidade filtrada.
    if not startedThisSample then
        self.filteredSpeed =
            self.filteredSpeed
            and (
                self.filteredSpeed * 0.65 +
                input.speed * 0.35
            )
            or input.speed
    end

    self.durationMs = elapsed(input.at, self.startedAt)

    self.peakMs = math.max(
        self.peakMs,
        self.durationMs
    )

    -- Calibracao inicial.
    if self.durationMs <= CALIBRATION_MS then

        if not startedThisSample then
            self.speedSamples[
                #self.speedSamples + 1
            ] = input.speed
        end

        self.status = 'calibrando velocidade'
        return
    end

    -- Referencia robusta da velocidade inicial.
    if not self.baselineSpeed then
        self.baselineSpeed = median(self.speedSamples)
    end

    if not self.baselineSpeed
        or self.baselineSpeed <= 0 then

        self:clearRun('velocidade indisponivel')
        return
    end

    if self.flagged then
        self.status = 'SUSPEITA de stamina'
        return
    end

    local minimumSpeed = math.max(
        MOBILE_SPRINT_MIN_SPEED,
        self.baselineSpeed * SPEED_KEEP_RATIO
    )

    -- Detecta reducao sustentada de velocidade.
    if self.filteredSpeed < minimumSpeed then

        self.lowSpeedSince =
            self.lowSpeedSince or input.at

        self.speedCheckSince = nil

        if elapsed(input.at, self.lowSpeedSince)
            >= SPEED_DROP_CONFIRM_MS then

            self:clearRun('velocidade reduzida')
            return
        end

        self.status = 'avaliando reducao de velocidade'
        return
    end

    self.lowSpeedSince = nil

    -- Antes de 40 segundos, apenas acompanha.
    if self.durationMs <= LIMIT_MS then
        self.speedCheckSince = nil
        self.status = 'sprint observado'
        return
    end

    -- Acima de 40 segundos, avalia a permanencia
    -- da velocidade de sprint.
    self.speedCheckSince =
        self.speedCheckSince or input.at

    if elapsed(input.at, self.speedCheckSince)
        >= CONFIRM_MS then

        self.flagged = true
        self.incidents = self.incidents + 1

        self.status = 'SUSPEITA de stamina'

        self.pendingAlerts[
            #self.pendingAlerts + 1
        ] = {
            id = self.target,
            durationMs = self.durationMs,
            limitMs = LIMIT_MS
        }

    else
        self.status = 'avaliando velocidade'
    end
end

function Monitor:takeAlerts()
    local alerts = self.pendingAlerts
    self.pendingAlerts = {}
    return alerts
end

function Monitor:view()
    return {
        durationMs = self.durationMs,
        limitMs = LIMIT_MS,
        status = self.status,
        suspicious = self.flagged,
        incidents = self.incidents,
        peakMs = self.peakMs,
        baselineSpeed = self.baselineSpeed,

        label = string.format(
            '%.1f / 40 s | %s',
            self.durationMs / 1000,
            self.status
        )
    }
end

return M
