local Schedule=require 'lib.BulletTrack.cf_schedule'
local Remote=require 'lib.BulletTrack.github_io'
local Source=require 'lib.BulletTrack.github_source'
local Codec=require 'lib.BulletTrack.obs_codec'
local Agenda={};Agenda.__index=Agenda
function Agenda.new(ui,encode,options)
 options=options or{}
 return setmetatable({ui=ui,encode=encode,root=options.root or((os.getenv('LOCALAPPDATA')or'.')..'\\AdminGT\\Agenda'),
  window=ui.ImBool(true),cursor=false,expanded=false,enabled=false,filter='CF',day=nil,done={},
  status='Aguardando sincronizacao.',now=options.now or os.time,getActive=options.getActive or function()end,action=options.action or function()end},Agenda)
end
function Agenda:init()
 if self.ready then return end;Remote.mkdir(self.root)
 self.done=Codec.read(self.root..'\\concluidos.txt')or{}
 local settings=Codec.read(self.root..'\\settings.txt')or{};self.window.v=settings.visible~='0'
 local body=Remote.read(self.root..'\\agenda.json');local data=Remote.json(body)
 if data then self.data=Schedule.validate(data)end
 if self.data then self.status='Agenda em cache; verificando atualizacoes.'end
 self.ready=true
end
function Agenda:setEnabled(value)self.enabled=value==true;if self.enabled then self:init()else self.cursor=false end end
function Agenda:isOpen()return self.enabled and self.window.v and self.cursor end
function Agenda:open(expanded)
 self:init();self.window.v=true;self.cursor=expanded==true or not self.cursor
 if expanded then self.expanded=true;self.layoutChanged=true end
 Codec.atomic(self.root..'\\settings.txt',{visible='1'})
end
function Agenda:refresh()
 if self.job then return end
 self.job=Remote.start(Source.agenda,262144);self.lastFetch=self.now()
 self.status=self.job and 'Sincronizando agenda...'or'Falha ao iniciar a consulta; cache preservado.'
end
function Agenda:markFinished(id)
 if not id then return true end
 self.done[id]='1';return Codec.atomic(self.root..'\\concluidos.txt',self.done)
end
function Agenda:process()
 if not self.enabled then return end
 local now=self.now()
 if not self.job and(not self.lastFetch or now-self.lastFetch>=600)then self:refresh()end
 if self.job then
  local finished,body=Remote.poll(self.job,262144)
  if finished then
   self.job=nil;local data=Remote.json(body);local valid=data and Schedule.validate(data)
   if valid then
    if Remote.write(self.root..'\\agenda.json',body)then self.data=valid;self.status='Agenda sincronizada pelo GitHub.'
    else self.status='Falha ao guardar agenda; cache anterior preservado.'end
   else self.status='Agenda indisponivel ou invalida; usando o ultimo cache.'end
  end
 end
 if self.request then local request=self.request;self.request=nil;self.action(request.stage,request.event)end
end
function Agenda:update()
 local ok=pcall(self.process,self)
 if not ok then self.request=nil;self.status='Falha na agenda; ultima lista preservada.'end
end
function Agenda:selected()
 if not self.data then return nil end
 for _,e in ipairs(self.data.events)do if e.id==self.selectedId then return e end end
 local active=self.getActive()
 for _,e in ipairs(self.data.events)do if active and active.agendaId==e.id then self.selectedId=e.id;return e end end
 local current,nextEvent=Schedule.current(self.data,self.now(),self.done,active)
 local choice=current or nextEvent
 if choice then self.selectedId=choice.id end;return choice
end
function Agenda:matches(event,selected)
 return event and selected and(event.agendaId==selected.id or(event.kind==selected.kind and event.teamA==selected.teamA and event.teamB==selected.teamB and Schedule.day(event.time)==selected.date))
end
function Agenda:permissions(selected)
 local active,busy=self.getActive();local today=Schedule.day(self.now())
 return selected and selected.date==today and not self.done[selected.id]and not active and not busy,
  self:matches(active,selected)and not busy
end
function Agenda:buttons(selected,small)
 local ui=self.ui;local start,finish=self:permissions(selected)
 local function button(label,allowed,color)
  ui.PushStyleColor(ui.Col.Button,ui.ImVec4(unpack(allowed and color or{0.20,0.22,0.25,1})))
  local click=ui.Button(label,ui.ImVec2(small and 74 or 120,small and 27 or 32));ui.PopStyleColor()
  return click and allowed and self.cursor
 end
 if button('INICIO',start,{0.10,0.46,0.24,1})then self.request={stage='start',event=selected}end
 ui.SameLine()
 if button('FIM',finish,{0.68,0.22,0.19,1})then self.request={stage='finish',event=selected}end
 if not small then
  ui.SameLine()
  if button('Cancelar',finish,{0.45,0.33,0.15,1})then self.request={stage='cancel',event=selected}end
 end
