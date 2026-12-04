local M={}
local names={'AdminGT.lua','cf_monitor','cf_panel','curl_job','event_prints','f11_gesture','grade_cf','ip_lookup','noreload_history','obs_bridge','obs_codec','print_share','r2_prints','sprint_monitor','voice_device','voice_message','weapon_monitor','forum_direct','forum_html','github_source','github_io','cf_schedule','cf_agenda','update_policy','mod_update','update_installer'}
M.paths={};for _,name in ipairs(names)do M.paths[name=='AdminGT.lua'and name or('lib/BulletTrack/'..name..'.lua')]=true end
function M.newer(a,b)
 local function parts(s)local x,y,z=tostring(s):match('^(%d+)%.(%d+)%.(%d+)$');return x and{tonumber(x),tonumber(y),tonumber(z)}end
 a,b=parts(a),parts(b);if not a or not b then return false end
 for i=1,3 do if a[i]~=b[i]then return a[i]>b[i]end end;return false
end
function M.validate(data,source)
 if type(data)~='table'or data.schema~=1 or data.channel~='normal'or type(data.version)~='string'or not data.version:match('^%d+%.%d+%.%d+$')or type(data.version_number)~='number'or data.version_number%1~=0 or data.version_number<=source.number or not M.newer(data.version,source.version)then return nil,'Versao atual ou manifesto invalido'end
 if type(data.files)~='table'or #data.files==0 or #data.files>30 then return nil,'Lista de arquivos invalida'end
 local seen,total={},0
 for _,f in ipairs(data.files)do
  if type(f)~='table'or not M.paths[f.path]or seen[f.path]or type(f.sha256)~='string'or #f.sha256~=64 or not f.sha256:match('^%x+$')or type(f.size)~='number'or f.size%1~=0 or f.size<1 or f.size>2097152 then return nil,'Arquivo de atualizacao invalido'end
  local asset=f.path:gsub('/','__')
  if f.url~=source.releasePrefix..'v'..data.version..'/'..asset then return nil,'Origem de atualizacao invalida'end
  total=total+f.size;seen[f.path]=true
 end
 if total>12582912 or not seen['AdminGT.lua']or not seen['lib/BulletTrack/github_source.lua']then return nil,'Atualizacao incompleta'end
 return data
end
return M
