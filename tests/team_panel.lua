package.path='mod/?.lua;'..package.path
package.preload['lib.BulletTrack.voice_device']=function()return{maxBytes=882000,maxSeconds=20,rate=22050}end
local M=require'lib.BulletTrack.voice_message';local make=dofile('tests/fixtures/team_panel_ui.lua')
local checks=0;local function check(v,m)checks=checks+1;assert(v,m)end
local now=100000;local ui,v=make(1280,720);local saved=0;local failSave=false
local p=M.newPresence{ui=ui,version='3.3.0',now=function()return now end,panelSettings={X=28,Y=20},savePanel=function()saved=saved+1;return not failSave end}
local t=M.attachTeam(p,{identity=function()return string.rep('a',64)end,allowed=function(nick)return nick~='OwnClan'end})
p.window.v=true;p.session=string.rep('b',32);p.lastSuccess=now;p.serverTime=1000000;t.ready=true
local function populate(n)
 p.admins={};for i=1,n do p.admins[i]={nick='Admin'..i,mode=i%2==0 and'cbf'or'admin',voice=i%3~=0,version=i==2 and'3.2.3'or'3.3.0',lastSeen=p.serverTime}end
end
populate(200)
function getScreenResolution()return v.sw,v.sh end
local function frame()
 v.commands={};v.texts={};p:draw();check(v.closed and v.colors==0 and v.vars==0 and#v.children==0,'Every frame balances windows, children, theme colors and variables')
 return table.concat(v.texts,' ')
end
local function click(id)
 local h=assert(p.hits[id],id);v.mouse={x=h.x+h.w/2,y=h.y+h.h/2};v.clicked=true;frame();v.clicked=false
end
for _,size in ipairs{{640,480},{800,600},{1280,720},{1920,1080},{3840,2160}}do
 v.sw,v.sh=size[1],size[2];local text=frame();local b=p.bounds
 check(b.x>=8 and b.y>=8 and b.x+b.w<=v.sw-8.001+0.01 and b.y+b.h<=v.sh-8+.01,'Panel fits resolution '..v.sw..'x'..v.sh)
 check(text:find('Admin6',1,true)and not text:find('Admin7',1,true),'Roster paginates instead of overflowing')
 for _,c in ipairs(v.commands)do
  if c.kind=='text'then check(c.x>=b.x and c.y>=b.y and c.x+ui.CalcTextSize(c.text).x<=b.x+b.w+3 and c.y+c.size<=b.y+b.h+1,'Drawn text remains inside the panel')end
 end
end
v.sw,v.sh=1280,720;frame();click('next');check(p.page==1,'Locked textdraw does not consume mouse clicks')
p:setCursor(true);frame();click('next');check(p.page==2 and frame():find('Admin7',1,true),'Cursor enables next-page navigation')
click('prev');check(p.page==1,'Previous page returns to the first admins')
v.hovered=false;click('next');check(p.page==1,'An overlapping foreground window blocks custom panel input');v.hovered=true
local before=saved;local h=p.hits.header;v.mouse={x=h.x+10,y=h.y+10};v.clicked=true;v.down=true;frame();v.clicked=false
v.mouse={x=10000,y=10000};frame();check(p.panelX==100 and p.panelY==100 and saved==before,'Dragging clamps to screen and does not save each frame')
v.down=false;frame();check(saved==before+1,'Releasing a drag persists position once');frame();check(saved==before+1,'Idle panel makes no extra save')
failSave=true;local oldX,oldY=p.panelX,p.panelY;h=p.hits.header;v.mouse={x=h.x+10,y=h.y+10};v.clicked=true;v.down=true;frame();v.clicked=false;v.mouse={x=25,y=25};frame();v.down=false;frame()
check(p.panelX==oldX and p.panelY==oldY and p.panelNotice,'Failed save restores the previous location');failSave=false
p.panelNotice=nil;p.panelX=28;p.panelY=20
v.typing=true;check(p:typing(),'Text editing prevents X from toggling the pointer');p:setCursor(false);check(not p:typing(),'Hidden cursor never leaves text input active');v.typing=false;p:setCursor(true)
populate(1);frame();check(p.page==1,'Shrinking roster clamps the current page')
t.data.claims={{nickname='OwnClan',owner='Admin1',status='claimed',targetId=20,leaseUntil=p.serverTime+5000}}
check(not p:activity(p.admins[1]),'Cached own-clan activity cannot leak through the roster subtitle')
t.data.claims={{nickname='OtherClan',owner='Admin1',status='claimed',targetId=21,leaseUntil=p.serverTime+5000}}
check(frame():find('RPT #21',1,true),'Existing shared RPT ownership appears in a secondary line')
now=now+120001;check(frame():find('Nenhum admin confirmado',1,true),'Expired users are removed while API is unavailable');now=100000
p.lastSent='audio';p.delivery={recipients={{nick='Receiver',status='playing'},{nick='Muted',status='failed'}}}
frame();click('audio');check(p.audioDetails and frame():find('Reproducao iniciada',1,true),'Audio delivery remains accessible from the compact panel')
click('audio');check(not p.audioDetails,'Audio details return to the roster')
for _,tab in ipairs{'RPTs','Ajuda','Recados','Perfis','CBF','Admins'}do
 frame();click('tab'..tab);frame();check(t.tab==tab,'Existing '..tab..' tab remains accessible')
end
local calls={};t.queue=function(_,op,fields)calls[#calls+1]={op=op,fields=fields};return'id'end
t.data.claims={{nickname='OtherClan',owner='Admin1',mine=true,status='claimed'}};t.tab='RPTs';v.buttons['Concluir##OtherClan']=true;frame()
check(calls[#calls].op=='claim_finish','RPT completion keeps the same API operation')
t.tab='Recados';v.expanded['Novo recado']=true;t.title.v='Aviso';t.body.v='Texto';v.buttons['Publicar recado']=true;frame()
check(calls[#calls].op=='notice_post'and calls[#calls].fields.body=='Texto','Notice form preserves its API payload')
t.tab='Ajuda';t.options.target=function()return{id=25,nickname='OtherClan',reason='Conferir luta'}end
v.buttons['Usar jogador observado']=true;frame();v.buttons['Pedir segunda opiniao']=true;frame()
check(calls[#calls].op=='help_post'and calls[#calls].fields.targetId==25,'Help form still targets the observed player')
t.tab='Perfis';t.options.capture=function()return{schema=1,modules={},keys={},hud={},agenda={}}end
v.buttons['Salvar configuracao atual']=true;frame()
check(calls[#calls].op=='profile_save'and calls[#calls].fields.snapshot.schema==1,'Cloud profile controls keep the existing API schema')
t.tab='CBF';local stadium;t.options.joinMatch=function(city)stadium=city end;v.buttons['Estadio SF']=true;frame()
check(stadium=='sf','CBF stadium control invokes the existing join action')
t.tab='RPTs';p:setCursor(false);local pending=#calls;v.buttons['Concluir##OtherClan']=true;frame();v.buttons={}
check(#calls==pending,'Locked native form controls cannot dispatch API mutations');p:setCursor(true)
t.tab='Admins';frame();click('help');check(t.tab=='Ajuda','Footer action opens the existing help tab without new availability functions')
t.tab='Admins';frame();click('close');check(not p.window.v and not p.cursor and p.consumedMouse,'Close icon releases the cursor and consumes its click before the HUD underneath')
p:draw();check(not p.consumedMouse,'The closing click cannot block later HUD input')
return 'team_panel: '..checks..' checks'
