package.path='mod/?.lua;'..package.path
local Agenda=require 'lib.BulletTrack.cf_agenda'
local checks=0
local function check(value,message)checks=checks+1;assert(value,message)end
local function copy(value)local result={};for key,item in pairs(value or{})do result[key]=item end;return result end
local function create(shared)
 local env=shared or{clock=0,players={[10]='Jogador_10',[11]='Jogador_11'},sent={},records={},allowed=true}
 local r=Agenda.newReferee({ui={ImBool=function(v)return {v=v}end},root='QA-CBF',history={},
  read=function()return env.snapshot and copy(env.snapshot)end,mkdir=function()end,
  store=function(_,state)if env.failStore then return false end;env.snapshot=copy(state);return true end,
  append=function(_,row)if env.failLog then return false end;env.records[#env.records+1]=copy(row);return true end,
  send=function(command)
   if env.failSend then return false end
   check(env.records[#env.records].stage=='PREPARADO','Every outgoing command must have a prior log entry')
   env.sent[#env.sent+1]=command
  end,
  lookup=function(id)return env.players[id]end,clock=function()return env.clock end,now=function()return 1796900000 end,
  canUse=function()return env.allowed end,
  dialogId=function()return env.dialog end,
  showDialog=function(caption,text,style)env.dialog=23818;env.shown={caption=caption,text=text,style=style}end,
  pollDialog=function()
   if not env.reply then return false end
   local reply=env.reply;env.reply=nil;env.dialog=nil
   return true,reply.button,reply.list,reply.input
  end,
  message=function(text)env.message=text end})
 check(r:init(),'Referee initializes with injected local storage')
 return r,env
end
local function reply(r,env,input,list,button)
 env.reply={button=button or 1,list=list or 0,input=input or''};r:update()
end
local function begin(r,env,action)
 env.clock=env.clock+1000;check(r:request(action),'Request '..action..' accepted');r:update()
end
local function teams(r,env,a,b)
 begin(r,env,'teams');reply(r,env,a or'TOR');reply(r,env,b or'JGT');reply(r,env)
end
local function card(r,env,kind,id,side)
 begin(r,env,kind)
 if kind~='warning'then reply(r,env,'',side or 0)end
 reply(r,env,tostring(id));reply(r,env)
end
local function drain(r,env)env.clock=env.clock+800;r:update();env.clock=env.clock+800;r:update()end
local r,env=create()
teams(r,env,'TORCIDA A REAL','TORCIDA B REAL')
check(r.state.teamA=='TORCIDA A REAL'and r.state.teamB=='TORCIDA B REAL','Referee defines actual team names')
check(#env.sent==0 and r.state.scoreA==0 and r.state.scoreB==0,'Setting teams is local and starts at zero')
begin(r,env,'city');reply(r,env,'',1)
begin(r,env,'ball_here');check(env.sent[#env.sent]=='/bola sf aqui','Selected stadium is used in bola aqui')
begin(r,env,'ball_middle');check(env.sent[#env.sent]=='/bola sf meio','Ball midpoint uses the selected stadium')
begin(r,env,'pi_a');check(env.sent[#env.sent]=='/cb PI TORCIDA A REAL','PI A substitutes the actual name')
begin(r,env,'pi_b');check(env.sent[#env.sent]=='/cb PI TORCIDA B REAL','PI B substitutes the actual name')
begin(r,env,'goal_a');reply(r,env,'10')
local count=#env.sent
check(r.dialog.stage=='confirmPlayer'and #env.sent==count,'Player actions wait for confirmation')
reply(r,env)
check(r.state.scoreA==1 and r.state.scoreB==0,'A goal increments the chosen side exactly once')
check(env.sent[#env.sent]=='/asaycbf GOL Jogador_10 - TORCIDA A REAL. PLACAR TORCIDA A REAL [1]X[0] TORCIDA B REAL','Goal announcement includes both actual team names')
begin(r,env,'goal_b');reply(r,env,'11');reply(r,env)
check(r.state.scoreB==1,'Goal B increments the other side')
count=#env.sent;begin(r,env,'score');reply(r,env,'3 2')
check(r.state.scoreA==3 and r.state.scoreB==2 and #env.sent==count,'Manual correction does not announce a new goal')
card(r,env,'yellow',10,0)
check(env.sent[#env.sent]=='/cb CARTAO AMARELO Jogador_10 - TORCIDA A REAL','First yellow uses resolved nickname and chosen team')
count=#env.sent;drain(r,env);check(#env.sent==count,'First yellow never spawns or announces expulsion')
local restored;restored,env=create(env);r=restored
card(r,env,'yellow',10,0)
check(env.sent[#env.sent]=='/cb CARTAO AMARELO Jogador_10 - TORCIDA A REAL','Second yellow is still recorded as yellow')
check(r.state.expulsion1~=''and r.state.expulsion2=='/spawn 10 jogador expulso','Second yellow schedules expulsion across a reload')
count=#env.sent;env.clock=env.clock+799;r:update();check(#env.sent==count,'Follow-up commands are rate limited')
env.clock=env.clock+1;r:update()
check(env.sent[#env.sent]:find('2 CARTOES AMARELOS',1,true)~=nil,'Second yellow announces expulsion')
env.clock=env.clock+800;r:update()
check(env.sent[#env.sent]=='/spawn 10 jogador expulso','Expulsion spawns the exact resolved ID')
count=#env.sent;drain(r,env);check(#env.sent==count,'Completed expulsion is never repeated')
card(r,env,'red',11,1);drain(r,env)
check(env.sent[#env.sent]=='/spawn 11 jogador expulso','Direct red also removes the player')
check(env.sent[#env.sent-1]:find('CARTAO VERMELHO',1,true)~=nil,'Direct red announces the red-card reason')
count=#env.sent;card(r,env,'red',10,0)
check(#env.sent==count,'An already expelled player is not expelled again')
card(r,env,'warning',11)
check(env.sent[#env.sent]=='/cb ADVERTENCIA Jogador_11','Warning sends only the requested warning command')
count=#env.sent;drain(r,env);check(#env.sent==count,'Warning never creates an expulsion')
teams(r,env,'NOVO A','NOVO B');card(r,env,'yellow',10,0)
count=#env.sent;drain(r,env);check(#env.sent==count,'Starting a new match resets previous yellow cards')
begin(r,env,'goal_a');reply(r,env,'10');env.players[10]='Replacement';count=#env.sent;reply(r,env)
check(#env.sent==count,'ID ownership is checked again before sending')
env.players[10]='Jogador_10';begin(r,env,'goal_a');reply(r,env,'10');count=#env.sent;reply(r,env,'',0,0)
check(#env.sent==count,'Canceling confirmation sends nothing')
begin(r,env,'yellow');reply(r,env,'',0);reply(r,env,'10\n/spawn 1')
check(not r:busy()and #env.sent==count,'Malformed ID cannot inject a command')
begin(r,env,'teams');reply(r,env,'/spawn 1')
check(r.state.teamA=='NOVO A','Team names cannot inject commands')
local before=r.state.scoreA;env.failSend=true
begin(r,env,'goal_a');reply(r,env,'10');reply(r,env)
check(r.state.scoreA==before,'Local send failure rolls back the score')
env.failSend=false;env.failLog=true;count=#env.sent
begin(r,env,'goal_a');reply(r,env,'10');reply(r,env)
check(#env.sent==count and r.state.scoreA==before,'An unavailable log blocks outgoing actions')
env.failLog=false;env.failStore=true
begin(r,env,'goal_a');reply(r,env,'10');reply(r,env)
check(#env.sent==count and r.state.scoreA==before,'An unavailable state file blocks outgoing actions')
env.failStore=false
begin(r,env,'red');env.dialog=700;r:update()
check(not r:busy()and #env.sent==count,'A server dialog cancels the pending CBF flow')
env.dialog=nil;begin(r,env,'red');env.clock=env.clock+90001;r:update()
check(not r:busy(),'Dialog timeout cancels the flow')
teams(r,env,'TOR','JGT');card(r,env,'red',10,0)
count=#env.sent;r,env=create(env);env.clock=env.clock+2000;r:update()
check(r.queueHeld and #env.sent==count,'A restarted client does not repeat a pending expulsion automatically')
begin(r,env,'resume');reply(r,env);drain(r,env)
check(#env.sent==count+2 and env.sent[#env.sent]=='/spawn 10 jogador expulso','An explicitly resumed queue sends only the remaining commands')
teams(r,env,'TOR','JGT');card(r,env,'red',10,0);count=#env.sent
env.players[10]='AnotherNick';drain(r,env)
check(#env.sent==count and r.state.expulsion1=='','A reused ID cancels expulsion instead of spawning the new player')
env.players[10]='Jogador_10';teams(r,env,'TOR','JGT');card(r,env,'red',10,0);count=#env.sent
env.allowed=false;drain(r,env);env.allowed=true;drain(r,env)
check(#env.sent==count and r.queueHeld,'Leaving CBF pauses the queue without future automatic punishment')
begin(r,env,'dropPending');reply(r,env)
check(r.state.expulsion1=='','Explicit cancel clears the pending command queue')
teams(r,env,'TOR','JGT');card(r,env,'red',10,0);count=#env.sent
env.failSend=true;env.clock=env.clock+800;r:update()
check(r.queueHeld and #env.sent==count,'A failed expulsion command pauses instead of repeating punishment')
env.failSend=false;drain(r,env)
check(#env.sent==count,'A recovered connection does not silently resend a paused punishment')
begin(r,env,'resume');reply(r,env);drain(r,env)
check(#env.sent==count+2,'Resume sends only the unsent follow-up commands')
local empty,emptyEnv=create()
card(empty,emptyEnv,'warning',10)
check(emptyEnv.sent[1]=='/cb ADVERTENCIA Jogador_10','A warning needs only an ID, even before team setup')
teams(r,env,'TOR','JGT');begin(r,env,'score');reply(r,env,'2 1');card(r,env,'yellow',10,0)
local cardSnapshot={};for key,value in pairs(r.state)do if key:match('^yellow_')then cardSnapshot[key]=value end end
count=#env.sent;begin(r,env,'finish')
check(r.dialog.stage=='finish'and #env.sent==count,'Ending waits for explicit confirmation')
reply(r,env,'',0,0)
check(r:active()and #env.sent==count,'Cancel keeps the current match running')
begin(r,env,'finish');env.failSend=true;reply(r,env)
check(r:active()and #env.sent==count,'A failed final announcement does not mark the match finished')
env.failSend=false;begin(r,env,'finish');reply(r,env)
check(r.state.finished=='1'and not r:active(),'Confirming ends the local match')
check(env.sent[#env.sent]=='/asaycbf FIM DE JOGO. PLACAR TOR [2]X[1] JGT','Ending announces both names and final score')
check(r.state.scoreA==2 and r.state.scoreB==1 and r.state.endedAt~='','Final result and timestamp are preserved')
for key,value in pairs(cardSnapshot)do check(r.state[key]==value,'Ending preserves card history')end
count=#env.sent
for _,action in ipairs{'finish','goal_a','goal_b','yellow','red','warning','score','pi_a','pi_b'}do
 check(not r:request(action),'Finished match rejects '..action)
end
check(#env.sent==count,'Finished match cannot produce another match command')
r,env=create(env)
check(r.state.finished=='1'and not r:active(),'Finished status survives reloading')
check(not r:commit('GOL','/asaycbf invalid',{scoreA=3}),'Direct late actions also respect the finished state')
check(r.state.scoreA==2 and #env.sent==count,'A late action cannot change the final result')
teams(r,env,'NOVO A','NOVO B')
check(r:active()and r.state.finished=='0'and r.state.scoreA==0 and r.state.scoreB==0,'Defining new teams starts a fresh match')
for key in pairs(r.state)do check(not key:match('^yellow_')and not key:match('^expelled_'),'A fresh match clears prior cards')end
card(r,env,'red',10,0)
check(not r:request('finish'),'An expulsion queue must be resolved before ending')
drain(r,env);begin(r,env,'finish');r.state.scoreA=1;count=#env.sent;reply(r,env)
check(r:active()and #env.sent==count,'Changing the score invalidates an old ending confirmation')
return 'CBF refereeing passed '..checks..' checks'
