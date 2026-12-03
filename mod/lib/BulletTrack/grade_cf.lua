local clock = require 'lib.BulletTrack.obs_codec'
local GradeCF = {}
GradeCF.__index = GradeCF

local POINTS = {
    {x = -963.8510, y = -1041.4498, z = 96.0219, heading = 44.0732},
    {x = -957.3495, y = -1048.2871, z = 96.2960, heading = 223.8770},
    {x = -971.8281, y = -1033.3494, z = 95.7770, heading = 43.1025}
}
local SETTLE_MS, INTERVAL_MS = 1200, 1500

function GradeCF.new(options)
    return setmetatable({
        now = options.now or clock.tick,
        ready = options.ready,
        teleport = options.teleport,
        position = options.position,
        send = options.send,
        message = options.message,
        active = false,
        sent = 0
    }, GradeCF)
end

function GradeCF:move(index)
    self.index, self.phase = index, 'settle'
    local point = POINTS[index]
    self.teleport(point.x, point.y, point.z, point.heading)
    self.since = self.now()
end

function GradeCF:start()
    if self.active then
        self.message('Sequencia em andamento. Use /agt gradecf cancelar para interromper.')
        return false
    end
    local ready, reason = self.ready()
    if not ready then self.message(reason); return false end
    self.active, self.sent = true, 0
    self.message('Criando as grades do CF. Aguarde sem mover o personagem.')
    self:move(1)
    return true
end

function GradeCF:cancel(reason)
    if not self.active then return false end
    self.active, self.phase = false, nil
    self.message(string.format('Sequencia interrompida: %s. Comandos enviados: %d/3.', reason, self.sent))
    return true
end

function GradeCF:update()
    if not self.active then return end
    local ready, reason = self.ready()
    if not ready then self:cancel(reason); return end
    local interval = self.phase == 'settle' and SETTLE_MS or INTERVAL_MS
    if clock.elapsed(self.now(), self.since) < interval then return end
    if self.phase == 'settle' then
        local point = POINTS[self.index]
        local x, y, z, heading = self.position()
        local distance = (x - point.x)^2 + (y - point.y)^2 + (z - point.z)^2
        local angle = math.abs((heading - point.heading + 180) % 360 - 180)
        if not (distance <= 1 and angle <= 5) then
            self:cancel('posicao ou direcao alterada antes da grade ' .. self.index)
            return
        end
        self.send('/grade criar')
        self.sent = self.sent + 1
        self.phase, self.since = 'interval', self.now()
        self.message(string.format('CF: comando da grade %d/3 enviado.', self.sent))
    elseif self.index < #POINTS then
        self:move(self.index + 1)
    else
        self.active, self.phase = false, nil
        self.message('CF: os 3 comandos /grade criar foram enviados. Confira as grades no servidor.')
    end
end

return GradeCF
