package.path='mod/?.lua;'..package.path
local Agenda=require'lib.BulletTrack.cf_agenda'
local checks=0;local function check(v,m)checks=checks+1;assert(v,m)end
local function copy(t)local o={};for k,v in pairs(t)do o[k]=v end;return o end
local function create()
 local e={sent={},saved={},clock=1000,allowed=true}
 local r=Agenda.newReferee({ui={ImBool=function(v)return{v=v}end},root='isolated',initialRows={},mkdir=function()end,read=function()end,
  store=function(_,s)e.saved=copy(s);return not e.failSave end,append=function()return not e.failLog end,
  canUse=function()return e.allowed end,send=function(c)if e.failSend then return false end;e.sent[#e.sent+1]=c;return true end,
  clock=function()return e.clock end,now=function()return 1797000000 end,message=function(m)e.message=m end})
 r:init();r.state.teamA='TOMA';r.state.teamB='TOCV';r.state.match='shared';r.state.city='ls'
 r.sharedCommit=function(kind,command,candidate,detail,done)e.pending={kind=kind,command=command,candidate=candidate,done=done};return true end
 r.sharedResult=function(ok)e.dispatchSucceeded=ok end
 return r,e
end
local a,ae=create();local b,be=create()
check(a:commit('GOL','/asaycbf GOL Jogador - TOMA. PLACAR TOMA [1]X[0] TOCV',{scoreA=1},'ID=10 | Nick=Jogador | Time=a'),'Shared action queued')
check(#ae.sent==0 and a.state.scoreA==0 and a:busy(),'No command or local score changes before API approval')
check(not a:request('yellow'),'A second action cannot run during pending approval')
ae.pending.done({ok=true,revision=1})
check(#ae.sent==1 and a.state.scoreA==1 and a.sharedRevision==1 and ae.dispatchSucceeded,'Approved action runs once and adopts API revision')
ae.pending.done({ok=true,revision=1});check(#ae.sent==1,'Duplicate API response cannot resend the command')
be.pending=nil
check(b:commit('GOL','/asaycbf GOL Outro - TOCV. PLACAR TOMA [0]X[1] TOCV',{scoreB=1}),'Second CBF prepares its own stale action')
be.pending.done({ok=false,code='cbf_conflict'})
check(#be.sent==0 and b.state.scoreB==0 and not b:busy(),'Revision conflict prevents lost updates and duplicate announcements')
local r,e=create();e.failSend=true;r:commit('GOL','/asaycbf test',{scoreA=1});e.pending.done({ok=true,revision=1})
check(e.dispatchSucceeded==false and r.state.scoreA==0,'Failed local dispatch requests API compensation')
r,e=create();e.failLog=true;r:commit('GOL','/asaycbf test',{scoreA=1});e.pending.done({ok=true,revision=1})
check(#e.sent==0 and e.dispatchSucceeded==false,'Unavailable log prevents command and requests compensation')
r,e=create();r:commit('GOL','/asaycbf test',{scoreA=1});e.allowed=false;e.pending.done({ok=true,revision=1})
check(#e.sent==0 and e.dispatchSucceeded==false,'Changing mode or losing connection before approval cannot execute a command')
-- A peer receives only public state. It never inherits expulsion/summary queues.
local f=assert(io.open('mod/AdminGT/core.lua','rb'));local src=f:read('*a'):gsub('\r\n','\n');f:close()
local block=assert(src:match('(function adminTeam.share.-)\nfunction adminTeam.bindReferee'))
local remote={city='ls',revision=2,author='OutroAdmin',state={city='ls',match='another',teamA='TOMA',teamB='TOCV',scoreA=2,scoreB=1,finished='0',sequence=4,yellow_706c61796572=2}}
local peer={ready=true,state={city='ls',match='old',expulsion1='/spawn 10 jogador expulso',summaryPending='1',stat_a_6f6c64='1,0,0,0,0'},summaryQueue={'command'}}
peer.busy=function()return false end;peer._save=function()return true end;peer._record=function()end
local utf=setmetatable({decode=function(_,s)return s end},{__call=function(_,s)return s end})
local env=setmetatable({adminTeam={api={ready=true,match=function()return remote end}},referee=peer,u8=utf},{__index=_G})
local chunk=assert(loadstring(block));setfenv(chunk,env);chunk()
local shared=env.adminTeam.share({city='ls',match='game',teamA='TOMA',expulsion1='/spawn 10 jogador expulso',summaryPending='1',pending='secret',yellow_706c61796572=2})
check(shared.expulsion1==nil and shared.summaryPending==nil and shared.pending==nil and shared.yellow_706c61796572==2,'Only public score/card fields leave the originating client')
env.adminTeam.hydrate()
check(peer.state.scoreA==2 and peer.state.scoreB==1 and peer.sharedRevision==2,'Peer hydrates the canonical score and revision')
check(peer.state.expulsion1=='' and peer.summaryQueue==nil and peer.state.summaryPending=='0','Peer never inherits executable punishment or summary queues')
check(peer.state.stat_a_6f6c64==nil and peer.state.yellow_706c61796572==2,'Changing matches clears previous player statistics')
return 'cbf_shared: '..checks..' checks'
