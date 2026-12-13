local Schedule=require 'lib.BulletTrack.cf_schedule'
local Remote=require 'lib.BulletTrack.github_io'
local Source=require 'lib.BulletTrack.github_source'
local Codec=require 'lib.BulletTrack.obs_codec'
local Agenda={};Agenda.__index=Agenda
function Agenda.new(ui,encode,options)
 options=options or{}
 return setmetatable({ui=ui,encode=encode,root=options.root or((os.getenv('LOCALAPPDATA')or'.')..'\\AdminGT\\Agenda'),
  window=ui.ImBool(false),cursor=false,expanded=false,enabled=false,filter='CF',day=nil,done={},
  status='Aguardando sincronizacao.',now=options.now or os.time,getActive=options.getActive or function()end,action=options.action or function()end},Agenda)
end
function Agenda:init()
 if self.ready then return end;Remote.mkdir(self.root)
 self.done=Codec.read(self.root..'\\concluidos.txt')or{}
 local settings=Codec.read(self.root..'\\settings.txt')or{};self.settings=settings;self.window.v=settings.visible=='1'
 local body=Remote.read(self.root..'\\agenda.json');local data=Remote.json(body)
 if data then self.data=Schedule.validate(data)end
 if self.data then self.status='Agenda em cache; verificando atualizacoes.'end
 self.ready=true
end
function Agenda:setEnabled(value)self.enabled=value==true;if self.enabled then self:init()else self.cursor=false end end
function Agenda:isOpen()return self.enabled and self.window.v and self.cursor end
function Agenda:saveSettings(changes)
 local values={};for key,value in pairs(self.settings or{})do values[key]=value end
 for key,value in pairs(changes)do values[key]=value end
 local ok,saved=pcall(Codec.atomic,self.root..'\\settings.txt',values)
 if not ok or not saved then self.status='Falha ao salvar a posicao ou visibilidade da agenda.';return false end
 self.settings=values;return true
end
function Agenda:setCursor(value)self.cursor=self.enabled and self.window.v and value==true end
function Agenda:open(expanded)
 self:init();local previous=self.window.v;self.window.v=true
 if expanded~=nil then self.expanded=expanded==true;self.layoutChanged=true end
 if not self:saveSettings({visible='1'})then self.window.v=previous end
end
function Agenda:toggle()
 self:init();local previous=self.window.v;self.window.v=not previous
 if not self:saveSettings({visible=self.window.v and'1'or'0'})then self.window.v=previous end
 if not self.window.v then self.cursor=false end
 return self.window.v
end
local function agendaPercent(value,fallback)
 value=tonumber(value)
 if not value or value~=value or math.abs(value)==math.huge then return fallback end
 return math.max(0,math.min(100,value))
end
function Agenda:position(width,height,w,h)
 local defaultX=self.expanded and(width-w-22)or math.max(8,width-w-math.max(280,width*0.23)-36)
 local defaultY=math.max(8,math.min(height-h-20,height*0.27))
 local prefix=self.expanded and'expanded'or'compact'
 local settings=self.settings or{}
 local x=settings[prefix..'X']and(8+math.max(0,width-w-16)*agendaPercent(settings[prefix..'X'],100)/100)or defaultX
 local y=settings[prefix..'Y']and(8+math.max(0,height-h-16)*agendaPercent(settings[prefix..'Y'],27)/100)or defaultY
 return math.max(8,math.min(width-w-8,x)),math.max(8,math.min(height-h-8,y))
end
function Agenda:savePosition(x,y,width,height,w,h)
 local prefix=self.expanded and'expanded'or'compact'
 local horizontal,vertical=math.max(0,width-w-16),math.max(0,height-h-16)
 local values={}
 values[prefix..'X']=tostring(horizontal>0 and agendaPercent((x-8)*100/horizontal,100)or 0)
 values[prefix..'Y']=tostring(vertical>0 and agendaPercent((y-8)*100/vertical,27)or 0)
 if not self:saveSettings(values)then self.layoutChanged=true;return false end
 return true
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

 if not self.job and(not self.lastFetch or now-self.lastFetch>=600)then
  self:refresh()
 end

 if self.job then
  local finished,body,code=Remote.poll(self.job,262144)

  if finished then
   self.job=nil

   if not body then
    self.status='Falha no download. Codigo curl: '..tostring(code)
   else
    local data=Remote.json(body)

    if not data then
     self.status='Resposta do GitHub nao e JSON valido.'
    else
     local valid,err=Schedule.validate(data)

     if not valid then
      self.status='Agenda rejeitada: '..tostring(err)
     elseif Remote.write(self.root..'\\agenda.json',body)then
      self.data=valid
      self.status='Agenda sincronizada pelo GitHub.'
     else
      self.status='Falha ao guardar agenda; cache anterior preservado.'
     end
    end
   end
  end
 end

 if self.request then
  local request=self.request
  self.request=nil
  self.action(request.stage,request.event)
 end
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
 local x,y=self:position(width,height,w,h)
 local resize=self.screenWidth~=width or self.screenHeight~=height
 ui.SetNextWindowPos(ui.ImVec2(x,y),(self.layoutChanged or resize)and ui.Cond.Always or ui.Cond.FirstUseEver)
 self.layoutChanged=false;self.screenWidth,self.screenHeight=width,height
 self.bounds={x=x,y=y,w=w,h=h}
 ui.PushStyleColor(ui.Col.WindowBg,ui.ImVec4(0.055,0.065,0.08,0.94))
 ui.PushStyleColor(ui.Col.TitleBgActive,ui.ImVec4(0.25,0.22,0.04,1))
 local flags=ui.WindowFlags.NoResize+ui.WindowFlags.NoCollapse+(ui.WindowFlags.NoSavedSettings or 0)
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
   ui.SameLine();if ui.SmallButton('Soltar cursor')then if self.onReleaseCursor then self.onReleaseCursor()else self.cursor=false end end
   ui.PushTextWrapPos(0);ui.TextDisabled(e(self.status));ui.PopTextWrapPos()
  else ui.TextDisabled('/agt cf: mostrar/ocultar | X: cursor')end
 end
 if ui.GetWindowPos then
  local pos=ui.GetWindowPos();self.bounds={x=pos.x,y=pos.y,w=w,h=h}
  local down=ui.IsMouseDown(0)
  local mouse=ui.GetMousePos()
  if self.cursor and(not ui.IsWindowHovered or ui.IsWindowHovered())and down and not self.mouseDown and mouse.x>=pos.x and mouse.x<=pos.x+w and mouse.y>=pos.y and mouse.y<=pos.y+28 then self.dragging=true end
  if self.dragging and not down then
   self.dragging=false
   local bx=math.max(8,math.min(width-w-8,pos.x));local by=math.max(8,math.min(height-h-8,pos.y))
   self:savePosition(bx,by,width,height,w,h);self.layoutChanged=true
  end
  self.mouseDown=down
 end
 ui.End();ui.PopStyleColor(2)
 if not self.window.v then
  self.cursor=false
  if not self:saveSettings({visible='0'})then self.window.v=true end
 end
