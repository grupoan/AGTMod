local f=assert(io.open('mod/AdminGT/core.lua','rb'));local src=f:read('*a'):gsub('\r\n','\n');f:close()
local capture=assert(src:match('(function adminTeam.copy.-)\nfunction adminTeam.share'))
local checks=0;local function check(v,m)checks=checks+1;assert(v,m)end
local saves,reloads=0,0
local modules={Hud=true,Voice=true,AutoOlhar=true};local keys={tapa='49,97',private='107,0'}
local preferences={Modules=modules,Keybinds=keys,HudSettings={Scale=100,X=80,Y=20,Discreet=true,Mode='admin'},TeamIdentity={Key='private'},Forum={Password='private'}}
local agenda={settings={compactX=40,compactY=10,expandedX=50,expandedY=20}}
agenda.saveSettings=function(_,v)for k,n in pairs(v)do agenda.settings[k]=n end;return true end
local env=setmetatable({adminTeam={publicKeys={tapa=true}},var_0_5=preferences,modules=modules,keybinds={values=keys},
 moduleOptions={{'Hud'},{'Voice'},{'AutoOlhar'}},hudUI={settings=preferences.HudSettings},agenda=agenda,updater={canReload=function()return true end},
 SaveToINI=function()saves=saves+1;return true end,lua_thread={create=function(fn)fn()end},wait=function()end,thisScript=function()return{reload=function()reloads=reloads+1 end}end,
 },{__index=_G})
local chunk=assert(loadstring(capture));setfenv(chunk,env);chunk()
local t=env.adminTeam;local snapshot=t.capture()
check(snapshot.modules.AutoOlhar==nil and snapshot.keys.private==nil,'Private extension and its keys never enter a cloud profile')
check(snapshot.TeamIdentity==nil and snapshot.Forum==nil and snapshot.Token==nil,'Cloud capture never includes identity, forum or credentials')
local selected=t.capture();selected.hud.Scale=120;selected.modules.Voice=false;selected.keys.tapa='50,98'
check(t.apply(selected)and preferences.HudSettings.Scale==120 and preferences.Modules.Voice==false and reloads==1,'Valid public preferences restore and request reload')
check(preferences.Modules.AutoOlhar and preferences.Keybinds.private=='107,0'and preferences.TeamIdentity.Key=='private','Restore preserves private local state')
local count=saves
selected.modules.AutoOlhar=false;check(not t.apply(selected)and saves==count,'Cloud payload cannot change private AutoOlhar')
selected.modules.AutoOlhar=nil;selected.credentials={secret='x'};check(not t.apply(selected),'Unknown credential fields are rejected')
selected.credentials=nil;selected.keys.private='49,97';check(not t.apply(selected),'Private shortcuts cannot be injected')
selected.keys.private=nil;selected.hud.X=101;check(not t.apply(selected),'Off-screen cloud positions are rejected')
selected.hud.X=50;env.updater.canReload=function()return false end;check(not t.apply(selected)and saves==count,'Profile cannot interrupt active game operations')
env.updater.canReload=function()return true end;env.SaveToINI=function()return false end
local old=preferences.HudSettings
check(not t.apply(selected)and preferences.HudSettings==old and reloads==1,'Failed persistence rolls back preferences without reloading')
return 'team_profiles: '..checks..' checks'
