local file=assert(io.open('mod/AdminGT/core.lua','rb'))
local source=file:read('*a'):gsub('\r\n','\n');file:close()
local body=assert(source:match('(%-%- Local presentation settings.-)\nlocal function eventMessage'))
local checks=0
local function check(value,message)checks=checks+1;assert(value,message)end
local function new(settings)
 local calls={saves=0,buttons={}}
 local ui={ImBool=function(v)return {v=v}end,ImInt=function(v)return {v=v}end,
  ImVec2=function(x,y)return {x=x,y=y}end,Cond={FirstUseEver=1,Always=2},WindowFlags={NoResize=2,NoCollapse=32}}
 for _,name in ipairs{'SetNextWindowPos','SetNextWindowSize','TextUnformatted','TextWrapped','TextDisabled','SameLine','End','EndChild','PushTextWrapPos','PopTextWrapPos'}do ui[name]=function()end end
 ui.Begin=function()return true end;ui.BeginChild=function()return true end
 ui.Button=function(label)return calls.buttons[label]or false end
 ui.CollapsingHeader=function()return true end
 ui.SliderInt=function()return false end;ui.Checkbox=function()return false end
 ui.GetMousePos=function()return calls.mouse or{x=0,y=0}end
 ui.IsMouseClicked=function()return calls.clicked or false end
 ui.IsMouseDown=function()return calls.down or false end
 local env=setmetatable({var_0_3=ui,var_0_5={HudSettings=settings or{}},cf={},
  cleanPlayerText=function(v)return tostring(v or''):gsub('{%x+}',''):gsub('[%c]',' ')end,
  rptFilter={mode='todos',isRed=function(v)return v=='0xFF0000AA'end},rptAffiliation={blocked=function()return false end},
  main_window_state={v=false},keybinds={resetInput=function()end,setContext=function()end,hudLabel=function()return 'X'end},F11={reset=function()end},
  modEnabled=true,modules={Hud=true},eventPrint={},printShare={},
  getScreenResolution=function()return 800,600 end,u8=function(s)return s end,
  SaveToINI=function()calls.saves=calls.saves+1;return not calls.fail end,
 },{__index=_G})
 local chunk=assert(loadstring(body));setfenv(chunk,env);chunk()
 return env.hudUI,env,calls
