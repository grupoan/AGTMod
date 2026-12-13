local f=assert(io.open('mod/AdminGT/core.lua','rb'));local source=f:read('*a'):gsub('\r\n','\n');f:close()
local checks=0
local function check(value,message)checks=checks+1;assert(value,message)end
local nick='[TOMA]DoDo.PCBF[ADM]'
local env=setmetatable({var_0_5={},modules={AdminMentions=true},modEnabled=true,PLAYER_PED=1,
 sampGetPlayerIdByCharHandle=function()return true,8 end,sampGetPlayerNickname=function()return nick end,
},{__index=_G})
local body=assert(source:match('(%-%- Admin chat mentions and local report affiliation policy%..-)%-%- End admin chat mentions and affiliation policy%.'))
local chunk=assert(loadstring(body));setfenv(chunk,env);chunk()
local m,a=env.adminMentions,env.rptAffiliation
local function message(sender,text)return '** Chat dos Admins: '..sender..': '..text..' **'end
local function receive(sender,text,t)return m.receive(message(sender,text),nick,t or 10000)end
check(m.localNick()==nick,'Resolve local nickname without hardcoded affiliation')
for _,target in ipairs{'[TOMA]China','TOMA_china','TOMA].China','[TOMA_China','TOMA]China','toma_China','[T.O.M.A]China','T.O.M.A]China','TOMA.China','TOMA-China','TOMA[China','[toma.ChInA'}do
 check(a.blocked(target),'Block prefix variant '..target)
end
for _,target in ipairs{'[TOCV]Ricardo','TOMATE_China','[TOMAZ]China','China_TOMA','[TOCV]TOMA_China','ChinaTOMA','China'}do
 check(not a.blocked(target),'Do not match unrelated prefix '..target)
end
nick='[TOCV]Ricardo';check(a.blocked('[TOCV]DoDo')and not a.blocked('[TOMA]China'),'Affiliation follows local nickname changes')
nick='SemTorcida';check(not a.blocked('[TOMA]China'),'Unknown affiliation does not guess')
a.settings.Clan='TOMA';check(a.blocked('[TOMA]China'),'Explicit affiliation works when nickname lacks a tag')
a.settings.Clan='';nick='[TOMA]DoDo.PCBF[ADM]'
check(receive('[TOCV]Ricardo','preciso de AJUDA'),'Case-insensitive keyword')
check(not receive('[TOCV]Ricardo','preciso de ajudante'),'Keyword boundaries exclude partial words')
check(not receive('[TOCV]Ricardo','configuracao cfglobal'),'CF keyword does not match a larger word')
check(receive('[TOCV]Ricardo','ajuda no CF!'),'CF with punctuation')
check(receive('[TOCV]Ricardo','{FF0000}'..nick..'{FFFFFF}, venha aqui'),'Colored full nickname with literal brackets and dots')
check(not receive(nick,'ajuda urgente'),'Own admin messages do not alert')
check(not receive(nick..' (8)','ajuda'),'Own message with ID suffix does not alert')
check(not receive('[TOCV]Ricardo',nick..'Outro'),'Partial nickname does not alert')
m.settings.Alias='DoDo';check(receive('[TOCV]Ricardo','dodo, olha aqui'),'Optional nickname alias')
check(not receive('[TOCV]Ricardo','DoDozinho'),'Alias boundaries')
check(not receive('DoDo','mensagem sem palavra configurada'),'Sender alone is not searched')
check(not m.receive('[ReportSystem]: Denuncia ajuda',nick,10000),'Reports do not trigger mentions')
check(not m.receive('Jogador: ajuda',nick,10000),'Ordinary chat does not trigger mentions')
check(not receive('[TOCV]Ricardo','[AGT-A1] '..string.rep('a',64)),'Voice envelopes do not alert')
check(not receive('[TOCV]Ricardo','[AGT-P2] '..string.rep('a',64)),'Print envelopes do not alert')
m.reset();local text,sound=receive('[TOCV]Ricardo','urgente',100)
check(text and sound,'First mention has sound')
text,sound=receive('[TOCV]Ricardo','ajuda',200);check(text and not sound,'Repeated mentions stay highlighted without sound spam')
text,sound=receive('[TOCV]Ricardo','ajuda',5100);check(sound,'Sound resumes after five seconds')
check(m.visible(11099)and not m.visible(11100),'Notification expires after six seconds')
m.settings.Sound=false;text,sound=receive('[TOCV]Ricardo','ajuda',20000);check(text and not sound,'Silent mode keeps visual notice')
env.modules.AdminMentions=false;check(not receive('[TOCV]Ricardo','ajuda',30000)and not m.visible(20001),'Module switch suppresses both notification paths')
env.modules.AdminMentions=true;m.reset();check(not m.notice and not m.lastSound,'Connection reset clears notice and cooldown')
m.settings.Keywords='socorro; teste';m.settings.Alias='';check(not receive('[TOCV]Ricardo','ajuda'),'Edited keyword list replaces defaults')
check(receive('[TOCV]Ricardo','SOCORRO!'),'Edited keyword is recognized')
env.reportQueue={}
local filter=assert(source:match('(local rptFilter={.-)\n\n\nlocal function reportedPlayerId'))
chunk=assert(loadstring(filter..'\nreturn rptFilter'));setfenv(chunk,env);env.rptFilter=chunk()
local r=env.rptFilter
for _,mode in ipairs{'todos','cf'}do
 r.mode=mode
 for _,color in ipairs{'0xFF0000AA','0xAA33FFFF'}do check(not r.accept({nickname='[TOMA]China',rptColor=color}),'Own affiliation blocked in '..mode..' / '..color)end
