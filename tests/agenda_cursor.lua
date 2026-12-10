package.path='mod/?.lua;'..package.path
local Agenda=require 'lib.BulletTrack.cf_agenda'
local Codec=require 'lib.BulletTrack.obs_codec'
local Remote=require 'lib.BulletTrack.github_io'
local oldRead,oldAtomic,oldMkdir,oldRemoteRead=Codec.read,Codec.atomic,Remote.mkdir,Remote.read
local settings,saves,failed={},0,false
local checks=0;local function check(v,m)checks=checks+1;assert(v,m)end
Codec.read=function(path)if path:find('settings.txt',1,true)then return settings else return{}end end
Codec.atomic=function(_,data)if failed then return false end;settings=data;saves=saves+1;return true end
Remote.mkdir=function()end;Remote.read=function()return nil end
local mouse={x=0,y=0};local down=false;local pos={x=0,y=0}
local ui={ImBool=function(v)return{v=v}end,ImVec2=function(x,y)return{x=x,y=y}end,ImVec4=function()end,
 Cond={Always=2,FirstUseEver=1},Col={},WindowFlags={NoResize=2,NoCollapse=32,NoSavedSettings=256,NoInputs=512,NoFocusOnAppearing=4096}}
for _,name in ipairs{'SetNextWindowSize','PushStyleColor','PopStyleColor','End'}do ui[name]=function()end end
ui.SetNextWindowPos=function(value,condition)if condition==ui.Cond.Always then pos=value end end
ui.Begin=function()return false end;ui.GetWindowPos=function()return pos end
ui.GetMousePos=function()return mouse end;ui.IsMouseDown=function()return down end
local oldResolution=getScreenResolution
getScreenResolution=function()return 1280,720 end
local agenda=Agenda.new(ui,tostring,{root='QA-AGENDA'})
agenda:setEnabled(true)
check(not agenda.window.v,'The panel starts hidden until requested')
check(agenda:toggle()and agenda.window.v and not agenda.cursor,'The command shows the panel without independently taking the cursor')
agenda:setCursor(true);check(agenda:isOpen(),'The shared cursor makes the panel interactive')
agenda:setCursor(false);check(not agenda:isOpen()and agenda.window.v,'X releases input while keeping the panel visible')
agenda:toggle();check(not agenda.window.v and settings.visible=='0','The same command hides and persists the panel')
failed=true;agenda:toggle();check(not agenda.window.v,'A failed visibility save preserves the previous setting')
failed=false;agenda:open(false)
agenda:savePosition(500,200,1280,720,300,182)
local x,y=agenda:position(1280,720,300,182)
check(math.abs(x-500)<0.01 and math.abs(y-200)<0.01,'Position restores from the local settings')
agenda.expanded=true;agenda:savePosition(100,60,1280,720,720,510)
agenda.expanded=false;x,y=agenda:position(1280,720,300,182)
check(math.abs(x-500)<0.01,'Expanded and compact layouts have independent positions')
x,y=agenda:position(800,600,280,182)
check(x>=8 and y>=8 and x+280<=792 and y+182<=592,'Saved layout remains on screen after resolution changes')
local restored=Agenda.new(ui,tostring,{root='QA-AGENDA'});restored:setEnabled(true)
check(restored.window.v,'Visibility survives a new instance')
agenda:setCursor(true);agenda.layoutChanged=true;agenda:draw()
mouse={x=pos.x+5,y=pos.y+5};down=true;agenda:draw()
check(agenda.dragging,'The native window header can be dragged with X active')
pos={x=750,y=330};down=false;local before=saves;agenda:draw()
check(not agenda.dragging and saves==before+1,'The layout is saved once when releasing a drag')
agenda:draw();check(saves==before+1,'Idle rendering does not rewrite the settings')
Codec.read,Codec.atomic,Remote.mkdir,Remote.read=oldRead,oldAtomic,oldMkdir,oldRemoteRead
getScreenResolution=oldResolution
return 'Agenda cursor and layout passed '..checks..' checks'
