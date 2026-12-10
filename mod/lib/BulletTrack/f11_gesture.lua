local clock = require 'lib.BulletTrack.obs_codec'
local Gesture = {}
Gesture.__index = Gesture

local HOLD_MS = 350

function Gesture.new()
    return setmetatable({}, Gesture)
end

function Gesture:press()
    if not self.down then
        self.down = clock.tick()
        self.released = nil
        self.voice = false
        self.tapOnly = nil
    end
end

function Gesture:release()
    if self.down and not self.released then self.released = clock.tick() end
end

function Gesture:reset()
    self.down, self.released, self.voice, self.tapOnly = nil, nil, false, nil
end

function Gesture:update(allowed, voiceEnabled)
    if not allowed then self:reset(); return false, false end
    if not self.down then return false, false end
    if self.tapOnly == nil then self.tapOnly = not voiceEnabled end

    local elapsed = clock.elapsed(self.released or clock.tick(), self.down)
    if self.released then
        local tap = not self.voice and (elapsed < HOLD_MS or self.tapOnly)
        self:reset()
        return tap, false
    end
    if not self.voice and not self.tapOnly and voiceEnabled and elapsed >= HOLD_MS then
        self.voice = true
    end
    return false, self.voice and voiceEnabled
end

-- Bindings share this already-distributed input module so older updaters can
-- install the update without widening their allowlist of executable files.
local Bindings={};Bindings.__index=Bindings
local NUMPAD_ENTER=0x100D
local definitions={
 {'toggle','Ligar / desligar o mod',{0x2E,0}},
 {'tapa','Aplicar /tapa',{0x31,0x61},'admin'},
 {'slaprt','Aplicar /slaprt',{0x32,0x62},'admin'},
 {'notice','Avisar no @ que esta lendo RPT',{0x33,0x63},'admin'},
 {'antirt','Aplicar /antirt',{0x34,0x64},'admin'},
 {'slap','Aplicar /slap',{0x35,0x65},'admin'},
 {'testert','Aplicar /testert',{0x36,0x66},'admin'},
 {'ad','Aviso /ad com nick',{0x37,0x67},'admin'},
 {'countdown','Contagem /ad de 10 ate 0',{0x38,0x68},'admin'},
 {'vida','Aplicar /vida (confirmar duas vezes)',{0x39,0x69},'admin'},
 {'olhar','Olhar jogador selecionado',{0x30,0x60},'admin'},
 {'olharoff','Sair do /olhar',{0xBE,0x6E},'admin'},
 {'report','Proximo RPT / segurar: zerar fila',{0x6A,0},'admin'},
 {'event','Print e AD de inicio / fim',{0x6F,0},'admin'},
 {'ip','Consultar IP do jogador',{NUMPAD_ENTER,0},'admin'},
 {'media','Print / segurar para audio',{0x7A,0}},
 {'cursor','Cursor de notificacao / fechar imagem',{0x7B,0}},
 {'hudcursor','Cursor do painel (ligar / desligar)',{0x58,0}},
 {'cbf_warning','CBF: Advertencia',{97,49},'cbf',{112}},
 {'cbf_here','CBF: Bola aqui',{98,50},'cbf',{113}},
 {'cbf_middle','CBF: Bola meio',{99,51},'cbf',{114}},
 {'cbf_pi_a','CBF: PI A',{100,52},'cbf',{115}},
 {'cbf_pi_b','CBF: PI B',{101,53},'cbf',{116}},
 {'cbf_yellow','CBF: Amarelo',{102,54},'cbf',{117}},
 {'cbf_red','CBF: Vermelho',{103,55},'cbf',{118}},
 {'cbf_goal_a','CBF: Gol A',{104,56},'cbf',{119}},
 {'cbf_goal_b','CBF: Gol B',{105,57},'cbf',{120}},
 {'cbf_teams','CBF: Times',{96,48},'cbf',{121}},
}
local names={[0]='Sem tecla',[9]='Tab',[13]='Enter',[32]='Espaco',[33]='Page Up',[34]='Page Down',
 [35]='End',[36]='Home',[37]='Esquerda',[38]='Cima',[39]='Direita',[40]='Baixo',[45]='Insert',[46]='Delete',
 [106]='Numpad *',[107]='Numpad +',[109]='Numpad -',[110]='Numpad .',[111]='Numpad /',
 [186]=';',[187]='=',[188]=',',[189]='-',[190]='.',[191]='/',[192]='`',[219]='[',[220]='\\',[221]=']',[222]="'",[NUMPAD_ENTER]='Numpad Enter'}
