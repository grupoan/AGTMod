local f=assert(io.open('mod/AdminGT/core.lua','rb'));local src=f:read('*a'):gsub('\r\n','\n');f:close()
local code=assert(src:match('(function adminTeam.take.-)\nadminTeam.api='))
local checks=0;local function check(v,m)checks=checks+1;assert(v,m)end
local callback,queued
local api={ready=true,acquire=function(_,_,_,cb)callback=cb;return'operation'end,queue=function(_,op,data)queued={op=op,data=data}end}
local env=setmetatable({adminTeam={epoch=1,api=api},pendingTargets={},reportQueue={},isSampAvailable=function()return true end},{__index=_G})
local chunk=assert(loadstring(code));setfenv(chunk,env);chunk()
local r={id=10,info={nickname='[JGT]Player'},manual=true}
check(not env.adminTeam.take(r)and api.waiting and#env.pendingTargets==0,'The game cannot observe before the API confirms ownership')
callback({ok=true});check(r.claimConfirmed and env.pendingTargets[1]==r and not api.waiting,'Successful acquisition schedules the original report')
env.pendingTargets={};r={id=10,info={nickname='[JGT]Player'},manual=true};env.adminTeam.take(r)
env.adminTeam.epoch=env.adminTeam.epoch+1;callback({ok=true})
check(#env.pendingTargets==0 and queued.op=='claim_release','Changing target or mode while waiting releases late acquisition without observing')
env.adminTeam.take(r);env.adminTeam.epoch=env.adminTeam.epoch+1;callback({ok=false,code='disconnected'})
check(#env.pendingTargets==0,'A canceled report cannot return through manual offline fallback')
r.queueEntry={id=10};env.adminTeam.take(r);callback({ok=false,code='claim_taken'})
check(env.reportQueue[1]==r.queueEntry and#env.pendingTargets==0,'Conflict preserves report in backlog without sending an observe command')
env.adminTeam.take(r);callback({ok=false,code='timeout'})
check(env.pendingTargets[1]==r and r.uncoordinated,'Manual selection retains explicit local fallback if the API cannot confirm')
return 'team_reports: '..checks..' checks'
