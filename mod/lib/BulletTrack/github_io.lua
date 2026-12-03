local Curl=require 'lib.BulletTrack.curl_job'
local M={}
function M.mkdir(path)
 if doesDirectoryExist(path)then return end
 local parent=path:match('^(.*)[/\\][^/\\]+$');if parent and not doesDirectoryExist(parent)then M.mkdir(parent)end
 createDirectory(path)
end
function M.read(path,limit)
 local f=io.open(path,'rb');if not f then return nil end
 local text=f:read((limit or 1048576)+1);f:close()
 if not text or #text>(limit or 1048576)then return nil end;return text
end
function M.write(path,text)
 local f,err=io.open(path..'.tmp','wb');if not f then return nil,err end
 local ok=f:write(text);local closed=f:close();if not ok or not closed then return nil,'Falha de escrita'end
 local ffi=require 'ffi';pcall(ffi.cdef,'int __stdcall MoveFileExA(const char*,const char*,unsigned long);')
 return ffi.load('kernel32').MoveFileExA(path..'.tmp',path,9)~=0
end
function M.json(text)
 if type(text)~='string'or #text>1048576 or type(decodeJson)~='function'then return nil end
 text=text:gsub('^\239\187\191','')
 local ok,value=pcall(decodeJson,text);return ok and type(value)=='table'and value or nil
end
function M.start(url,limit)
 assert(type(url)=='string'and url:match('^https://')and not url:find('["%c ]'),'URL invalida')
 return Curl.start('--fail --location --proto "=https" --proto-redir "=https" --max-redirs 5 --max-filesize '..(limit or 1048576)..' -A "AdminGT/2.5.0" "'..url..'"','.download',25,true)
end
function M.poll(job,limit)
 if not Curl.poll(job)then return false end
 local body=job.exitCode==0 and M.read(job.out,limit)or nil;os.remove(job.out)
 return true,body,job.exitCode
end
function M.sha(path)
 local ffi=require 'ffi'
 for _,decl in ipairs({
  'long __stdcall BCryptOpenAlgorithmProvider(void**,const wchar_t*,const wchar_t*,unsigned long);',
  'long __stdcall BCryptCreateHash(void*,void**,unsigned char*,unsigned long,unsigned char*,unsigned long,unsigned long);',
  'long __stdcall BCryptHashData(void*,const unsigned char*,unsigned long,unsigned long);',
  'long __stdcall BCryptFinishHash(void*,unsigned char*,unsigned long,unsigned long);',
  'long __stdcall BCryptDestroyHash(void*);','long __stdcall BCryptCloseAlgorithmProvider(void*,unsigned long);'
 })do pcall(ffi.cdef,decl)end
 local file=io.open(path,'rb');if not file then return nil end
 local b=ffi.load('bcrypt');local alg,hash=ffi.new('void*[1]'),ffi.new('void*[1]')
 local name=ffi.new('wchar_t[7]',{83,72,65,50,53,54,0});local digest
 if b.BCryptOpenAlgorithmProvider(alg,name,nil,0)==0 then
  if b.BCryptCreateHash(alg[0],hash,nil,0,nil,0,0)==0 then
   local ok=true
   while true do local block,err=file:read(262144);if not block then ok=not err;break end
    if b.BCryptHashData(hash[0],block,#block,0)~=0 then ok=false;break end
   end
   local bytes=ffi.new('unsigned char[32]')
   if ok and b.BCryptFinishHash(hash[0],bytes,32,0)==0 then digest=ffi.string(bytes,32):gsub('.',function(c)return string.format('%02x',c:byte())end)end
   b.BCryptDestroyHash(hash[0])
  end
  b.BCryptCloseAlgorithmProvider(alg[0],0)
 end
 file:close();return digest
end
return M