end
-- Refereeing lives in this distributed panel module to preserve the Lua updater path contract.
local Referee={};Referee.__index=Referee
local CBF_DIALOG=23818
local refereeActions={teams=true,score=true,city=true,ball_here=true,ball_middle=true,
 pi_a=true,pi_b=true,yellow=true,red=true,warning=true,goal_a=true,goal_b=true,finish=true,summary=true,cancelSummary=true,log=true,resume=true,dropPending=true}
local function refereeText(value,limit)
 if type(value)~='string' or value:find('[%c/\\{}|]')then return nil end
 value=value:match('^%s*(.-)%s*$'):gsub('%s+',' ')
 if value==''or #value>(limit or 20)then return nil end
 return value
end
local function refereeScore(value)
 value=tonumber(value)
 return value and value==value and value>=0 and value<=99 and value%1==0 and value or nil
end
local function refereeCopy(value)
 local result={};for key,item in pairs(value)do result[key]=item end;return result
end
function Agenda.newReferee(options)
 options=options or{}
 return setmetatable({ui=options.ui,encode=options.encode or tostring,
  root=options.root or((os.getenv('LOCALAPPDATA')or'.')..'\\AdminGT\\CBF'),
  read=options.read or Codec.read,store=options.store or Codec.atomic,append=options.append or Codec.append,
  mkdir=options.mkdir or Remote.mkdir,initialRows=options.history,
  send=options.send or sampSendChat,lookup=options.lookup or function(id)
   if sampIsPlayerConnected(id)then return sampGetPlayerNickname(id)end
  end,
  message=options.message or function()end,canUse=options.canUse or function()return true end,
  beforeDialog=options.beforeDialog or function()end,
  showDialog=options.showDialog or function(caption,text,style)
   sampShowDialog(CBF_DIALOG,caption,text,'Confirmar','Cancelar',style)
  end,
  pollDialog=options.pollDialog or function()return sampHasDialogRespond(CBF_DIALOG)end,
  dialogId=options.dialogId or function()return sampIsDialogActive()and sampGetCurrentDialogId()or nil end,
  clock=options.clock or Codec.tick,now=options.now or os.time,
  logWindow=options.ui.ImBool(false),rows={},state={teamA='',teamB='',scoreA=0,scoreB=0,city='ls',match='',sequence=0,finished='0',endedAt='',statsRevision='1',summaryPending='0',summaryIndex='0'},
  status='Defina as torcidas para iniciar.'},Referee)
end
function Referee:notice(text)self.status=text;self.message(text);return false end
function Referee:init()
 if self.ready then return true end
 local ok=pcall(self.mkdir,self.root)
 if not ok then return self:notice('Falha ao criar a pasta de logs da CBF.')end
 self.statePath=self.root..'\\partida.ini'
 local readOk,data=pcall(self.read,self.statePath)
 if not readOk then return self:notice('Falha ao ler a partida da CBF.')end
 if type(data)=='table'then
  local a,b=refereeText(data.teamA),refereeText(data.teamB)
  if a and b and a:lower()~=b:lower()then self.state.teamA,self.state.teamB=a,b end
  self.state.scoreA,self.state.scoreB=refereeScore(data.scoreA)or 0,refereeScore(data.scoreB)or 0
  self.state.city=(data.city=='sf'or data.city=='lv')and data.city or'ls'
  self.state.match=tostring(data.match or''):sub(1,80)
  self.state.finished=data.finished=='1'and'1'or'0';self.state.endedAt=tostring(data.endedAt or''):sub(1,32)
  self:restoreStats(data)
  local seq=tonumber(data.sequence)or 0
  if seq~=seq or math.abs(seq)==math.huge then seq=0 end
  self.state.sequence=math.max(0,math.min(999999999,math.floor(seq)))
  for key,value in pairs(data)do
   if key:match('^yellow_%x+$')and #key<=55 then self.state[key]=math.min(2,refereeScore(value)or 0)
   elseif key:match('^expelled_%x+$')and #key<=57 then self.state[key]=value=='1'and'1'or'0'end
  end
  for _,key in ipairs({'expulsion1','expulsion2','expulsionId','expulsionNick'})do self.state[key]=tostring(data[key]or''):sub(1,127)end
  if self.state.expulsion1~=''then self.queueHeld=true;self.status='Expulsao pendente. Confira o LOG e use Retomar expulsao; nenhum reenvio automatico.'end
  if self.queueHeld then self.status='Expulsao pendente. Confira o LOG e use Retomar expulsao; nenhum reenvio automatico.'
  elseif data.pending and data.pending~=''then self.status='Acao anterior sem conclusao local. Confira o placar e o LOG antes de repetir.'
  else self.status=self.state.finished=='1'and'Jogo encerrado. Resultado preservado; defina os times para uma nova partida.'or self.state.teamA~=''and'Partida local restaurada.'or self.status end
 end
 local migrate=self.state.statsRevision~='1'
 if self.initialRows then
  self.rows=self.initialRows
  if migrate then for _,row in ipairs(self.rows)do if row.match==self.state.match and row.stage=='ENVIADO'then self:accumulate(self.state,row.kind,row.command,row.detail)end end end
 else self:loadRows(migrate)end
 if migrate then
  self:recoverCardStats();self.state.statsRevision='1'
  self.dirty=not self:_save(self.state)
 end
 if self.state.summaryPending=='1'then self.status='Resumo pendente; confira o LOG e use Retomar resumo.'end
 self.ready=true;return true
