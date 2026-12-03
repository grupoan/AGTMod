-- Shared ASCII-safe journal format for MoonLoader (32-bit) and OBS Lua (64-bit).
local M = {}
local move, tick

local function windows()
    if move then return end
    local ffi = require 'ffi'
    pcall(ffi.cdef, 'int __stdcall MoveFileExA(const char*, const char*, unsigned long);')
    pcall(ffi.cdef, 'unsigned long __stdcall GetTickCount(void);')
    local win = ffi.load('kernel32')
    move = function(a,b) return win.MoveFileExA(a,b,9) ~= 0 end
    tick = function() return tonumber(win.GetTickCount()) end
end

function M.tick() windows();return tick() end
function M.elapsed(now,before) return (now-before)%4294967296 end
function M.root() return (os.getenv('LOCALAPPDATA') or '.') .. '/BulletTrack/OBS' end
function M.encode(value)
    return tostring(value or ''):gsub('[^%w%._%- ]',function(c) return string.format('%%%02X',c:byte()) end)
end
function M.decode(value)
    return value:gsub('%%(%x%x)',function(c) return string.char(tonumber(c,16)) end)
end
function M.pack(values)
    local keys,parts = {},{}
    for key in pairs(values) do if tostring(key):match('^[%w_]+$') then keys[#keys+1]=key end end
    table.sort(keys)
    for _,key in ipairs(keys) do parts[#parts+1]=key..'='..M.encode(values[key]) end
    return table.concat(parts,'&')
end
function M.unpack(line)
    if type(line)~='string' or #line>65536 then return nil end
    local data = {}
    for field in line:gmatch('[^&\r\n]+') do
        local key,value = field:match('^([%w_]+)=(.*)$')
        if not key or data[key]~=nil then return nil end
        data[key]=M.decode(value)
    end
    return data
end
function M.read(path)
    local file=io.open(path,'rb');if not file then return nil end
    local content=file:read(65537);file:close()
    return content and M.unpack(content) or nil
end
function M.atomic(path,values)
    local temporary=path..'.tmp'
    local file,errorMessage=io.open(temporary,'wb')
    if not file then return nil,errorMessage end
    local written,writeError=file:write(M.pack(values)..'\n')
    local closed,closeError=file:close()
    if not written or not closed then return nil,writeError or closeError end
    windows()
    if not move(temporary,path) then return nil,'nao foi possivel publicar '..path end
    return true
end
function M.append(path,values)
    local file,errorMessage=io.open(path,'ab');if not file then return nil,errorMessage end
    local written,writeError=file:write(M.pack(values)..'\n')
    local closed,closeError=file:close()
    if not written or not closed then return nil,writeError or closeError end
    return true
end
function M.lines(path,offset)
    local file=io.open(path,'rb');if not file then return {},offset or 0 end
    local length=file:seek('end') or 0
    offset=offset or 0;if offset>length then offset=0 end
    file:seek('set',offset)
    local chunk=file:read(262144) or '';file:close()
    local finish=chunk:match('.*()\n')
    if not finish then return {},offset end
    local rows={}
    for line in chunk:sub(1,finish):gmatch('[^\r\n]+') do
        local row=M.unpack(line);if row then rows[#rows+1]=row end
    end
    return rows,offset+finish
end
function M.length(path)
    local file=io.open(path,'rb');if not file then return 0 end
    local length=file:seek('end') or 0;file:close();return length
end
function M.timecode(ms)
    ms=math.max(0,math.floor(tonumber(ms) or 0))
    return string.format('%02d:%02d:%02d.%03d',math.floor(ms/3600000),math.floor(ms/60000)%60,math.floor(ms/1000)%60,ms%1000)
end
function M.basename(path) return tostring(path or ''):match('[^/\\]+$') or '' end
return M
