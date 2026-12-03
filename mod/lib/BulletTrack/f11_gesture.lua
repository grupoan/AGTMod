local clock = require 'lib.BulletTrack.obs_codec'
local Gesture = {}
Gesture.__index = Gesture

local HOLD_MS = 350

function Gesture.new()
    return setmetatable({}, Gesture)
end

function Gesture:press()
    if not self.down then
        self.down = clock.tick()
        self.released = nil
        self.voice = false
        self.tapOnly = nil
    end
end

function Gesture:release()
    if self.down and not self.released then self.released = clock.tick() end
end

function Gesture:reset()
    self.down, self.released, self.voice, self.tapOnly = nil, nil, false, nil
end

function Gesture:update(allowed, voiceEnabled)
    if not allowed then self:reset(); return false, false end
    if not self.down then return false, false end
    if self.tapOnly == nil then self.tapOnly = not voiceEnabled end

    local elapsed = clock.elapsed(self.released or clock.tick(), self.down)
    if self.released then
        local tap = not self.voice and (elapsed < HOLD_MS or self.tapOnly)
        self:reset()
        return tap, false
    end
    if not self.voice and not self.tapOnly and voiceEnabled and elapsed >= HOLD_MS then
        self.voice = true
    end
    return false, self.voice and voiceEnabled
end

return Gesture
