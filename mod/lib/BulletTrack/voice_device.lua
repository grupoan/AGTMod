local ffi = require 'ffi'
local M = {rate = 16000, maxSeconds = 20}
M.maxBytes = M.rate * 2 * M.maxSeconds

ffi.cdef [[
typedef struct AGTWaveFormat {
    unsigned short tag, channels;
    unsigned long rate, byteRate;
    unsigned short alignment, bits, extra;
} AGTWaveFormat;
typedef struct AGTWaveHeader {
    char *data;
    unsigned long length, recorded;
    uintptr_t user;
    unsigned long flags, loops;
    struct AGTWaveHeader *next;
    uintptr_t reserved;
} AGTWaveHeader;
unsigned int __stdcall waveInOpen(void **, unsigned int, const AGTWaveFormat *, uintptr_t, uintptr_t, unsigned long);
unsigned int __stdcall waveInPrepareHeader(void *, AGTWaveHeader *, unsigned int);
unsigned int __stdcall waveInAddBuffer(void *, AGTWaveHeader *, unsigned int);
unsigned int __stdcall waveInStart(void *);
unsigned int __stdcall waveInReset(void *);
unsigned int __stdcall waveInUnprepareHeader(void *, AGTWaveHeader *, unsigned int);
unsigned int __stdcall waveInClose(void *);
int __stdcall PlaySoundA(const char *, void *, unsigned long);
]]

local win
local function driver()
    if not win then win = ffi.load('winmm') end
    return win
end

local function finish(record)
    local audio = driver()
    audio.waveInReset(record.handle)
    if record.prepared then
        local code = audio.waveInUnprepareHeader(record.handle, record.header, ffi.sizeof('AGTWaveHeader'))
        if code ~= 0 then return nil, code end
        record.prepared = false
    end
    local code = audio.waveInClose(record.handle)
    if code ~= 0 then return nil, code end
    record.handle = nil
    return true
end

function M.start()
    local audio = driver()
    local format = ffi.new('AGTWaveFormat', {1, 1, M.rate, M.rate * 2, 2, 16, 0})
    local handle = ffi.new('void *[1]')
    local code = audio.waveInOpen(handle, 0xFFFFFFFF, format, 0, 0, 0)
    if code ~= 0 then return nil, code end

    local record = {handle = handle[0], buffer = ffi.new('char[?]', M.maxBytes), header = ffi.new('AGTWaveHeader[1]')}
    record.header[0].data, record.header[0].length = record.buffer, M.maxBytes
    local size = ffi.sizeof('AGTWaveHeader')
    code = audio.waveInPrepareHeader(record.handle, record.header, size)
    record.prepared = code == 0
    if code == 0 then code = audio.waveInAddBuffer(record.handle, record.header, size) end
    if code == 0 then code = audio.waveInStart(record.handle) end
    if code == 0 then return record end
    if not finish(record) then return nil, code, record end
    return nil, code
end

function M.stop(record, save)
    local ok, code = finish(record)
    if not ok then return nil, code end
    if save then
        local bytes = math.min(tonumber(record.header[0].recorded), M.maxBytes)
        return ffi.string(record.buffer, bytes - bytes % 2)
    end
    return true
end

function M.play(wav)
    local audio = driver()
    -- SND_MEMORY needs an allocated buffer that outlives asynchronous playback.
    local buffer = ffi.new('char[?]', #wav)
    ffi.copy(buffer, wav, #wav)
    if audio.PlaySoundA(buffer, nil, 0x0007) == 0 then return nil end
    return buffer
end

function M.stopPlayback()
    if win then return win.PlaySoundA(nil, nil, 0) ~= 0 end
    return true
end

return M
