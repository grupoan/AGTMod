-- Headless ImGui surface for layout/input regression tests and code previews.
return function(sw,sh)
 local v={sw=sw,sh=sh,mouse={x=-1,y=-1},clicked=false,down=false,commands={},texts={},colors=0,vars=0,scale=1,children={},buttons={},expanded={}}
 local ui={Cond={Always=1},WindowFlags={NoTitleBar=1,NoResize=2,NoMove=4,NoCollapse=8,NoSavedSettings=16,NoScrollbar=32,NoScrollWithMouse=64,NoFocusOnAppearing=128,NoInputs=256},
  Col=setmetatable({},{__index=function(_,k)return k end}),StyleVar=setmetatable({},{__index=function(_,k)return k end}),InputTextFlags={ReadOnly=1,Password=2}}
 ui.ImBool=function(x)return{v=x}end;ui.ImBuffer=function()return{v=''}end;ui.ImVec2=function(x,y)return{x=x,y=y}end;ui.ImVec4=function(...)return{...}end
 ui.GetMousePos=function()return v.mouse end;ui.IsMouseClicked=function()return v.clicked end;ui.IsMouseDown=function()return v.down end
 ui.IsWindowHovered=function()return v.hovered~=false end
 ui.GetIO=function()return{WantTextInput=v.typing==true}end;ui.GetFontSize=function()return 14*v.scale end;ui.SetWindowFontScale=function(s)v.scale=s end
 ui.CalcTextSize=function(s)return{x=v.measure and v.measure(s,14*v.scale)or#s*6.5*v.scale,y=14*v.scale}end
 ui.SetNextWindowPos=function(p)v.x,v.y=p.x,p.y end;ui.SetNextWindowSize=function(s)v.width,v.height=s.x,s.y end
 ui.PushStyleColor=function()v.colors=v.colors+1 end;ui.PopStyleColor=function(n)v.colors=v.colors-(n or 1);assert(v.colors>=0)end
 ui.PushStyleVar=function()v.vars=v.vars+1 end;ui.PopStyleVar=function(n)v.vars=v.vars-(n or 1);assert(v.vars>=0)end
 ui.Begin=function(_,_,flags)v.flags=flags;v.closed=false;v.scale=1;return true end;ui.End=function()v.closed=true end
 ui.BeginChild=function(_,_,_,flags)v.children[#v.children+1]={scale=v.scale,flags=v.flags};v.scale=1;v.flags=flags or 0;return true end
 ui.EndChild=function()local p=table.remove(v.children);v.scale=p.scale;v.flags=p.flags end
 ui.GetWindowWidth=function()return v.width end;ui.SetCursorPos=function(p)v.nativeX,v.nativeY=p.x,p.y end
 local function native(s)v.texts[#v.texts+1]=tostring(s)end
 ui.TextUnformatted=native;ui.TextDisabled=native;ui.TextColored=function(_,s)native(s)end
 ui.Button=function(s)
  native(s);if bit.band(v.flags,ui.WindowFlags.NoInputs)~=0 then return false end
  local pressed=v.buttons[s];v.buttons[s]=nil;return pressed or false
 end
 ui.CollapsingHeader=function(s)native(s);return v.expanded[s]==true end
 ui.InputText=function(s)native(s);return false end;ui.InputTextMultiline=ui.InputText
 for _,name in ipairs{'PushTextWrapPos','PopTextWrapPos','SameLine','Separator','CaptureMouseFromApp'}do ui[name]=function()end end
 local draw={}
 function draw:AddText(pos,color,s)
  v.texts[#v.texts+1]=s;v.commands[#v.commands+1]={kind='text',x=pos.x,y=pos.y,color=color,text=s,size=14*v.scale}
 end
 function draw:AddRectFilled(a,b,color,r)v.commands[#v.commands+1]={kind='rect',x=a.x,y=a.y,w=b.x-a.x,h=b.y-a.y,color=color,r=r or 0}end
 function draw:AddLine(a,b,color,width)v.commands[#v.commands+1]={kind='line',x=a.x,y=a.y,x2=b.x,y2=b.y,color=color,width=width}end
 function draw:AddCircleFilled(p,r,color)v.commands[#v.commands+1]={kind='circle',x=p.x,y=p.y,r=r,color=color}end
 ui.GetWindowDrawList=function()return draw end
 return ui,v
end