end
local hud,env,calls=new({Scale='bad',X=-20,Y=200,Discreet='bad'})
check(hud.settings.Scale==100 and hud.settings.X==0 and hud.settings.Y==100 and hud.settings.Discreet,'Clamp malformed settings')
check(hud.save({Scale=125,X=35,Y=40})and calls.saves==1,'Save through the shared INI')
local restored=new(env.var_0_5.HudSettings)
check(restored.settings.Scale==125 and restored.settings.X==35,'Saved settings survive a fresh initialization')
calls.fail=true
check(not hud.save({Scale=150,X=99})and hud.settings.Scale==125 and hud.settings.X==35,'Failed save rolls back all fields')
calls.fail=false
local before=calls.saves
for i=1,25 do hud.record('NickOne','RPT','Report '..i,i%2==0 and '0xFF0000AA'or'0xAA33FFFF')end
check(#hud.recent('nickone')==20,'Per-nick history is bounded and case insensitive')
check(hud.recent('nickone')[1].detail=='Report 6','Oldest entries are evicted')
env.rptFilter.mode='cf'
check(#hud.recent('NickOne')==10,'CF hides red reports from history')
env.cf.onAlert('NickOne','RECUPERACAO','Armor increased')
check(hud.recent('NickOne')[#hud.recent('NickOne')].kind=='CF RECUPERACAO','CF detection reaches the same history')
hud.record('OtherNick','RPT','Other player')
check(#hud.recent('OtherNick')==1,'Different nicknames do not share records')
check(calls.saves==before,'History callbacks never write the settings file')
for i=1,105 do hud.record('Player'..i,'RPT','test')end
check(#hud.order==100 and hud.history.nickone==nil,'Global history has a fixed memory limit')
hud.settings.X=0;hud.settings.Y=0
local x,y=hud.anchor(800,600,250,200,500,8)
check(x==8 and y==12,'Top-left anchor')
hud.settings.X=100;hud.settings.Y=100;x,y=hud.anchor(800,600,250,200,500,8)
check(x==542 and y==300,'Bottom-right anchor remains inside the screen')
hud.settings.X=80;hud.settings.Y=20
hud.startEdit();hud.settings.X=10;hud.settings.Y=90;hud.cancelEdit()
check(hud.settings.X==80 and hud.settings.Y==20 and calls.saves==before,'Cancel restores the original position without saving')
hud.startEdit();hud.bounds={x=400,y=100,w=250,h=200,bottom=500,margin=8}
calls.mouse={x=410,y=110};calls.clicked=true;calls.down=true;hud.drawEditor()
check(hud.drag~=nil,'Clicking the card header starts dragging')
calls.clicked=false;calls.mouse={x=100,y=200};hud.drawEditor()
check(hud.settings.X==15 and hud.settings.Y==62,'Dragging updates normalized coordinates')
calls.down=false;hud.drawEditor()
check(hud.drag==nil and calls.saves==before,'Mouse release does not write on every frame')
hud.finishEdit()
check(not hud.editor.v and calls.saves==before+1 and hud.settings.X==15,'Explicit save commits the dragged position')
hud.startEdit();hud.settings.X=70;calls.fail=true;hud.finishEdit()
check(hud.editor.v and hud.settings.X==15,'Failed drag save keeps the editor open and original position')
calls.fail=false;hud.cancelEdit()
hud.drawSettings()
check(not hud.editor.v,'Settings render without enabling drag mode')
local recorder,network,networkCalls=new()
network.var_0_2={};network.pendingTargets={}
network.adminMentions={receive=function()end,localNick=function()return ''end}
network.getGameTimer=function()return 0 end
network.adminOnline={now=function()return 70000000 end}
network.rptFilter.color=function(value)return value end
network.rptFilter.accept=function()return true end
network.reportedPlayerId=function()
 return 26,{nickname='ReportedNick',reporter='AdminReporter',reason='100% report context'}
end
network.queueReport=function()networkCalls.queued=(networkCalls.queued or 0)+1 end
local callback=assert(source:match('(function var_0_2.onServerMessage.-)\nfunction var_0_2.onSendCommand'))
local handler=assert(loadstring(callback));setfenv(handler,network);handler()
network.var_0_2.onServerMessage('0xFF0000AA','test')
check(#recorder.recent('ReportedNick')==1 and networkCalls.queued==1,'A received report is recorded before entering the queue')
network.watchedPlayerId=26
network.var_0_2.onServerMessage('0xAA33FFFF','test')
check(#recorder.recent('ReportedNick')==2 and networkCalls.queued==1,'A report for the current target is recorded despite its early return')
network.rptFilter.mode='cf'
check(#recorder.recent('ReportedNick')==1,'Current-target history follows the selected report color filter')
check(networkCalls.saves==0,'Network report handling does not perform disk IO')
local compact,cenv=new()
local idle={jobs={}}
check(compact.isDiscreet(nil,0,nil,idle,false),'An idle panel collapses automatically by default')
check(not compact.isDiscreet({},0,nil,idle,false),'Selecting a target expands the panel')
check(not compact.isDiscreet(nil,1,nil,idle,false),'An incoming report expands the panel')
check(not compact.isDiscreet(nil,0,{},idle,false),'An active countdown remains visible')
check(not compact.isDiscreet(nil,0,nil,{state={},jobs={}},false),'An open event remains visible')
check(not compact.isDiscreet(nil,0,nil,{jobs={{}}},false),'Pending event uploads remain visible')
check(not compact.isDiscreet(nil,0,nil,idle,true),'An active OBS recording remains visible')
compact.editor.v=true
check(not compact.isDiscreet(nil,0,nil,idle,false),'Drag mode uses the full card as a preview')
compact.editor.v=false;cenv.main_window_state.v=true
check(not compact.isDiscreet(nil,0,nil,idle,false),'The settings window shows a full preview')
cenv.main_window_state.v=false;compact.settings.Discreet=false
check(not compact.isDiscreet(nil,0,nil,idle,false),'The user can disable automatic collapse')
local pointer,penv,pcalls=new()
penv.voiceFocused=true;penv.cf.window={v=false}
penv.forum={isOpen=function()return false end};penv.agenda={isOpen=function()return false end}
penv.printShare.viewer={v=false}
pointer.settings.X=80;pointer.settings.Y=20
pointer.bounds={x=400,y=100,w=250,h=200,bottom=500,margin=8}
pointer.hits={header={x=400,y=100,w=250,h=30},history={x=410,y=200,w=230,h=20},config={x=550,y=270,w=90,h=20}}
pointer.toggleCursor()
check(pointer.cursor and not pointer.editor.v,'One key enables the cursor without the editor dialog')
pcalls.mouse={x=410,y=110};pcalls.clicked=true;pcalls.down=true;pointer.drawCursor()
pcalls.clicked=false;pcalls.mouse={x=100,y=200};pointer.drawCursor()
check(pointer.settings.X==15 and pointer.settings.Y==62,'Cursor mode also allows dragging')
pcalls.down=false;pointer.drawCursor()
check(pcalls.saves==1 and pointer.cursor,'Releasing a drag saves once and leaves the cursor active')
pointer.drawCursor();check(pcalls.saves==1,'An idle cursor never repeats the save')
pcalls.clicked=true;pcalls.mouse={x=420,y=210};pointer.drawCursor()
check(pointer.expanded,'Clicking the history heading expands it')
pointer.drawCursor();check(not pointer.expanded,'Clicking again collapses history')
pcalls.mouse={x=560,y=280};pointer.drawCursor()
check(penv.main_window_state.v and not pointer.cursor,'Clicking settings opens the menu and releases the HUD cursor')
penv.main_window_state.v=false;pointer.toggleCursor();pointer.toggleCursor()
check(not pointer.cursor,'The same key disables the cursor')
pointer.toggleCursor();penv.voiceFocused=false;pointer.drawCursor()
check(not pointer.cursor,'Losing focus releases the cursor')
penv.voiceFocused=true;pointer.toggleCursor()
penv.adminOnline={window={v=true},bounds=pointer.bounds}
pcalls.mouse={x=410,y=110};pcalls.clicked=true;pcalls.down=true;pointer.drawCursor()
check(pointer.cursor and not pointer.cursorDrag,'The team overlay does not close X or click through into the HUD header')
penv.adminOnline.window.v=false;penv.adminOnline.consumedMouse=true;pointer.drawCursor()
check(not pointer.cursorDrag,'Closing the team panel cannot click through into the HUD underneath')
return 'HUD personalization passed '..checks..' checks'
