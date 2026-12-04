local M={protocol=1}
-- Keep the 2.x path list intact for the transition package.
local names={'AdminGT.lua','cf_monitor','cf_panel','curl_job','event_prints','f11_gesture','grade_cf','ip_lookup','noreload_history','obs_bridge','obs_codec','print_share','r2_prints','sprint_monitor','voice_device','voice_message','weapon_monitor','forum_direct','forum_html','github_source','github_io','cf_schedule','cf_agenda','update_policy','mod_update','update_installer'}
M.paths={};M.versionPaths={['core.lua']=true}
for _,name in ipairs(names)do
 local path=name=='AdminGT.lua'and name or('lib/BulletTrack/'..name..'.lua')
 M.paths[path]=true;if path~='AdminGT.lua'then M.versionPaths[path]=true end
end
function M.version(s)return type(s)=='string'and #s<=32 and s:match('^%d+%.%d+%.%d+$')~=nil end
function M.newer(a,b)
 local function parts(s)local x,y,z=tostring(s):match('^(%d+)%.(%d+)%.(%d+)$');return x and{tonumber(x),tonumber(y),tonumber(z)}end
 a,b=parts(a),parts(b);if not a or not b then return false end
 for i=1,3 do if a[i]~=b[i]then return a[i]>b[i]end end;return false
end
function M.validate(data,source,installed)
 if type(data)~='table'or data.schema~=2 or data.loader_protocol~=M.protocol or data.channel~='normal'or not M.version(data.version)
 or type(data.version_number)~='number'or data.version_number%1~=0 or data.version_number<1 then return nil,'Manifesto Lua invalido'end
 if not installed and (data.version_number<=source.number or not M.newer(data.version,source.version))then return nil,'Sem versao mais recente'end
 if type(data.files)~='table'or #data.files~=26 then return nil,'Versao incompleta'end
 local seen,total={},0
 for _,f in ipairs(data.files)do
  if type(f)~='table'or not M.versionPaths[f.path]or seen[f.path]or type(f.sha256)~='string'or not f.sha256:match('^%x+$')or #f.sha256~=64
  or type(f.size)~='number'or f.size%1~=0 or f.size<1 or f.size>2097152 then return nil,'Arquivo invalido'end
  if f.url~=source.releasePrefix..'v'..data.version..'/lua__'..f.path:gsub('/','__')then return nil,'Origem invalida'end
  total=total+f.size;seen[f.path]=true
 end
 if total>12582912 then return nil,'Versao muito grande'end
 for path in pairs(M.versionPaths)do if not seen[path]then return nil,'Arquivo ausente'end end
 return data
end
return M