function Bindings.keyName(code)
 if names[code]then return names[code]end
 if code>=48 and code<=90 then return string.char(code)end
 if code>=96 and code<=105 then return 'Numpad '..(code-96)end
 if code>=112 and code<=135 then return 'F'..(code-111)end
 return 'Tecla '..tostring(code)
end
local function validKey(code)
 return code==NUMPAD_ENTER or(type(code)=='number'and code%1==0 and code>=9 and code<=254 and code~=27
  and code~=16 and code~=17 and code~=18 and not(code>=160 and code<=165)and code~=91 and code~=92)
end
local function packed(pair)return tostring(pair[1]or 0)..','..tostring(pair[2]or 0)end
local function parse(value)
 if type(value)~='string'then return nil end
 local a,b=value:match('^(%d+),(%d+)$');a,b=tonumber(a),tonumber(b)
 if not a or not b or(a~=0 and not validKey(a))or(b~=0 and not validKey(b))or(a~=0 and a==b)then return nil end
 return {a,b}
end
function Gesture.newBindings()
 local self=setmetatable({entries={},byId={},pairs={},values={},eventDown={},pulse={},actionDown={},status='',context='admin'},Bindings)
 for _,def in ipairs(definitions)do self:add(def[1],def[2],def[3],def[5]or def[3],def[4])end
 return self
