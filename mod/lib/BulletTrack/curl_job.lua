-- BulletTrack: roda o curl.exe do Windows em segundo plano (sem janela e sem travar o jogo).
local ffi = require 'ffi'
local M = {}

local kernel
local function windows()
    if kernel then return kernel end
    if not pcall(ffi.typeof, 'BTStartupInfo') then
        ffi.cdef [[
            typedef struct BTStartupInfo {
                unsigned long cb; char* lpReserved; char* lpDesktop; char* lpTitle;
                unsigned long dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
                unsigned short wShowWindow, cbReserved2; unsigned char* lpReserved2;
                void* hStdInput; void* hStdOutput; void* hStdError;
            } BTStartupInfo;
            typedef struct BTProcessInfo { void* hProcess; void* hThread; unsigned long dwProcessId, dwThreadId; } BTProcessInfo;
        ]]
    end
    pcall(ffi.cdef, 'int __stdcall CreateProcessA(const char*, char*, void*, void*, int, unsigned long, void*, const char*, BTStartupInfo*, BTProcessInfo*);')
    pcall(ffi.cdef, 'unsigned long __stdcall WaitForSingleObject(void*, unsigned long);')
    pcall(ffi.cdef, 'int __stdcall GetExitCodeProcess(void*, unsigned long*);')
    pcall(ffi.cdef, 'int __stdcall TerminateProcess(void*, unsigned int);')
    pcall(ffi.cdef, 'int __stdcall CloseHandle(void*);')
    pcall(ffi.cdef, 'unsigned long __stdcall GetLastError(void);')
    pcall(ffi.cdef, 'unsigned long __stdcall GetTempPathA(unsigned long, char*);')
    pcall(ffi.cdef, 'unsigned int __stdcall GetTempFileNameA(const char*, const char*, unsigned int, char*);')
    kernel = ffi.load('kernel32')
    return kernel
end

-- Both Lua and the child curl process must use a real user-writable path.
-- Program Files paths can be virtualized for GTA while curl sees the protected path.
function M.tempFile(suffix)
    local k = windows()
    local directory, path = ffi.new('char[260]'), ffi.new('char[260]')
    local length = tonumber(k.GetTempPathA(260, directory))
    if length == 0 or length >= 260 or k.GetTempFileNameA(directory, 'AGT', 0, path) == 0 then
        return nil, 'Nao foi possivel criar arquivo temporario (Windows ' .. tonumber(k.GetLastError()) .. ').'
    end
    local result = ffi.string(path)
    if suffix and suffix ~= '.tmp' then
        if not suffix:match('^%.[%w]+$') or #suffix > 16 then
            os.remove(result)
            return nil, 'Extensao temporaria invalida.'
        end
        local renamed = result .. suffix
        if not os.rename(result, renamed) then
            os.remove(result)
            return nil, 'Nao foi possivel preparar o arquivo temporario.'
        end
        result = renamed
    end
    return result
end

