package.path='mod/?.lua;'..package.path
local tick=10000
package.preload['lib.BulletTrack.obs_codec']=function()return{tick=function()return tick end,elapsed=function(a,b)return(a-b)%4294967296 end}end
package.preload['lib.BulletTrack.r2_prints']=function()return{}end
package.preload['lib.BulletTrack.curl_job']=function()return{}end
package.preload['lib.BulletTrack.voice_device']=function()return{maxBytes=882000,maxSeconds=20,rate=22050}end
local M=require'lib.BulletTrack.voice_message'
local checks=0;local function check(v,m)checks=checks+1;assert(v,m)end
local serial=0;local own='[TOMA]Player'
local p=M.newPresence{now=function()return tick end,wall=function()return tick/1000 end,id=function()serial=serial+1;return string.format('%032x',serial)end,encode=function(s)return'encoded:'..s end}
p.session=string.rep('a',32);p.lastSuccess=tick;p.serverTime=100000
local team=M.attachTeam(p,{identity=function()return string.rep('b',64)end,allowed=function(nick)return nick~=own end})
check(not team:queue('notice_post',{}),'Unconfirmed team session cannot enqueue mutations')
team:onSync({schema=1,results={},claims={{nickname=own},{nickname='[JGT]Player',owner='Admin',status='claimed',leaseUntil=110000,mine=false}},help={{id='h',nickname=own,status='open'}},notices={},profiles={},matches={}},{teamGeneration=0})
check(team.ready and#team.data.claims==1 and#team.data.help==0,'API and cached own-clan targets stay hidden')
check(team:unavailable({nickname='[JGT]Player',receivedTick=tick}),'Another admin lease prevents report selection')
tick=tick+11000;check(not team:unavailable({nickname='[JGT]Player'}),'Expired lease permits report selection')
local callbacks=0;local request=team:acquire(25,{nickname='[JGT]Player',reason='Suspeita',receivedTick=tick},function(r)callbacks=callbacks+1;check(r.ok,'Callback receives server result')end)
local body=team:request();check(body.actions[1].requestId==request and body.actions[1].reason=='encoded:Suspeita','Action carries stable retry ID and encodes game reason exactly once')
check(not body.ownerKey and not body.token and not body.credentials,'Action payload excludes transport credentials')
local result={schema=1,results={{requestId=request,ok=true}},notices={},help={},claims={}}
team:onSync(result,{teamGeneration=0});team:onSync(result,{teamGeneration=0})
check(callbacks==1 and#team.actions==0,'Duplicate server responses cannot execute the callback twice')
team:toast('help','hidden',own);team:toast('notice','visible')
check(team:hasToast()and team.toastItem.text=='visible','Queued own-clan toast is filtered before its first rendered frame')
team:queue('notice_post',{title='Aviso',body='texto'},function(r)callbacks=callbacks+1;check(r.code=='timeout','Timeout is explicit and cannot imply success')end)
tick=tick+60001;team:tick();check(#team.actions==0,'Unconfirmed requests leave retry queue after a bounded time')
local generation=team.generation
team:queue('notice_post',{title='Aviso',body='texto'},function(r)check(r.code=='disconnected','Disconnect terminates pending callbacks')end)
team:reset();team:onSync(result,{teamGeneration=generation})
check(not team.ready and#team.data.claims==0,'Responses from the previous identity or connection cannot populate the new session')
team:onSync({schema=1,results={},notices={{id='accent',title='Ação',body='Revisão',author='Admin',read=false,mine=false}},help={},claims={}},{teamGeneration=team.generation})
check(team.toasts[1].text=='Admin: Ação','API UTF-8 strings are not encoded a second time')
team.data.claims={{nickname='[JGT]Player',status='closed',closedAt=p.serverTime}}
check(team:closed({nickname='[JGT]Player',receivedTick=p.lastSuccess}),'Completing a report hides older copies')
check(not team:closed({nickname='[JGT]Player',receivedTick=p.lastSuccess+1}),'A genuinely newer report is still eligible')
return 'team_client: '..checks..' checks'