end
function Agenda:draw()
 if not self.enabled or not self.window.v then return end
 local ui,e=self.ui,self.encode;local width,height=getScreenResolution()
 local compact=not self.expanded
 local w=compact and math.min(330,math.max(280,width*0.22))or math.min(720,width*0.85)
 local h=compact and 182 or math.min(510,height*0.82)
 ui.SetNextWindowSize(ui.ImVec2(w,h),ui.Cond.Always)
 local x=compact and math.max(8,width-w-math.max(140,width*0.15)-36)or(width-w-22)
 ui.SetNextWindowPos(ui.ImVec2(x,math.max(8,math.min(height-h-20,height*0.27))),self.layoutChanged and ui.Cond.Always or ui.Cond.FirstUseEver)
 self.layoutChanged=false
 ui.PushStyleColor(ui.Col.WindowBg,ui.ImVec4(0.055,0.065,0.08,0.94))
 ui.PushStyleColor(ui.Col.TitleBgActive,ui.ImVec4(0.25,0.22,0.04,1))
 local flags=ui.WindowFlags.NoResize+ui.WindowFlags.NoCollapse
 if not self.cursor then flags=flags+ui.WindowFlags.NoInputs+ui.WindowFlags.NoFocusOnAppearing end
 local visible=ui.Begin('AdminGT | Agenda CF',self.window,flags)
 if visible then
  local current,nextEvent,simultaneous=Schedule.current(self.data,self.now(),self.done,self.getActive())
  local function summary(label,event,color)
   ui.TextColored(ui.ImVec4(unpack(color)),e(label));ui.SameLine()
   ui.TextUnformatted(e(event and(event.time..'  '..event.teamA..' x '..event.teamB)or'--'))
  end
  summary(simultaneous>0 and('Atual +'..simultaneous..':')or'Atual:',current,{1,0.84,0.1,1});summary('Proximo:',nextEvent,{0.25,0.84,0.91,1})
  ui.Separator()
  local selected=self:selected()
  if compact then
   local active=self.getActive();selected=current or nextEvent
   if active and self.data then for _,item in ipairs(self.data.events)do if self:matches(active,item)then selected=item;break end end end
   self.selectedId=selected and selected.id or nil
  end
  if not compact then
   ui.TextUnformatted(e('Horario de Brasilia | '..Schedule.day(self.now())))
   for _,filter in ipairs({'CF','X5','CAMP','TODOS'})do
    if ui.SmallButton(filter..'##tipo')then self.filter=filter;self.selectedId=nil end;ui.SameLine()
   end
   ui.NewLine()
   if ui.SmallButton('Hoje')then self.day=nil end;ui.SameLine()
   if ui.SmallButton('Semana')then self.day='all'end
   ui.BeginChild('lista_cf',ui.ImVec2(0,math.max(55,h-330)),true)
   local count=0
   if self.data then for _,item in ipairs(self.data.events)do
    if(self.day=='all'or item.date==Schedule.day(self.now()))and(self.filter=='TODOS'or self.filter==item.kind)then
     count=count+1
     local label=(self.day=='all'and(item.date:sub(9,10)..'/'..item.date:sub(6,7)..' ')or'')..item.time..' | '..item.teamA..' x '..item.teamB
     if ui.Selectable(e(label)..'##'..item.id,self.selectedId==item.id)then self.selectedId=item.id;selected=item end
     ui.TextDisabled(e(item.competition..(self.done[item.id]and' | Concluido por voce'or'')))
    end
   end end
   if count==0 then ui.TextUnformatted('Nenhum confronto neste filtro.')end
   ui.EndChild()
   ui.TextUnformatted(e(selected and('Selecionado: '..selected.teamA..' x '..selected.teamB..' | '..selected.time)or'Selecione um confronto.'))
  end
  local active,busy=self.getActive()
  if active then ui.TextDisabled(e('Aberto: '..active.teamA..' x '..active.teamB))
  elseif busy then ui.TextDisabled('Aguarde o print...')
  else ui.TextDisabled(current and'Horario previsto; confirme o inicio.'or'Sem CF previsto agora.')end
  self:buttons(selected,compact)
  ui.SameLine()
  if ui.SmallButton(compact and'Expandir >'or'< Recolher')then self.expanded=compact;self.layoutChanged=true end
  if not compact then
   if ui.SmallButton('Atualizar agenda')then self:refresh()end
   ui.SameLine();if ui.SmallButton('Soltar cursor')then self.cursor=false end
   ui.PushTextWrapPos(0);ui.TextDisabled(e(self.status));ui.PopTextWrapPos()
  else ui.TextDisabled('/agt cf: cursor | horarios previstos')end
 end
 ui.End();ui.PopStyleColor(2)
 if not self.window.v then self.cursor=false;Codec.atomic(self.root..'\\settings.txt',{visible='0'})end
end
return Agenda