-- outPath supplies only the extension; job.out is the actual temporary path.
function M.start(arguments, outPath, timeout, keepFile, input)
    local k = windows()
    local suffix = type(outPath) == 'string' and outPath:match('(%.[%w]+)$') or '.tmp'
    local actualPath, tempError = M.tempFile(suffix)
    if not actualPath then return nil, tempError end
    local curl = (os.getenv('SystemRoot') or 'C:\\Windows') .. '\\System32\\curl.exe'
    local command = string.format('"%s" -q -s -S --max-time %d -o "%s" %s', curl, timeout, actualPath, arguments)
    local startup = ffi.new('BTStartupInfo')
    startup.cb = ffi.sizeof(startup)
    local process = ffi.new('BTProcessInfo')
    local readPipe,writePipe,nullFile
    local closeHandle,writeInput
    if input~=nil then
        if type(input)~='string' or #input>65536 then os.remove(actualPath);return nil,'Envio ao forum excedeu o limite de texto.' end
        pcall(ffi.cdef,'void* __stdcall GetModuleHandleA(const char*);')
        pcall(ffi.cdef,'void* __stdcall GetProcAddress(void*,const char*);')
        if not pcall(ffi.typeof,'BTInputSecurity') then ffi.cdef[[typedef struct BTInputSecurity {unsigned long size;void* descriptor;int inherit;} BTInputSecurity;]] end
        local module=k.GetModuleHandleA('kernel32.dll')
        local function win(name,signature)return ffi.cast(signature,k.GetProcAddress(module,name))end
        local createPipe=win('CreatePipe','int (__stdcall *)(void**,void**,void*,unsigned long)')
        local handleInfo=win('SetHandleInformation','int (__stdcall *)(void*,unsigned long,unsigned long)')
        local createFile=win('CreateFileA','void* (__stdcall *)(const char*,unsigned long,unsigned long,void*,unsigned long,unsigned long,void*)')
        writeInput=win('WriteFile','int (__stdcall *)(void*,const void*,unsigned long,unsigned long*,void*)')
        closeHandle=k.CloseHandle
        local security=ffi.new('BTInputSecurity');security.size=ffi.sizeof(security);security.inherit=1
        local a,b=ffi.new('void*[1]'),ffi.new('void*[1]')
        if createPipe(a,b,security,131072)==0 then os.remove(actualPath);return nil,'Falha ao preparar entrada do curl.' end
        readPipe,writePipe=a[0],b[0];handleInfo(writePipe,1,0)
        nullFile=createFile('NUL',0x40000000,3,security,3,0x80,nil)
        if nullFile==ffi.cast('void*',-1) then closeHandle(readPipe);closeHandle(writePipe);os.remove(actualPath);return nil,'Falha ao preparar saida do curl.' end
        startup.dwFlags=0x100;startup.hStdInput=readPipe;startup.hStdOutput=nullFile;startup.hStdError=nullFile
    end
    local buffer = ffi.new('char[?]', #command + 1)
    ffi.copy(buffer, command)
    -- CREATE_NO_WINDOW
    if k.CreateProcessA(nil, buffer, nil, nil, input~=nil and 1 or 0, 0x08000000, nil, nil, startup, process) == 0 then
        local code = tonumber(k.GetLastError())
        os.remove(actualPath)
        if readPipe then closeHandle(readPipe);closeHandle(writePipe);closeHandle(nullFile) end
        return nil, 'curl.exe nao iniciou (erro ' .. code .. ')'
    end
    k.CloseHandle(process.hThread)
    if readPipe then
        closeHandle(readPipe);closeHandle(nullFile)
        local count=ffi.new('unsigned long[1]')
        local written=writeInput(writePipe,input,#input,count,nil);closeHandle(writePipe)
        if written==0 or tonumber(count[0])~=#input then
            k.TerminateProcess(process.hProcess,1);k.CloseHandle(process.hProcess);os.remove(actualPath)
            return nil,'Nao foi possivel enviar o texto ao curl.'
        end
    end
    return {process = process.hProcess, out = actualPath, keepFile = keepFile, startedAt = os.time(), timeout = timeout + 20}
end

-- true quando terminou; a resposta fica em job.body e o codigo de saida em job.exitCode.
function M.poll(job)
    if job.done then return true end
    local k = windows()
    if k.WaitForSingleObject(job.process, 0) ~= 0 then
        if os.time() - job.startedAt < job.timeout then return false end
        k.TerminateProcess(job.process, 1)
        k.WaitForSingleObject(job.process, 2000)
    end
    local code = ffi.new('unsigned long[1]')
    k.GetExitCodeProcess(job.process, code)
    k.CloseHandle(job.process)
    job.process = nil
    if not job.keepFile then
        local file = io.open(job.out, 'rb')
        job.body = file and file:read('*a') or ''
        if file then file:close() end
        os.remove(job.out)
    end
    job.exitCode = tonumber(code[0])
    job.done = true
    return true
end

return M