end
r.mode='todos';check(r.accept({nickname='[TOCV]Ricardo',rptColor='0xFF0000AA'}),'Other clan remains eligible in todos')
r.mode='cf';check(not r.accept({nickname='[TOCV]Ricardo',rptColor='0xFF0000AA'}),'Color filter still excludes red')
check(r.accept({nickname='[TOCV]Ricardo',rptColor='0xAA33FFFF'}),'CF includes other clan non-red')
env.reportQueue={{id=1,nickname='[TOMA]China',order=2},{id=2,nickname='[TOCV]Ricardo',order=1}}
r.mode='todos';check(#r.view()==1 and r.view()[1].id==2,'Old queue entries from own clan are hidden')
local parser=assert(source:match('(local function reportedPlayerId.-)\nlocal function cleanPlayerText'))
chunk=assert(loadstring(parser..'\nreturn reportedPlayerId'));setfenv(chunk,env);env.reportedPlayerId=chunk()
local records,queued,auto=0,0,0
env.var_0_2={};env.hudUI={settings={Mode='admin'},record=function()records=records+1 end}
env.queueReport=function()queued=queued+1 end;env.pendingTargets={}
env.privateRuntime={onReport=function()auto=auto+1 end};env.modules.AdminMentions=false
env.getGameTimer=function()return 10000 end
env.adminOnline={now=function()return 70000000 end}
local handler=assert(source:match('(function var_0_2.onServerMessage.-)\nfunction var_0_2.onSendCommand'))
chunk=assert(loadstring(handler));setfenv(chunk,env);chunk()
local report='[ReportSystem]: Denuncia de [TOCV]Ricardo (ID: 1) contra %s (ID: 2) | luta'
check(env.var_0_2.onServerMessage(0xAA33FFFF,report:format('[TOMA]China'))==false,'Own clan RPT is removed from game chat')
check(records==0 and queued==0 and auto==0 and #env.pendingTargets==0,'Blocked RPT reaches no history, queue, reread, or private extension')
env.var_0_2.onServerMessage(0xAA33FFFF,report:format('[JGT]China'))
check(records==1 and queued==1 and auto==1,'Other affiliation retains ordinary RPT flow')
-- Exercise the real settings panel and rollback without writing the installed INI.
local saved,fail=0,false
local ui={ImBuffer=function()return {v=''}end,ImBool=function(v)return {v=v}end,
 CollapsingHeader=function()return true end,InputText=function()end,Checkbox=function()return false end,
 PushTextWrapPos=function()end,PopTextWrapPos=function()end,TextUnformatted=function()end,
 Button=function()return true end}
env.var_0_3=ui;env.u8=setmetatable({decode=function(_,s)return s end},{__call=function(_,s)return s end})
env.SaveToINI=function()saved=saved+1;return not fail end
m.drawSettings()
m.aliasInput.v='Dodo';m.wordsInput.v='revisar; ajuda';m.clanInput.v='[toma]'
m.drawSettings()
check(m.settings.Alias=='Dodo'and m.settings.Keywords=='revisar; ajuda'and a.settings.Clan=='TOMA','Settings panel persists aliases, keywords and normalized affiliation')
fail=true;m.aliasInput.v='Outro';m.clanInput.v='TOCV';m.drawSettings()
check(m.settings.Alias=='Dodo'and a.settings.Clan=='TOMA','Failed save restores previous mention and affiliation settings')
local drawCalls={}
ui.Cond={Always=1};ui.WindowFlags={NoTitleBar=1,NoResize=2,NoMove=4,AlwaysAutoResize=8,NoSavedSettings=16,NoInputs=32,NoFocusOnAppearing=64}
ui.ImVec2=function(x,y)return {x=x,y=y}end
ui.SetNextWindowPos=function()end;ui.SetNextWindowSize=function(v)drawCalls.width=v.x end
ui.Begin=function()drawCalls.open=true;return true end;ui.End=function()drawCalls.closed=true end;ui.Separator=function()end
env.getScreenResolution=function()return 640,480 end;env.isPauseMenuActive=function()return false end
env.modules.AdminMentions=true;m.settings.Keywords='ajuda';m.receive(message('[TOCV]Ricardo','ajuda'),nick,10000)
m.draw(false);check(drawCalls.open and drawCalls.closed and drawCalls.width<=616,'Notification fits a small screen and closes its window')
drawCalls.open=false;m.draw(true);check(not drawCalls.open,'Notification is hidden during screenshots')
return 'admin_mentions: '..checks..' checks'
