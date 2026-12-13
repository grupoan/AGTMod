package.path='mod/?.lua;'..package.path
local Agenda=require'lib.BulletTrack.cf_agenda'
local f=assert(io.open('mod/AdminGT/core.lua','rb'));local src=f:read('*a'):gsub('\r\n','\n');f:close()
local hook=assert(src:match('(function adminTeam.bindReferee.-)\nfunction adminTeam.take'))
local checks=0;local function check(v,m)checks=checks+1;assert(v,m)end
local uptime,game=70000000,3000
local sent,queued,notices={},{},{}
local r=Agenda.newReferee{ui={ImBool=function(v)return{v=v}end},root='isolated',initialRows={},mkdir=function()end,read=function()end,
 store=function()return true end,append=function()return true end,canUse=function()return true end,
 send=function(c)sent[#sent+1]=c;return true end,clock=function()return game end,now=function()return 1797000000 end,message=function(m)notices[#notices+1]=m end}
r:init();r.state.teamA='TOMA';r.state.teamB='TOCV';r.state.match='current';r.state.city='ls'
local api={ready=true,status='Aguarde as operacoes pendentes.'}
function api:queue(op,fields,callback)
 if self.full then return false end
 queued[#queued+1]={op=op,fields=fields,callback=callback};return string.format('%032x',#queued)
end
local online={lastSuccess=uptime-100,now=function()return uptime end}
local utf=setmetatable({decode=function(_,s)return s end},{__call=function(_,s)return s end})
local env=setmetatable({adminTeam={api=api,share=function(s)return s end,hydrate=function()end},adminOnline=online,
 referee=r,modules={OnlineAdmins=true},getGameTimer=function()return game end,u8=utf},{__index=_G})
local chunk=assert(loadstring(hook));setfenv(chunk,env);chunk();env.adminTeam.bindReferee()
check(r:commit('GOL','/asaycbf GOL',{scoreA=1}),'Recent API response is accepted despite unrelated GTA and Windows clocks')
check(#queued==1 and#sent==0 and r:busy(),'Only queues API approval before any native command')
queued[1].callback({ok=true,revision=1})
check(#sent==1 and r.state.scoreA==1 and queued[2].op=='cbf_ack','Approved action executes once and acknowledges its revision')
game=game+1000;uptime=uptime+21000;local previous=#notices
check(not r:commit('GOL','/asaycbf GOL 2',{scoreA=2}),'A genuinely stale API response still blocks changes')
check(#sent==1 and r.state.scoreA==1 and online.nextAt==0,'Stale connection preserves score and requests fresh synchronization')
check(#notices==previous+1 and r.status:find('Aguardando atualizar a API',1,true),'Specific failure is shown once without generic message replacing it')
online.lastSuccess=4294967200;uptime=40
check(r:commit('GOL','/asaycbf GOL 2',{scoreA=2}),'Windows tick rollover is handled by elapsed arithmetic')
queued[#queued].callback({ok=false,code='cbf_conflict'})
env.modules.OnlineAdmins=false
check(not r:commit('GOL','/asaycbf GOL 2',{scoreA=2})and r.status:find('Ative Admins online',1,true),'Disabled team module gets its own actionable reason')
env.modules.OnlineAdmins=true;api.ready=false
check(not r:commit('GOL','/asaycbf GOL 2',{scoreA=2})and r.status:find('/agt admins',1,true),'Unready API is distinguished from an exception')
api.ready=true;online.lastSuccess=uptime;api.full=true
check(not r:commit('GOL','/asaycbf GOL 2',{scoreA=2})and r.status==api.status,'A full API queue preserves its original reason')
local pending
r.sharedCommit=function(_,_,_,_,done)pending=done;error('simulated preparation error')end
check(not r:commit('GOL','/asaycbf GOL 2',{scoreA=2})and not r:busy(),'Unexpected exception unlocks the form without executing the command')
pending({ok=true,revision=2});check(#sent==1,'An abandoned preparation cannot execute a command through a late callback')
-- Incoming RPT timestamps must use the same clock as presence and CBF.
local callback=assert(src:match('(function var_0_2.onServerMessage.-)\nfunction var_0_2.onSendCommand'))
local info={nickname='Jogador21',reason='Luta',reporter='Admin'};local received
env.var_0_2={};env.modEnabled=true;env.modules={};env.adminMentions={receive=function()end,localNick=function()return''end}
env.reportedPlayerId=function()return 21,info end;env.rptAffiliation={blocked=function()return false end}
env.rptFilter={color=function(c)return c end,accept=function()return true end}
env.hudUI={record=function()end,settings={Mode='admin'}};env.queueReport=function(_,i)received=i end
chunk=assert(loadstring(callback));setfenv(chunk,env);chunk();env.var_0_2.onServerMessage(-1,'report')
check(received and received.receivedTick==uptime and received.receivedTick~=game,'Core report callback uses presence uptime rather than the GTA timer')
return 'cbf_clock: '..checks..' checks'