end
function Referee:logPath()return self.root..'\\CBF-'..os.date('%Y-%m-%d',self.now())..'.log'end
function Referee:_record(stage,kind,command,candidate,detail)
 local row={at=os.date('%d/%m/%Y %H:%M:%S',self.now()),stage=stage,kind=kind,command=command or'',
  match=candidate.match or'',teamA=candidate.teamA,teamB=candidate.teamB,
  scoreA=tostring(candidate.scoreA),scoreB=tostring(candidate.scoreB),sequence=tostring(candidate.sequence),detail=detail or'',finished=candidate.finished or'0',endedAt=candidate.endedAt or''}
 local ok,written=pcall(self.append,self:logPath(),row)
 if not ok or not written then return false end
 if stage~='PREPARADO'then
  self.rows[#self.rows+1]=row;if #self.rows>100 then table.remove(self.rows,1)end
 end
 return true
end
function Referee:_save(state)
 if #Codec.pack(state)>65535 then return false end
 local ok,saved=pcall(self.store,self.statePath,state);return ok and saved and true or false
end
function Referee:configured()return self.state.teamA~=''and self.state.teamB~=''end
function Referee:active()return self:configured()and self.state.finished~='1'end
function Referee:commit(kind,command,changes,detail)
 if not self.canUse()then return self:notice('Ative o modo CBF e conecte ao servidor antes de usar esta acao.')end
 if not self:init()then return false end
 if kind=='ENCERRAMENTO'and self.state.expulsion1 and self.state.expulsion1~=''then return self:notice('Conclua ou cancele a expulsao pendente antes de encerrar o jogo.')end
 if self.state.finished=='1'and kind~='TIMES'and kind~='BOLA'and kind~='ESTADIO'then return self:notice('O jogo ja foi encerrado. Defina os times para iniciar outra partida.')end
 if command and(#command>127 or command:find('[\r\n]'))then return self:notice('Comando longo demais. Use siglas menores para as torcidas.')end
 if command and self.lastCommand==command and Codec.elapsed(self.clock(),self.lastCommandAt)<500 then return false end
 local old=refereeCopy(self.state);local nextState=refereeCopy(old)
 if kind=='TIMES'then
  for key in pairs(nextState)do if key:match('^yellow_')or key:match('^expelled_')or key:match('^stat_')or key:match('^name_')then nextState[key]=nil end end
  nextState.finished='0';nextState.endedAt='';nextState.statsRevision='1';nextState.summaryPartial='0'
  nextState.summaryPending='0';nextState.summaryIndex='0';nextState.summaryUncertain=''
  if old.summaryPending=='1'then detail=(detail or'')..' Resumo anterior interrompido pela nova partida.'end
 end
 for key,value in pairs(changes or{})do nextState[key]=value end
 self:accumulate(nextState,kind,command,detail)
 if kind=='ENCERRAMENTO'then nextState.summaryPending='1';nextState.summaryIndex='1';nextState.summaryUncertain=''end
 nextState.sequence=old.sequence+1;nextState.pending=command or kind
 if self.sharedCommit and not self.sharedApplying and kind~='ESTADIO'and kind~='BOLA'and kind~='PI'then
  self.sharedPending=true;local approvedChanges=refereeCopy(changes or{});local completed=false
  local function done(result)
   if completed then return end;completed=true;self.sharedPending=false
   if not result.ok then self.sharedRequest=nil;self:notice('Acao nao confirmada na API: '..tostring(result.code or'falha'));return end
   self.sharedApplying=true;local ok=self:commit(kind,command,approvedChanges,detail);self.sharedApplying=false
   if ok then self.sharedRevision=result.revision end
   if self.sharedResult then self.sharedResult(ok)end
  end
  local ok,accepted,reason=pcall(self.sharedCommit,kind,command,nextState,detail,done,approvedChanges)
  if not ok or not accepted then
   completed=true;self.sharedPending=false
   if not ok then
    print('[AdminGT CBF] Falha ao preparar sincronizacao: '..tostring(accepted))
    self:_record('FALHA','SINCRONIZACAO',nil,old,'Erro interno ao preparar a acao; nenhum comando enviado.')
    return self:notice('Erro ao preparar a sincronizacao CBF. Veja moonloader.log.')
   end
   return self:notice(reason or'Nao foi possivel sincronizar a acao CBF.')
  end
  return true
 end
 if not self:_record('PREPARADO',kind,command,nextState,detail)then return self:notice('LOG indisponivel. Nenhum comando foi enviado.')end
 if not self:_save(nextState)then
  self:_record('FALHA',kind,command,old,'Falha ao salvar a partida; nenhum envio.')
  return self:notice('Falha ao salvar a partida. Nenhum comando foi enviado.')
 end
 if command then
  local ok,sent=pcall(self.send,command)
  if not ok or sent==false then
   self.state=old;self.dirty=not self:_save(old)
   self:_record('FALHA',kind,command,old,'Falha no envio local.')
   return self:notice('Falha no envio. Placar local anterior preservado; confira o LOG.')
  end
  self.lastCommand,self.lastCommandAt=command,self.clock()
 end
 nextState.pending='';self.state=nextState;self.dirty=not self:_save(nextState)
 local recorded=self:_record(command and'ENVIADO'or'SALVO',kind,command,nextState,detail)
 self.status=command and'Comando enviado; confira o retorno do servidor.'or'Partida local atualizada.'
 if kind=='ENCERRAMENTO'then self.status='Jogo encerrado. Placar e cartoes preservados no LOG. Defina os times para uma nova partida.'end
 if self.dirty or not recorded then self.status=self.status..' Falha ao concluir a gravacao local; confira o LOG.'end
 self.message(self.status)
 if kind=='ENCERRAMENTO'then self:queueSummary()
 elseif kind=='TIMES'then self.summaryQueue=nil;self.summaryHeld=false end
 return true
end
function Referee:cancel()
 self.pendingAction=nil;self.dialog=nil;self.nextDialog=nil
end
function Referee:busy()return self.sharedPending==true or self.pendingAction~=nil or self.dialog~=nil or self.nextDialog~=nil end
function Referee:request(action)
 if not refereeActions[action]or self:busy()then return false end
 if self.state.expulsion1 and self.state.expulsion1~=''and action~='resume'and action~='dropPending'and action~='log'then return self:notice('Conclua a expulsao pendente antes de outra acao.')end
 if not self.canUse()then return self:notice('Esta acao esta disponivel no modo CBF.')end
 if self.state.finished=='1'and action~='teams'and action~='log'and action~='city'and action~='ball_here'and action~='ball_middle'and action~='summary'and action~='cancelSummary'then return self:notice('O jogo ja foi encerrado. Defina os times para iniciar outra partida.')end
 self.pendingAction=action;return true
end
function Referee:show(stage,context,caption,text,style)
 self.nextDialog={stage=stage,context=context or{},caption=caption,text=text,style=style}
end
function Referee:player(input)
 if type(input)~='string'or not input:match('^%s*%d+%s*$')then return nil end
 local id=tonumber(input);if not id or id<0 or id>1003 then return nil end
 local ok,nick=pcall(self.lookup,id)
 nick=ok and refereeText(nick,24)or nil
 return nick and{id=id,nickname=nick}or nil
end
function Referee:commandFor(context)
 local state=self.state;local team=context.side=='a'and state.teamA or state.teamB
 if context.kind=='warning'then return '/cb ADVERTENCIA '..context.nickname,{}end
 if context.kind=='yellow'or context.kind=='red'then
  local key=context.nickname:lower():gsub('.',function(char)return string.format('%02x',char:byte())end)
  if state['expelled_'..key]=='1'then return nil,'O jogador ja foi expulso nesta partida.'end
  local yellow=tonumber(state['yellow_'..key])or 0
  local changes={}
  if context.kind=='yellow'then yellow=math.min(2,yellow+1);changes['yellow_'..key]=yellow end
  if context.kind=='red'or yellow>=2 then
   changes['expelled_'..key]='1'
   changes.expulsion1='/asaycbf '..context.nickname..' - '..team..' EXPULSO ('..(context.kind=='red'and'CARTAO VERMELHO'or'2 CARTOES AMARELOS')..').'
   changes.expulsion2='/spawn '..context.id..' jogador expulso'
   changes.expulsionId=tostring(context.id);changes.expulsionNick=context.nickname
  end
  return '/cb CARTAO '..(context.kind=='yellow'and'AMARELO'or'VERMELHO')..' '..context.nickname..' - '..team,changes
 end
 local a,b=state.scoreA,state.scoreB
 if context.side=='a'then a=a+1 else b=b+1 end
 if a>99 or b>99 then return nil end
 return string.format('/asaycbf GOL %s - %s. PLACAR %s [%d]X[%d] %s',context.nickname,team,state.teamA,a,b,state.teamB),{scoreA=a,scoreB=b}
end
function Referee:start(action)
 if action=='log'then self.logWindow.v=not self.logWindow.v;return end
 if action=='finish'then
  if not self:active()then self:notice('Nenhuma partida em andamento.');return end
  self:show('finish',{match=self.state.match,scoreA=self.state.scoreA,scoreB=self.state.scoreB},'CBF | Encerrar jogo',
   self.state.teamA..' ['..self.state.scoreA..']X['..self.state.scoreB..'] '..self.state.teamB..'\n\nEncerrar a partida e anunciar o placar final no /asaycbf?\nO resultado e os cartoes permanecem no LOG.\nO resumo sera enviado com intervalo de 2 segundos.',0)
  return
 end
 if action=='summary'or action=='cancelSummary'then
  if self.state.finished~='1'or not self:configured()then self:notice('Encerre a partida antes de enviar o resumo.');return end
  if action=='cancelSummary'and self.state.summaryPending~='1'then self:notice('Nenhum resumo pendente.');return end
  local text=action=='cancelSummary'and'Cancelar as mensagens restantes do resumo?'or(self.state.summaryPending=='1'and'Retomar o resumo a partir da mensagem '..self.state.summaryIndex..'? Confira o ultimo envio no LOG.'or'Reenviar o resumo completo da partida?')
  self:show(action,{},'CBF | Resumo da partida',text,0);return
 end
 if action=='resume'or action=='dropPending'then
  if not self.state.expulsion1 or self.state.expulsion1==''then self:notice('Nenhuma expulsao pendente.');return end
  self:show(action,{},'CBF | Expulsao pendente',action=='resume'and('Confira se o cartao foi aplicado no servidor.\nRetomar os comandos restantes?\n'..self.state.expulsion1..'\n'..self.state.expulsion2)or'Cancelar os comandos restantes? O cartao permanece no historico.',0);return
 end
 if action=='teams'then self:show('teamA',{},'CBF | Torcida A','Nome ou sigla da Torcida A (ate 20 caracteres).\nDefinir novas torcidas zera o placar local.',1);return end
 if action=='city'then self:show('city',{},'CBF | Estadio','Los Santos (LS)\nSan Fierro (SF)\nLas Venturas (LV)',2);return end
 if action=='ball_here'or action=='ball_middle'then
  self:commit('BOLA','/bola '..self.state.city..' '..(action=='ball_here'and'aqui'or'meio'));return
 end
 if action=='warning'then self:show('player',{kind='warning'},'CBF | Advertencia','Informe apenas o ID do jogador.',1);return end
 if not self:configured()then self:notice('Defina primeiro a Torcida A e a Torcida B.');return end
 if action=='score'then self:show('score',{},'CBF | Corrigir placar','Informe os gols da Torcida A e B, separados por espaco. Exemplo: 2 1\nEsta correcao nao anuncia um novo gol.',1);return end
 if action=='pi_a'or action=='pi_b'then
  local team=action=='pi_a'and self.state.teamA or self.state.teamB
  self:commit('PI','/cb PI '..team);return
 end
 if action=='yellow'or action=='red'then
  self:show('side',{kind=action},'CBF | Time do cartao',self.state.teamA..' (A)\n'..self.state.teamB..' (B)',2)
 else
  self:show('player',{kind='goal',side=action=='goal_a'and'a'or'b'},'CBF | Autor do gol','Informe apenas o ID do jogador que marcou.',1)
 end
end
function Referee:respond(dialog,list,input)
 local context=dialog.context
 if dialog.stage=='finish'then
  if not self:active()or context.match~=self.state.match or context.scoreA~=self.state.scoreA or context.scoreB~=self.state.scoreB then self:notice('Os dados da partida mudaram. Confira e confirme o encerramento novamente.');return end
  local command=string.format('/asaycbf FIM DE JOGO. PLACAR %s [%d]X[%d] %s',self.state.teamA,self.state.scoreA,self.state.scoreB,self.state.teamB)
  self:commit('ENCERRAMENTO',command,{finished='1',endedAt=os.date('%d/%m/%Y %H:%M:%S',self.now())})
 elseif dialog.stage=='summary'then
  if self.state.finished~='1'then return end
  if self.state.summaryPending=='1'then
   self.summaryQueue=self:summaryCommands();self.summaryMatch=self.state.match;self.summaryHeld=false;self.summaryLastAt=self.clock()
   self.state.summaryUncertain='';self.dirty=not self:_save(self.state)
   if self.dirty then self.summaryHeld=true;self:notice('Falha ao retomar o resumo.')end
  else self:queueSummary()end
 elseif dialog.stage=='cancelSummary'then self:cancelSummary('Envio do resumo cancelado pelo arbitro.')
 elseif dialog.stage=='resume'then self.queueHeld=false;self.lastCommandAt=self.clock();return
 elseif dialog.stage=='dropPending'then self:clearExpulsion('Cancelado pelo arbitro.');return
 elseif dialog.stage=='teamA'then
  local team=refereeText(input)
  if not team then self:notice('Torcida invalida: use de 1 a 20 caracteres, sem comandos ou quebras de linha.');return end
  self:show('teamB',{teamA=team},'CBF | Torcida B','Nome ou sigla da Torcida B (ate 20 caracteres).',1)
 elseif dialog.stage=='teamB'then
  local team=refereeText(input)
  if not team or team:lower()==context.teamA:lower()then self:notice('Informe duas torcidas diferentes e validas.');return end
  context.teamB=team
  self:show('confirmTeams',context,'CBF | Confirmar partida',context.teamA..' x '..team..'\nPlacar inicial: 0 x 0.\nConfirmar?',0)
 elseif dialog.stage=='confirmTeams'then
  self:commit('TIMES',nil,{teamA=context.teamA,teamB=context.teamB,scoreA=0,scoreB=0,match=tostring(self.now())..'-'..tostring(self.state.sequence+1)})
 elseif dialog.stage=='city'then
  local city=({[0]='ls',[1]='sf',[2]='lv'})[list]
  if city then self:commit('ESTADIO',nil,{city=city})end
 elseif dialog.stage=='score'then
  local a,b=tostring(input):match('^%s*(%d+)%s+[xX]?%s*(%d+)%s*$')
  if not a then a,b=tostring(input):match('^%s*(%d+)[xX](%d+)%s*$')end
  a,b=refereeScore(a),refereeScore(b)
  if not a or not b then self:notice('Placar invalido. Use dois numeros de 0 a 99, por exemplo 2 1.');return end
  self:commit('CORRECAO_PLACAR',nil,{scoreA=a,scoreB=b})
 elseif dialog.stage=='side'then
  if list~=0 and list~=1 then return end
  context.side=list==0 and'a'or'b'
  self:show('player',context,'CBF | Jogador do cartao','Informe apenas o ID do jogador.',1)
 elseif dialog.stage=='player'then
  local player=self:player(input)
  if not player then self:notice('ID invalido ou jogador desconectado. Nenhuma acao enviada.');return end
  context.id,context.nickname=player.id,player.nickname
  local command,changes=self:commandFor(context)
  if not command then self:notice(type(changes)=='string'and changes or'Placar fora do limite. Corrija o placar antes de registrar outro gol.');return end
  context.command=command
  self:show('confirmPlayer',context,'CBF | Confirmar acao',player.nickname..' [ID '..player.id..']\n'..command..(changes.expulsion1 and('\n\nEXPULSAO: '..changes.expulsion1..'\n'..changes.expulsion2)or'')..'\n\nConfirmar envio?',0)
 elseif dialog.stage=='confirmPlayer'then
  local player=self:player(tostring(context.id))
  if not player or player.nickname~=context.nickname then self:notice('O jogador saiu ou o ID mudou de dono. Acao cancelada.');return end
  local command,changes=self:commandFor(context)
  if command~=context.command then self:notice('Os dados da partida mudaram. Repita a acao para confirmar o placar correto.');return end
  self.queueHeld=false
  self:commit(context.kind=='goal'and'GOL'or context.kind=='warning'and'ADVERTENCIA'or context.kind=='yellow'and'CARTAO_AMARELO'or'CARTAO_VERMELHO',command,changes,'ID='..context.id..' | Nick='..context.nickname..' | Time='..tostring(context.side or'-'))
 end
end
function Referee:clearExpulsion(reason)
 self:_record('CANCELADO','EXPULSAO',self.state.expulsion1,self.state,reason)
 self.state.expulsion1='';self.state.expulsion2='';self.state.expulsionId='';self.state.expulsionNick=''
 self.queueHeld=false;self.dirty=not self:_save(self.state)
 self:notice(reason)
end
function Referee:sendExpulsion()
 if self.queueHeld or not self.state.expulsion1 or self.state.expulsion1==''then return end
 if self.lastCommandAt and Codec.elapsed(self.clock(),self.lastCommandAt)<800 then return end
 local player=self:player(self.state.expulsionId)
 if not player or player.nickname~=self.state.expulsionNick then self:clearExpulsion('Expulsao interrompida: o jogador saiu ou o ID mudou de dono.');return end
 local command=self.state.expulsion1
 if not self:_record('PREPARADO','EXPULSAO',command,self.state,'ID='..self.state.expulsionId..' | Nick='..self.state.expulsionNick)then self.queueHeld=true;self:notice('Falha no LOG. Expulsao pausada; confira os comandos restantes.');return end
 local ok,sent=pcall(self.send,command)
 if not ok or sent==false then self.queueHeld=true;self:_record('FALHA','EXPULSAO',command,self.state,'Falha no envio local.');self:notice('Expulsao pausada por falha no envio. Confira o LOG antes de retomar.');return end
 self.lastCommandAt=self.clock()
 local logged=self:_record('ENVIADO','EXPULSAO',command,self.state,'ID='..self.state.expulsionId..' | Nick='..self.state.expulsionNick)
 self.state.expulsion1=self.state.expulsion2 or'';self.state.expulsion2=''
 if self.state.expulsion1==''then self.state.expulsionId='';self.state.expulsionNick='';self.status='Expulsao enviada; confira a resposta do servidor.'end
 self.dirty=not self:_save(self.state)
 if self.dirty or not logged then self.queueHeld=true;self:notice('Falha ao concluir o LOG ou salvar a fila. Expulsao pausada; confira os comandos enviados.')end
end
function Referee:update()
 if self.dirty and(not self.retryAt or Codec.elapsed(self.clock(),self.retryAt)>1000)then self.retryAt=self.clock();self.dirty=not self:_save(self.state)end
 if not self.canUse()then self:cancel();if self.state.expulsion1 and self.state.expulsion1~=''then self.queueHeld=true end;if self.state.summaryPending=='1'then self.summaryHeld=true end;return end
 if not self:init()then self:cancel();return end
 if self.dialog then
  local current=self.dialogId()
  if current and current~=CBF_DIALOG then self:cancel();self:notice('Dialogo do servidor aberto; acao CBF cancelada.');return end
  local responded,button,list,input=self.pollDialog()
  if responded then
   local dialog=self.dialog;self.dialog=nil
   if button==1 then self:respond(dialog,list,input)else self:notice('Acao CBF cancelada. Nenhum comando enviado.')end
  elseif Codec.elapsed(self.clock(),self.dialog.at)>90000 then self:cancel();self:notice('Acao CBF cancelada por tempo esgotado.')end
 elseif self.pendingAction then local action=self.pendingAction;self.pendingAction=nil;self:start(action)end
 if self.nextDialog and not self.dialog then
  local nextDialog=self.nextDialog
  if self.dialogId()and self.dialogId()~=CBF_DIALOG then self:cancel();self:notice('Feche o dialogo do servidor antes de usar a CBF.');return end
  self.nextDialog=nil;self.beforeDialog()
  local ok,shown=pcall(self.showDialog,nextDialog.caption,nextDialog.text,nextDialog.style)
  if not ok or shown==false then self:cancel();self:notice('Falha ao abrir o dialogo da CBF.');return end
  nextDialog.at=self.clock();self.dialog=nextDialog
 end
 if not self:busy()then self:sendExpulsion();self:sendSummary()end
end
function Referee:recent(limit)
 local result={}
 for index=#self.rows,1,-1 do
  local row=self.rows[index]
  if row.match==self.state.match then result[#result+1]=row;if #result>=(limit or 2)then break end end
 end
 return result
end
function Referee:drawLog()
 if not self.logWindow.v then return end
 local ui=self.ui
 ui.SetNextWindowSize(ui.ImVec2(720,430),ui.Cond.FirstUseEver)
 local visible=ui.Begin('CBF | LOG de arbitragem',self.logWindow)
 if visible then
  ui.TextUnformatted(self.encode(self:logPath()))
  ui.TextUnformatted('ENVIADO indica envio local; confira o retorno do servidor.')
  ui.BeginChild('cbf_log_rows',ui.ImVec2(0,-25),true)
  ui.PushTextWrapPos(0)
  for _,row in ipairs(self.rows)do ui.TextUnformatted(self.encode(row.at..' ['..row.stage..'] '..row.kind..' | '..row.teamA..' ['..row.scoreA..']X['..row.scoreB..'] '..row.teamB..' | '..row.command..' '..row.detail))end
  ui.PopTextWrapPos();ui.EndChild()
 end
 ui.End()
end
local SUMMARY_PREFIX='/asaycbf '
local SUMMARY_INTERVAL=2000
local function summaryKey(nickname,side)
 return 'stat_'..(side=='a'and'a'or side=='b'and'b'or'x')..'_'..nickname:lower():gsub('.',function(char)return string.format('%02x',char:byte())end)
end
local function summaryEntry(key,value)
 local side,hex=key:match('^stat_([abx])_(%x+)$')
 if not side or #hex>48 or #hex%2~=0 then return nil end
 local nick=hex:gsub('%x%x',function(byte)return string.char(tonumber(byte,16))end)
 if not refereeText(nick,24)then return nil end
 local numbers={}
 for number in tostring(value):gmatch('[^,]+')do
  local n=tonumber(number)
  if not n or n~=n or n<0 or n>99999 or n%1~=0 then return nil end
  numbers[#numbers+1]=n
 end
 if #numbers~=5 then return nil end
 return {side=side,nickname=nick,hex=hex,values=numbers}
end
function Referee:statAdd(state,nickname,side,column,amount)
 nickname=refereeText(nickname,24);if not nickname then return end
 local key=summaryKey(nickname,side)
 local entry=summaryEntry(key,state[key]or'0,0,0,0,0')
 if not entry then return end
 entry.values[column]=math.min(99999,entry.values[column]+(amount or 1))
 state[key]=table.concat(entry.values,',')
 state['name_'..entry.hex]=nickname
end
function Referee:statTotal(state,nickname,column)
 local total=0
 for key,value in pairs(state)do
  if key:match('^stat_')then
   local entry=summaryEntry(key,value)
   if entry and entry.nickname==nickname:lower()then total=total+entry.values[column]end
  end
 end
 return total
end
function Referee:accumulate(state,kind,command,detail)
 local column=({GOL=1,CARTAO_AMARELO=2,CARTAO_VERMELHO=3,ADVERTENCIA=4,CARTAO_YELLOW=2,CARTAO_RED=3})[kind]
 if not column then return end
 local nickname=tostring(detail or''):match('Nick=(.-) | Time=')
 if not nickname then
  local pattern=column==1 and'^/asaycbf GOL (.-) %- 'or column==2 and'^/cb CARTAO AMARELO (.-) %- 'or column==3 and'^/cb CARTAO VERMELHO (.-) %- 'or'^/cb ADVERTENCIA (.+)$'
  nickname=tostring(command or''):match(pattern)
 end
 nickname=refereeText(nickname,24);if not nickname then return end
 local side=tostring(detail or''):match('Time=([ab])%s*$')
 if not side and column~=4 then
  local team=tostring(command or''):match(' %- (.-)%. PLACAR ')or tostring(command or''):match(' %- (.+)$')
  side=team==state.teamA and'a'or team==state.teamB and'b'or nil
 end
 self:statAdd(state,nickname,side,column)
 if(column==2 or column==3)and self:statTotal(state,nickname,5)==0
  and(self:statTotal(state,nickname,2)>=2 or self:statTotal(state,nickname,3)>0)then self:statAdd(state,nickname,side,5)end
end
function Referee:recoverCardStats()
 local original=refereeCopy(self.state)
 for key,value in pairs(original)do
  local hex=key:match('^yellow_(%x+)$')
  if hex and #hex%2==0 and #hex<=48 then
   local nick=hex:gsub('%x%x',function(byte)return string.char(tonumber(byte,16))end)
   local missing=(tonumber(value)or 0)-self:statTotal(self.state,nick,2)
   if missing>0 then self:statAdd(self.state,nick,nil,2,missing);self.state.summaryPartial='1'end
  end
 end
 for key,value in pairs(original)do
  local hex=key:match('^expelled_(%x+)$')
  if value=='1'and hex and #hex%2==0 and #hex<=48 then
   local nick=hex:gsub('%x%x',function(byte)return string.char(tonumber(byte,16))end)
   if self:statTotal(self.state,nick,5)==0 then self:statAdd(self.state,nick,nil,5);self.state.summaryPartial='1'end
   if(tonumber(self.state['yellow_'..hex])or 0)<2 and self:statTotal(self.state,nick,3)==0 then self:statAdd(self.state,nick,nil,3);self.state.summaryPartial='1'end
  end
 end
end
function Referee:summaryCommands()
 local state=self.state;local entries={};local totals={0,0,0,0,0}
 for key,value in pairs(state)do
  if key:match('^stat_')then
   local entry=summaryEntry(key,value)
   if entry then entry.display=refereeText(state['name_'..entry.hex],24)or entry.nickname;entries[#entries+1]=entry;for index=1,5 do totals[index]=totals[index]+entry.values[index]end end
  end
 end
 table.sort(entries,function(a,b)if a.nickname~=b.nickname then return a.nickname<b.nickname end;return a.side<b.side end)
 local commands={}
 local function pack(label,tokens)
  local current=label
  for _,token in ipairs(tokens)do
   local joined=current==label and current..token or current..', '..token
   if #SUMMARY_PREFIX+#joined>127 then
    if current~=label then commands[#commands+1]=SUMMARY_PREFIX..current end
    current=label..token
   else current=joined end
   assert(#SUMMARY_PREFIX+#current<=127,'Resumo excedeu o limite de caracteres')
  end
  if current~=label then commands[#commands+1]=SUMMARY_PREFIX..current end
 end
 local prefix=state.summaryPartial=='1'and'RESUMO (registros parciais): 'or'RESUMO: '
 pack(prefix,{'Gols '..(state.scoreA+state.scoreB),'Amarelos '..totals[2],'Vermelhos '..totals[3],'Advertencias '..totals[4],'Expulsos '..totals[5]})
 local labels={'Gols registrados','Amarelos','Vermelhos','Advertencias','Expulsos'}
 for column,label in ipairs(labels)do
  for _,side in ipairs({'a','b','x'})do
   local tokens={}
   for _,entry in ipairs(entries)do if entry.side==side and entry.values[column]>0 then tokens[#tokens+1]=entry.display..' ('..entry.values[column]..')'end end
   local team=side=='a'and state.teamA or side=='b'and state.teamB or nil
   pack(label..(team and' / '..team or'')..': ',tokens)
  end
 end
 -- Very large matches keep totals and direct the remaining detail to the local log.
 if #commands>80 then for index=#commands,81,-1 do commands[index]=nil end;commands[80]=SUMMARY_PREFIX..'Detalhes adicionais dos participantes no LOG da partida.'end
 return commands
end
function Referee:queueSummary()
 self.summaryQueue=self:summaryCommands();self.summaryMatch=self.state.match;self.summaryHeld=false
 self.state.summaryIndex='1';self.state.summaryPending='1';self.state.summaryUncertain=''
 self.summaryLastAt=self.clock()
 self.dirty=not self:_save(self.state)
 if self.dirty then self.summaryHeld=true;self:notice('Resumo pausado: falha ao salvar a fila de mensagens.')end
end
function Referee:cancelSummary(reason)
 self.summaryQueue=nil;self.summaryHeld=false
 self.state.summaryPending='0';self.state.summaryIndex='0';self.state.summaryUncertain=''
 self.dirty=not self:_save(self.state)
 self:_record('CANCELADO','RESUMO',nil,self.state,reason or'Cancelado pelo arbitro.')
end
function Referee:sendSummary()
 if self.state.summaryPending~='1'or self.summaryHeld or self:busy()then return end
 if Codec.elapsed(self.clock(),self.summaryLastAt or self.clock())<SUMMARY_INTERVAL then return end
 if self.lastCommandAt and Codec.elapsed(self.clock(),self.lastCommandAt)<SUMMARY_INTERVAL then return end
 if self.summaryMatch~=self.state.match or self.state.finished~='1'then self:cancelSummary('Partida alterada.');return end
 local index=tonumber(self.state.summaryIndex)or 1
 local command=self.summaryQueue and self.summaryQueue[index]
 if not command then self.state.summaryPending='0';self.dirty=not self:_save(self.state);return end
 if #command>127 or command:find('[\r\n]')then self.summaryHeld=true;self:notice('Resumo pausado: mensagem invalida.');return end
 local recorded=self:_record('PREPARADO','RESUMO',command,self.state,'Mensagem '..index..'/'..#self.summaryQueue)
 if not recorded then self.summaryHeld=true;self:notice('Resumo pausado: LOG indisponivel.');return end
 self.state.summaryUncertain=tostring(index)
 if not self:_save(self.state)then self.summaryHeld=true;self:notice('Resumo pausado: falha ao salvar antes do envio.');return end
 local ok,sent=pcall(self.send,command)
 if not ok or sent==false then
  self.summaryHeld=true;self.state.summaryUncertain=''
  self.dirty=not self:_save(self.state)
  self:_record('FALHA','RESUMO',command,self.state,'Falha no envio local; fila pausada.')
  self:notice('Falha no resumo. Confira o LOG e use Retomar resumo.');return
 end
 self.lastCommandAt,self.summaryLastAt=self.clock(),self.clock()
 local logged=self:_record('ENVIADO','RESUMO',command,self.state,'Mensagem '..index..'/'..#self.summaryQueue)
 self.state.summaryIndex=tostring(index+1);self.state.summaryUncertain=''
 if index>=#self.summaryQueue then self.state.summaryPending='0';self.summaryQueue=nil;self.status='Resumo da partida enviado.'end
 self.dirty=not self:_save(self.state)
 if self.dirty or not logged then self.summaryHeld=true;self:notice('Resumo pausado: confira a ultima mensagem no LOG antes de retomar.')end
end

function Referee:restoreStats(data)
 self.state.statsRevision=data.statsRevision=='1'and'1'or'0'
 self.state.summaryPartial=data.summaryPartial=='1'and'1'or'0'
 for key,value in pairs(data)do
  if key:match('^stat_')and summaryEntry(key,value)then self.state[key]=value
  elseif key:match('^name_%x+$')and #key<=53 and refereeText(value,24)then self.state[key]=value end
 end
 self.state.summaryPending=data.summaryPending=='1'and'1'or'0'
 local index=tonumber(data.summaryIndex)or 1
 if index~=index or math.abs(index)==math.huge then index=1 end
 self.state.summaryIndex=tostring(math.max(1,math.min(81,math.floor(index))))
 self.state.summaryUncertain=tostring(data.summaryUncertain or''):sub(1,5)
 if self.state.summaryPending=='1'then self.summaryHeld=true end
end
function Referee:loadRows(migrate)
 local paths={self:logPath()}
 if migrate then
  local start=tonumber(self.state.match:match('^(%d+)%-'))
  if start and start<=self.now()and self.now()-start<31*86400 then
   local first=os.date('*t',start);local last=os.date('*t',self.now())
   first.hour,first.min,first.sec=12,0,0;last.hour,last.min,last.sec=12,0,0
   local day=os.time(first);local stop=os.time(last);paths={}
   for offset=0,31 do
    if day>stop+3600 then break end
    paths[#paths+1]=self.root..'\\CBF-'..os.date('%Y-%m-%d',day)..'.log';day=day+86400
   end
  elseif self.state.match~=''then self.state.summaryPartial='1'end
 end
 for _,path in ipairs(paths)do
  local file=io.open(path,'rb')
  if file then
   if not migrate then local length=file:seek('end')or 0;file:seek('set',math.max(0,length-262144));if length>262144 then file:read('*l')end end
   for line in file:lines()do
    local row=Codec.unpack(line)
    if row and row.stage~='PREPARADO'and row.at and row.kind and row.command and row.detail and row.teamA and row.teamB and row.scoreA and row.scoreB then
     if migrate and row.match==self.state.match and row.stage=='ENVIADO'then self:accumulate(self.state,row.kind,row.command,row.detail)end
     self.rows[#self.rows+1]=row;if #self.rows>100 then table.remove(self.rows,1)end
    end
   end
   file:close()
  elseif migrate and self.state.match~=''then self.state.summaryPartial='1'end
 end
end

Agenda.Referee=Referee

return Agenda