end
local function keyConflict(a,b)return not a.context or not b.context or a.context==b.context end
function Bindings:add(id,label,defaults,legacy,context)
 if self.byId[id]then return end
 local entry={id=id,label=label,defaults={defaults[1]or 0,defaults[2]or 0},legacy=legacy or defaults,context=context}
 self.entries[#self.entries+1]=entry;self.byId[id]=entry
end
function Bindings:load(values,extra)
 for _,entry in ipairs(extra or{})do self:add(entry.id,entry.label,entry.defaults,entry.legacy,entry.context or'admin')end
 self.values=type(values)=='table'and values or{}
 local used={}
 for _,entry in ipairs(self.entries)do
  local pair=parse(self.values[entry.id])or{unpack(entry.defaults)}
  for slot=1,2 do
   local code=pair[slot]
   if code~=0 then
    local conflict=false
    for _,owner in ipairs(used[code]or{})do if keyConflict(entry,owner)then conflict=true;break end end
    if conflict then pair[slot]=0 else used[code]=used[code]or{};used[code][#used[code]+1]=entry end
   end
  end
  self.pairs[entry.id]=pair;self.values[entry.id]=packed(pair)
 end
end
function Bindings:codes()
 local codes,seen={},{}
 for _,entry in ipairs(self.entries)do for _,code in ipairs(self.pairs[entry.id]or entry.defaults)do
  if code~=0 and not seen[code]then codes[#codes+1]=code;seen[code]=true end
 end end
 return codes
end
function Bindings:label(id)
 local pair=self.pairs[id]or{0,0};local a,b=pair[1],pair[2]
 if a==0 and b==0 then return 'Sem tecla'end
 if a==0 then return Bindings.keyName(b)end
 if b==0 then return Bindings.keyName(a)end
 return Bindings.keyName(a)..' / '..Bindings.keyName(b)
end
-- Compact labels are presentation only; saved key codes and input stay intact.
function Bindings:hudLabel(id)
 local function short(code)
  local name=Bindings.keyName(code)
  local result=name:gsub('^Numpad ','Num'):gsub('^Delete$','Del'):gsub('^Insert$','Ins'):gsub('^Page Up$','PgUp'):gsub('^Page Down$','PgDn')
  return result
 end
 local pair=self.pairs[id]or{0,0};local a,b=pair[1],pair[2]
 if a==0 and b==0 then return 'Sem tecla'end
 if a==0 then return short(b)end
 if b==0 then return short(a)end
 return short(a)..' / '..short(b)
end
function Bindings:resetInput()self.eventDown={};self.pulse={};self.actionDown={}end
function Bindings:setContext(context)
 context=context=='cbf'and'cbf'or'admin'
 if self.context==context then return false end
 self.context=context;self:resetInput();self.releaseContext=true;return true
end
function Bindings:down(id,state)
 local pair=self.pairs[id]or{0,0}
 return pair[1]~=0 and state[pair[1]]or pair[2]~=0 and state[pair[2]]or false
end
function Bindings:begin(id,slot)
 self.waiting={id=id,slot=slot};self.pending=nil
 self.status='Pressione a nova tecla. Esc cancela; Backspace remove.'
end
function Bindings:onMessage(msg,key,flags)
 local isDown=msg==0x100 or msg==0x104;local isUp=msg==0x101 or msg==0x105
 if not isDown and not isUp then return end
 if key==13 and math.floor(flags/0x1000000)%2==1 then key=NUMPAD_ENTER end
 local repeated=math.floor(flags/0x40000000)%2==1
 if self.waiting then
  if isDown and not repeated then
   if key==27 then self.waiting=nil;self.status='Alteracao cancelada.'
   elseif key==8 or validKey(key)then self.pending={id=self.waiting.id,slot=self.waiting.slot,code=key==8 and 0 or key};self.waiting=nil
   else self.status='Escolha uma tecla simples; Esc cancela.'end
  end
  return 'capture'
 end
 local before=self:down('media',self.eventDown)
 self.eventDown[key]=isDown
 if isDown and not repeated then self.pulse[key]=true end
 local after=self:down('media',self.eventDown)
 if not before and after then return 'media_down'elseif before and not after then return 'media_up'end
end
function Bindings:sample(physical,edge)
 local actual,edges={},{}
 for _,code in ipairs(self:codes())do
  if code==13 or code==NUMPAD_ENTER then actual[code]=self.eventDown[code]or false
  elseif physical then local value=physical(code);actual[code]=value==true or(type(value)=='number'and value~=0)
  else actual[code]=self.eventDown[code]or false;if edge then local value=edge(code);edges[code]=value==true or(type(value)=='number'and value~=0)end end
 end
 local pressed,held,any={},{},false
 for _,down in pairs(actual)do any=any or down end
 local releasing=self.releaseContext
 for _,entry in ipairs(self.entries)do
  if not entry.context or entry.context==self.context then
  local down=self:down(entry.id,actual);local pulse=self:down(entry.id,self.pulse)or self:down(entry.id,edges)
  local fire=not releasing and((down and not self.actionDown[entry.id])or(pulse and not self.actionDown[entry.id]))
  self.actionDown[entry.id]=down;any=any or down
  for _,code in ipairs(entry.legacy)do if code~=0 then pressed[code]=fire or false;held[code]=down end end
  else self.actionDown[entry.id]=false end
 end
 if releasing and not any then self.releaseContext=false end
 self.pulse={};return pressed,held,any
end
function Bindings:apply(save)
 local pending=self.pending;if not pending then return false end;self.pending=nil
 local pair=self.pairs[pending.id];if not pair then return false end
 if pending.code~=0 then for _,entry in ipairs(self.entries)do for slot=1,2 do
  if keyConflict(entry,self.byId[pending.id])and self.pairs[entry.id][slot]==pending.code and(entry.id~=pending.id or slot~=pending.slot)then
   self.status='Tecla ja usada em '..entry.label..'. Escolha outra.';return false
  end
 end end end
 local previous=pair[pending.slot];pair[pending.slot]=pending.code;self.values[pending.id]=packed(pair)
 local ok,saved=pcall(save)
 if not ok or saved==false then pair[pending.slot]=previous;self.values[pending.id]=packed(pair);self.status='Falha ao salvar. Tecla anterior preservada.';return false end
 self:resetInput();self.status='Atalho salvo: '..self.byId[pending.id].label..'.';return true
end
function Bindings:restore(save)
 local old={};for _,entry in ipairs(self.entries)do old[entry.id]=self.pairs[entry.id];self.pairs[entry.id]={unpack(entry.defaults)};self.values[entry.id]=packed(entry.defaults)end
 local ok,saved=pcall(save)
 if not ok or saved==false then for _,entry in ipairs(self.entries)do self.pairs[entry.id]=old[entry.id];self.values[entry.id]=packed(old[entry.id])end;self.status='Falha ao salvar os padroes.';return false end
 self.waiting=nil;self.pending=nil;self:resetInput();self.status='Teclas padrao restauradas.';return true
end
function Bindings:draw(ui,save)
 if not ui.CollapsingHeader('Teclas e atalhos')then return end
 ui.PushTextWrapPos(0);ui.TextUnformatted('Clique em uma tecla da funcao e pressione a nova. Cada funcao aceita duas alternativas.');ui.TextUnformatted(self.status);ui.PopTextWrapPos()
 ui.BeginChild('agt_keybindings',ui.ImVec2(0,235),true)
 for _,entry in ipairs(self.entries)do
  if not entry.context or entry.context==self.context then
  ui.TextUnformatted(entry.label)
  for slot=1,2 do
   local waiting=self.waiting and self.waiting.id==entry.id and self.waiting.slot==slot
   local label=waiting and'Pressione...'or Bindings.keyName(self.pairs[entry.id][slot])
   if ui.Button(label..'##key_'..entry.id..'_'..slot,ui.ImVec2(170,25))then self:begin(entry.id,slot)end
   if slot==1 then ui.SameLine()end
  end
  ui.Separator()
  end
 end
 ui.EndChild()
 if ui.Button('Restaurar teclas padrao')then self.pending=nil;self.waiting=nil;self.restoreRequested=true end
end

return Gesture
