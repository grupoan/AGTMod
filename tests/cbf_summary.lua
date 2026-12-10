package.path='mod/?.lua;'..package.path
local Agenda=require 'lib.BulletTrack.cf_agenda'
local Codec=require 'lib.BulletTrack.obs_codec'
local checks=0
local function check(v,m)checks=checks+1;assert(v,m)end
local function copy(value)local result={};for k,v in pairs(value or{})do result[k]=v end;return result end
local function create(shared)
 local env=shared or{clock=1000,sent={},records={},snapshot=nil,allowed=true,history={},players={[10]='Caio',[11]='Breno',[12]='Diego'}}
 local ref=Agenda.newReferee({ui={ImBool=function(v)return{v=v}end},root='QA-CBF',history=env.history,
  read=function()return env.snapshot and copy(env.snapshot)end,mkdir=function()end,
  store=function(_,state)if env.failStore then return false end;env.snapshot=copy(state);return true end,
  append=function(_,row)if env.failLog then return false end;env.records[#env.records+1]=copy(row);return true end,
  send=function(command)
   if env.failSend then return false end
   check(env.records[#env.records].stage=='PREPARADO','Every summary send is logged before transmission')
   env.sent[#env.sent+1]={command=command,at=env.clock}
  end,
  lookup=function(id)return env.players[id]end,clock=function()return env.clock end,
  now=function()return env.now or 1796900000 end,canUse=function()return env.allowed end,message=function(text)env.message=text end,
  dialogId=function()end,pollDialog=function()return false end,showDialog=function()end})
 check(ref:init(),'Summary referee initialized')
 return ref,env
end
local function apply(ref,env,kind,side,id)
 env.clock=env.clock+1000
 local context={kind=kind,side=side,id=id,nickname=env.players[id]}
 local command,changes=ref:commandFor(context)
 local name=({goal='GOL',yellow='CARTAO_AMARELO',red='CARTAO_VERMELHO',warning='ADVERTENCIA'})[kind]
 check(ref:commit(name,command,changes,'ID='..id..' | Nick='..context.nickname..' | Time='..(side or'-')),'Recorded '..name)
 if ref.state.expulsion1 and ref.state.expulsion1~=''then ref:clearExpulsion('QA: command queue tested separately')end
end
local function endMatch(ref,env)
 env.clock=env.clock+1000
 local command='/asaycbf FIM DE JOGO. PLACAR '..ref.state.teamA..' ['..ref.state.scoreA..']X['..ref.state.scoreB..'] '..ref.state.teamB
 check(ref:commit('ENCERRAMENTO',command,{finished='1',endedAt='10/12/2026 21:00:00'}),'Confirmed ending starts the summary')
end
local function drain(ref,env)
 local n=0
 while ref.state.summaryPending=='1'and not ref.summaryHeld do
  env.clock=env.clock+2000;ref:update();n=n+1;assert(n<100,'Summary queue must finish')
 end
end
local ref,env=create()
check(ref:commit('TIMES',nil,{teamA='TORCIDAAAAAAAAAAAAAA',teamB='TORCIDABBBBBBBBBBBBB',scoreA=0,scoreB=0,match='1796900000-1'}),'Set up actual team names')
apply(ref,env,'goal','a',10);apply(ref,env,'goal','a',10);apply(ref,env,'goal','b',11)
apply(ref,env,'yellow','a',10);apply(ref,env,'yellow','a',10);apply(ref,env,'red','b',11);apply(ref,env,'warning',nil,12)
for id=100,119 do env.players[id]='VeryLongPlayerName'..id;apply(ref,env,'warning',nil,id)end
local commands=ref:summaryCommands();check(#commands>6,'Long participant lists are split into multiple messages')
for _,command in ipairs(commands)do check(#command<=127 and not command:find('[\r\n]'),'Each complete outgoing command respects the byte limit')end
local text=table.concat(commands,'\n')
for _,expected in ipairs{'Gols 3','Amarelos 2','Vermelhos 1','Advertencias 21','Expulsos 2','Caio (2)','Breno (1)','Diego (1)'}do check(text:find(expected,1,true)~=nil,'Summary contains '..expected)end
check(text:find('Gols registrados / TORCIDAAAAAAAAAAAAAA',1,true)~=nil,'Scorers are grouped under the real team name')
local count=#env.sent;endMatch(ref,env);check(#env.sent==count+1,'Only the final-score message is sent immediately')
count=#env.sent;env.clock=env.clock+1999;ref:update();check(#env.sent==count,'Initial summary delay is respected')
env.clock=env.clock+1;ref:update();check(#env.sent==count+1,'First summary message is sent after two seconds')
ref:update();check(#env.sent==count+1,'One frame cannot send multiple summary lines')
drain(ref,env)
check(ref.state.summaryPending=='0'and #env.sent==count+#commands,'Summary sends the planned message count exactly once')
for i=1,#commands do
 check(env.sent[count+i].command==commands[i],'Queue preserves deterministic message order')
 check(env.sent[count+i].at-env.sent[count+i-1].at>=2000,'Every line has at least a two-second interval')
end
local completed=#env.sent;env.clock=env.clock+10000;ref:update();check(#env.sent==completed,'Completed summary never repeats automatically')
ref,env=create(env)
check(table.concat(ref:summaryCommands(),'\n')==text,'Scorers and discipline survive reloading with original nickname case')
ref:queueSummary();env.clock=env.clock+2000;ref:update();local resumeCount=#env.sent
ref,env=create(env);env.clock=env.clock+10000;ref:update()
check(ref.summaryHeld and #env.sent==resumeCount,'Interrupted summary is paused after restart')
ref:respond({stage='summary',context={}},0,'');drain(ref,env)
check(#env.sent==resumeCount+#commands-1,'Explicit resume sends only the remaining lines')
ref:queueSummary();env.failSend=true;env.clock=env.clock+2000;ref:update();count=#env.sent
check(ref.summaryHeld,'Send failure pauses the summary')
env.failSend=false;env.clock=env.clock+10000;ref:update();check(#env.sent==count,'Recovered connection does not cause automatic repeated sends')
ref:respond({stage='summary',context={}},0,'');env.clock=env.clock+2000;ref:update();check(#env.sent==count+1,'Resume can retry a known failed line')
ref:cancelSummary('QA');check(ref.state.summaryPending=='0','Cancel clears the remaining messages')
ref:queueSummary();env.failLog=true;count=#env.sent;env.clock=env.clock+2000;ref:update()
check(ref.summaryHeld and #env.sent==count,'Unavailable log blocks a summary send')
env.failLog=false;ref:cancelSummary('QA');ref:queueSummary();env.failStore=true;env.clock=env.clock+2000;ref:update()
check(ref.summaryHeld and #env.sent==count,'Unavailable state file blocks a summary send')
env.failStore=false;ref:cancelSummary('QA');ref:queueSummary();env.allowed=false;ref:update();env.allowed=true;env.clock=env.clock+10000;ref:update()
check(ref.summaryHeld and #env.sent==count,'Switching modes pauses the summary')
check(ref:commit('TIMES',nil,{teamA='NOVO A',teamB='NOVO B',scoreA=0,scoreB=0,match='new'}),'A new match can be set up')
env.clock=env.clock+10000;ref:update()
check(ref.state.summaryPending=='0'and #env.sent==count,'A new match never broadcasts the previous summary')
-- Reconstruct a pre-summary version's statistics from successful journal records.
local legacy,legacyEnv=create();legacyEnv.history={}
legacyEnv.snapshot={teamA='TOR',teamB='JGT',scoreA=1,scoreB=0,match='legacy',sequence=3}
local function row(kind,command,detail)
 return{at='10/12/2026 21:00:00',stage='ENVIADO',kind=kind,command=command,detail=detail,match='legacy',teamA='TOR',teamB='JGT',scoreA='1',scoreB='0'}
end
legacyEnv.history={row('GOL','/asaycbf GOL Caio - TOR. PLACAR TOR [1]X[0] JGT','ID=10 | Nick=Caio | Time=a'),row('ADVERTENCIA','/cb ADVERTENCIA Diego','ID=12 | Nick=Diego | Time=-')}
legacy,legacyEnv=create(legacyEnv)
local migrated=table.concat(legacy:summaryCommands(),'\n')
check(migrated:find('Caio (1)',1,true)and migrated:find('Advertencias 1',1,true),'Existing match journals populate the summary after upgrading')
local oldOpen=io.open;local seen={}
local start=os.time{year=2026,month=12,day=9,hour=23,min=59,sec=0}
legacyEnv.snapshot={teamA='TOR',teamB='JGT',scoreA=1,scoreB=0,match=tostring(start)..'-1',sequence=3}
legacyEnv.now=start+120;legacyEnv.history=nil
io.open=function(path,mode)
 seen[path]=true
 local entry=path:find('2026-12-09',1,true)and row('GOL','/asaycbf GOL Caio - TOR. PLACAR TOR [1]X[0] JGT','ID=10 | Nick=Caio | Time=a')or row('CARTAO_AMARELO','/cb CARTAO AMARELO Breno - JGT','ID=11 | Nick=Breno | Time=b')
 entry.match=legacyEnv.snapshot.match
 local done=false
 return{lines=function()return function()if not done then done=true;return Codec.pack(entry)end end end,close=function()end}
end
local ok,migratedRef=pcall(function()return create(legacyEnv)end);io.open=oldOpen
check(ok,'Legacy migration across midnight can read daily logs')
local combined=table.concat(migratedRef:summaryCommands(),'\n')
check(combined:find('Caio (1)',1,true)and combined:find('Amarelos 1',1,true),'Migration includes actions from both sides of midnight')
local files=0;for _ in pairs(seen)do files=files+1 end;check(files==2,'Only match-date log files are read')
local large=create()
large.state.teamA='TORCIDAAAAAAAAAAAAAA';large.state.teamB='TORCIDABBBBBBBBBBBBB'
for index=1,300 do
 local nick='ParticipantLongName'..index
 for column=1,5 do large:statAdd(large.state,nick,index%2==0 and'a'or'b',column,99999)end
end
local many=large:summaryCommands()
check(#many==80 and many[80]:find('LOG',1,true),'Very large summaries are bounded and point remaining details to the log')
for _,command in ipairs(many)do check(#command<=127,'Large totals and long names still fit the command limit')end
return 'CBF summary passed '..checks..' checks'
