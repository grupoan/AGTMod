-- Exercise actual observation callbacks and shortcuts without the game.
local f=assert(io.open('mod/AdminGT/core.lua','rb'));local src=f:read('*a'):gsub('\r\n','\n');f:close()
local block=assert(src:match('(local function selectObservedPlayer.-)\n%-%- O 9 fica'))
local callbacks=assert(src:match('(function var_0_2.onSendCommand.-)\nfunction var_0_2.onPlayerQuit'))
local checks=0;local function check(v,m)checks=checks+1;assert(v,m)end
local tick=1000;local inRpc=false;local sent,chats={},{}
local players={[21]='Jogador21',[22]='Jogador22'}
local noop=function()end
local env=setmetatable({var_0_2={},var_0_5={Other={}},modules={Obs=false},modEnabled=true,spectatorConfirmed=false,
 pendingTargets={},adminTeam={epoch=0},
 noReloadHistory={beginObservation=noop,leaveObservation=noop},obsBridge={observe=noop,stop=noop},
 weaponMonitor={setTarget=noop},sprintMonitor={setTarget=noop,reset=noop},
 clearTrackedBullets=noop,removeQueuedReport=noop,saveAction=noop,
 cleanPlayerText=function(v)return tostring(v or'')end,
 safePlayerValue=function(fn,id,fallback)local ok,v=pcall(fn,id);if ok and v~=nil then return v end;return fallback end,
 sampIsPlayerConnected=function(id)assert(not inRpc,'No native game lookup in an RPC');return players[id]~=nil end,
 sampGetPlayerNickname=function(id)assert(not inRpc,'No native game lookup in an RPC');return players[id]end,
 sampGetPlayerPing=function()assert(not inRpc);return 1500 end,sampGetPlayerScore=function()assert(not inRpc);return 100 end,
 sampAddChatMessage=function(s)chats[#chats+1]=s end,sampSendChat=function(s)assert(not inRpc);sent[#sent+1]=s;return true end,
 saveObservation=function()assert(not inRpc)end,getGameTimer=function()return tick end,print=noop,
 },{__index=_G})
local chunk=assert(loadstring(block..'\n'..callbacks..'\nreturn {stage=stageObservedPlayer,process=processObservedProfile,valid=validObservedTarget,send=sendObservedAction,clear=clearObservedPlayer,refresh=refreshObservedPlayer}'))
setfenv(chunk,env);local api=chunk()
local function rpc(fn,...)
 inRpc=true;local ok,err=pcall(fn,...);inRpc=false;assert(ok,err)
end
local function command(s)rpc(env.var_0_2.onSendCommand,s)end
command('/olhar 21');api.process()
check(not api.valid()and not env.spectatorConfirmed,'A requested target needs an explicit server confirmation')
tick=tick+20000;api.process();api.send('tapa')
check(#sent==0 and not api.valid(),'Slow connection never confirms a target just because time elapsed')
check(chats[#chats]:find('confirmacao do servidor',1,true),'Pending action explains that the server response is still missing')
rpc(env.var_0_2.onSpectatePlayer,21,1);api.process()
check(api.valid()and api.valid().id==21 and api.valid().ping==1500,'Delayed RPC confirms and loads the intended player off the network callback')
api.send('tapa');check(sent[#sent]=='/tapa 21','Shortcut works after server confirmation')
command('/olhar 21')
check(env.spectatorConfirmed and env.observedPlayer.detailsLoaded and api.valid(),'Repeating the same confirmed target keeps its usable profile before another RPC')
for i=1,5 do tick=tick+20000;command('/olhar 21');api.process()end
check(api.valid()and api.valid().id==21,'Repeated same-target requests remain usable even if the server never sends another RPC')
api.send('slap');check(sent[#sent]=='/slap 21','Same-target reread cannot lock administrative shortcuts')
api.stage(21,{nickname='Jogador21',reason='Novo RPT',reporter='Admin'},true,false)
check(api.valid()and api.valid().reason=='Novo RPT','New RPT information for the current confirmed player is preserved')
api.process()
local count=#sent;command('/olhar 22');api.send('tapa')
check(not api.valid()and not env.spectatorConfirmed and#sent==count,'Switching target invalidates the previous confirmation and sends no punishment')
tick=tick+45000;api.process();check(not api.valid(),'An unconfirmed new target stays blocked through a long delay')
rpc(env.var_0_2.onSpectatePlayer,22,1);api.process()
check(api.valid()and api.valid().id==22,'The new target becomes usable after its own confirmation')
check(#sent==count,'An action pressed while pending is never replayed automatically later')
command('/olhar 22');rpc(env.var_0_2.onTogglePlayerSpectating,false)
check(not api.valid()and env.watchedPlayerId==nil,'Server exit clears retained confirmation')
command('/olhar 22');api.process();check(not api.valid(),'A previous observation cannot confirm a new session after exiting')
rpc(env.var_0_2.onSpectateVehicle,123,1);api.process()
check(api.valid()and api.valid().id==22,'Vehicle spectating retains the existing player confirmation path')
players[22]='OutroJogador'
api.stage(22,{nickname='OutroJogador'},true,false)
check(not env.spectatorConfirmed and not api.valid()and env.observedSince==nil,'A different nickname reusing the same ID cannot inherit confirmation or elapsed time')
rpc(env.var_0_2.onSpectatePlayer,22,1);api.process();players[22]=nil
check(not api.valid()and env.watchedPlayerId==nil,'Disconnect invalidates the cached player before an action')
return 'observation_confirmation: '..checks..' checks'
