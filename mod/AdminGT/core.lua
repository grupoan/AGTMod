script_name("AdminGT")
script_description("Exibe a trajetória dos disparos")
script_author("Dima_Fax")
script_version_number(80)
script_version("3.3.0")
script_dependencies("SAMPFUNCS", "SAMP.lua")
require("lib.moonloader")
require("lib.sampfuncs")

local var_0_0 = require("memory")
local var_0_1 = require("inicfg")
local var_0_2 = require("lib.samp.events")
local var_0_3 = require("imgui")
local var_0_4 = require("encoding")
local WeaponMonitor = require("lib.BulletTrack.weapon_monitor")
local EventPrints = require("lib.BulletTrack.event_prints")
local IpLookup = require("lib.BulletTrack.ip_lookup")
local GradeCF = require("lib.BulletTrack.grade_cf")
local PrintShare = require("lib.BulletTrack.print_share")
local VoiceMessage = require("lib.BulletTrack.voice_message")
local CFPanel = require("lib.BulletTrack.cf_panel")
local Forum = require("lib.BulletTrack.forum_direct")
local forum = Forum.new({ui=var_0_3,encode=function(s)return u8(tostring(s))end,decode=function(s)return u8:decode(tostring(s))end})
local Agenda = require("lib.BulletTrack.cf_agenda")
local Schedule = require("lib.BulletTrack.cf_schedule")
local updater = require("lib.BulletTrack.mod_update").new({encodePath=function(path)return u8(path)end})
local agenda
local optionalAuto
local privateRuntime
do
	local ok, feature = pcall(require, "lib.BulletTrack.autoolhar_private")
	if ok and type(feature)=="table" and feature.apiVersion==1 and type(feature.new)=="function" then optionalAuto=feature end
end
local F11 = require("lib.BulletTrack.f11_gesture").new()
local keybinds = require("lib.BulletTrack.f11_gesture").newBindings()
local weaponMonitor = WeaponMonitor.new(function() return 0 end)
local weaponMonitorReady = false
local noReloadHistory = require("lib.BulletTrack.noreload_history").new()
local obsBridge = require("lib.BulletTrack.obs_bridge").new({
	encode = function(text) return u8(tostring(text or "")) end,
	decode = function(text) return u8:decode(tostring(text or "")) end
})
local lastObsWarning = nil
local sprintMonitor = require("lib.BulletTrack.sprint_monitor").new(require("lib.BulletTrack.obs_codec").tick)
local lastSprintPoll = nil
local weaponProfileReadable = nil
local weaponProfileRefreshAt, weaponProfileLastWeapon = nil, nil

var_0_4.default = "CP1252"
u8 = var_0_4.UTF8
main_window_state = var_0_3.ImBool(false)
local trackedPlayerId = nil
local modEnabled = true
-- Presentation only. Every script startup begins with the reduced interface.
local shootingMode = false
local settingsLayoutChanged = false
local shootingModules = {Trajectories=true,NoReload=true,Wallshots=true}
local shootingRows = {Traces=true,Tiros=true,Arma=true,["Cap. pente"]=true,
	["Recarga GTA"]=true,Sequencia=true,["No-reload"]=true,Parede=true,
	["NR antes"]=true,["Ultimo NR"]=true}
local function setShootingMode(enabled)
	shootingMode = enabled == true
	settingsLayoutChanged = true
end

local moduleOptions = {
	{"Hud", "Painel na tela (HUD)"},
	{"Trajectories", "Trajetórias de disparos"},
	{"NoReload", "Detecção de no-reload"},
	{"Sprint", "Detecção de corrida contínua"},
	{"Wallshots", "Detecção de tiros através de parede"},
	{"Obs", "Gravação automática no OBS"},
	{"GeoIP", "Consulta de IP e envio no @"},
	{"EventPrints", "Prints de eventos (inicio / fim)"},
	{"ForumEvents", "Atualizar confrontos no forum", false},
	{"AgendaCF", "Agenda CF: painel compacto (/agt cf)"},
	{"ModUpdates", "Atualizacao automatica pelo GitHub"},
	{"PrintShare", "Compartilhar e receber prints"},
	{"Voice", "Mensagens de voz no @ (segurar tecla de midia)"},
	{"OnlineAdmins", "Admins online e equipe (/agt admins)"},
	{"RptReread", "Reler RPT do jogador em /olhar"},
	{"AdminMentions", "Alertas de mencoes no chat @"},
	{"AdminKeys", "Atalhos administrativos (teclas configuraveis)"},
	{"GradeCF", "Criar as tres grades do CF (/agt gradecf)"}
}
if optionalAuto then table.insert(moduleOptions, 3, optionalAuto.option) end
local defaultModules = {}
for _, option in ipairs(moduleOptions) do defaultModules[option[1]] = option[3] ~= false end

local var_0_5 = var_0_1.load({
	Modules = defaultModules,
	VoiceSettings = {ActivationRevision = 0},
	Keybinds = {},
	TeamIdentity = {Key=""},
	TeamPanel = {X=28,Y=20},
	HudSettings = {Scale=100,X=100,Y=20,Discreet=true},
	AdminMentions = {Sound=true,Keywords="ajuda; urgente; cf",Alias=""},
	ReportAffiliation = {Clan=""},
	ReportFilter = {Mode = "todos"},
	Me = {
		ColorPedAFK = 1828657947,
		PolygonType = 50,
		ColorCar = -8466176,
		TransparencyClist = 255,
		ColorPed = 1828657947,
		MaxLines = 50,
		ColorObjectStatic = -1,
		ColorObjectDinamic = -1,
		PolygonTurn = 0,
		ColorClist = true,
		Time = 5,
		PolygonActive = true,
		PolygonSize = 4,
		Active = true,
		Thickness = 1
	},
	Other = {
		ColorPedAFK = 1828657947,
		PolygonType = 50,
		ColorCar = -8466176,
		TransparencyClist = 255,
		ColorPed = 1828657947,
		MaxLines = 50,
		ColorObjectStatic = -1,
		ColorObjectDinamic = -1,
		PolygonTurn = 0,
		ColorClist = true,
		Time = 5,
		PolygonActive = true,
		PolygonSize = 4,
		Active = true,
		Thickness = 1
	}
}, "BulletTrack/Settings.ini")
local modules = type(var_0_5.Modules) == "table" and var_0_5.Modules or {}
var_0_5.Modules = modules
for _, option in ipairs(moduleOptions) do
	local key = option[1]
	if type(modules[key]) ~= "boolean" then modules[key] = option[3] ~= false end
end
if not optionalAuto then modules.AutoOlhar=false end
keybinds:load(var_0_5.Keybinds,optionalAuto and optionalAuto.bindings)
var_0_5.Keybinds=keybinds.values
local function activateVoiceDefaults()
	local settings=type(var_0_5.VoiceSettings)=="table" and var_0_5.VoiceSettings or {}
	var_0_5.VoiceSettings=settings
	if (tonumber(settings.ActivationRevision) or 0)>=1 then return false end
	modules.Voice=true
	settings.ActivationRevision=1
	local ok,saved=pcall(SaveToINI)
	if not ok or saved==false then
		settings.ActivationRevision=0
		print("[AdminGT Voz] Voz ativada nesta sessao; falha ao salvar a configuracao.")
	else
		print("[AdminGT Voz] Mensagens de voz ativadas nesta atualizacao. /agt config permite desativar.")
	end
	return true
end

local printShare = PrintShare.new(var_0_3, u8, function(message)
	sampAddChatMessage("{8c8c8c}AdminGT Print: {FFFFFF}" .. message, -1)
end)
local voice = VoiceMessage.new(function(message)
	sampAddChatMessage("{8c8c8c}AdminGT Voz: {FFFFFF}" .. message, -1)
end)
var_0_5.TeamPanel=type(var_0_5.TeamPanel)=='table'and var_0_5.TeamPanel or{X=28,Y=20}
adminOnline=VoiceMessage.newPresence({ui=var_0_3,encode=function(s)return u8(tostring(s))end,decode=function(s)return u8:decode(tostring(s))end,
 version=require('lib.BulletTrack.github_source').version,
 readConfig=require('lib.BulletTrack.r2_prints').onlineConfig,panelSettings=var_0_5.TeamPanel,
 savePanel=function(values)local old=var_0_5.TeamPanel;var_0_5.TeamPanel=values;local ok,saved=pcall(SaveToINI);if not ok or saved==false then var_0_5.TeamPanel=old;return false end;return true end})
voice.online=adminOnline
voice.keyLabel=function()return keybinds:label("media")end
printShare.cursorLabel=function()return keybinds:label("cursor")end
local voiceFocused = true
local cf = CFPanel.new(var_0_3, u8, function(message)
    sampAddChatMessage("{8c8c8c}AdminGT CF: {FFCB77}" .. message, -1)
end)
local lastCFPoll = nil

local function processCF()
    if cf.disconnectReason then
        if cf.monitor.enabled then cf:setEnabled(false, cf.disconnectReason) end
        cf.disconnectReason = nil
    end
    local now = require("lib.BulletTrack.obs_codec").tick()
    if lastCFPoll and (now - lastCFPoll) % 4294967296 < 100 then return end
    lastCFPoll = now
    if cf.monitor.enabled and (not isSampAvailable() or not modEnabled) then
        cf:setEnabled(false, "conexao ou mod indisponivel")
    end
    local center
    if cf.monitor.enabled and doesCharExist(PLAYER_PED) and not isCharDead(PLAYER_PED) then
        local x, y, z = getCharCoordinates(PLAYER_PED)
        center = {x = x, y = y, z = z}
    end
    cf:process(center)
end

-- Le a matriz uma vez por quadro para todos os disparos.
local BULLET_NEAR_PLANE = 1
local function readBulletProjection()
	local base = 11991596
	local projection = {}
	local offsets = {0, 4, 8, 16, 20, 24, 32, 36, 40, 48, 52, 56}
	for index, offset in ipairs(offsets) do
		projection[index] = var_0_0.getfloat(base + offset)
	end
	projection.width = var_0_0.read(12677188, 4)
	projection.height = var_0_0.read(12677192, 4)
	return projection
end

local function cameraPoint(point, projection)
	return point.x * projection[1] + point.y * projection[4] + point.z * projection[7] + projection[10],
		point.x * projection[2] + point.y * projection[5] + point.z * projection[8] + projection[11],
		point.x * projection[3] + point.y * projection[6] + point.z * projection[9] + projection[12]
end

local function finiteProjection(value)
	return value == value and value > -math.huge and value < math.huge
end

local function clipScreenEdge(p, q, first, last)
	if p == 0 then
		if q < 0 then return nil end
	elseif p < 0 then
		local ratio = q / p
		if ratio > last then return nil end
		first = math.max(first, ratio)
	else
		local ratio = q / p
		if ratio < first then return nil end
		last = math.min(last, ratio)
	end
	return first, last
end

local function projectBulletSegment(origin, target, projection)
	local width, height = projection.width, projection.height
	if width <= 0 or height <= 0 then return nil end
	local ax, ay, az = cameraPoint(origin, projection)
	local bx, by, bz = cameraPoint(target, projection)
	if not (finiteProjection(ax) and finiteProjection(ay) and finiteProjection(az)
		and finiteProjection(bx) and finiteProjection(by) and finiteProjection(bz)) then
		return nil
	end
	if az < BULLET_NEAR_PLANE and bz < BULLET_NEAR_PLANE then return nil end

	-- O marcador pertence ao destino real, nunca ao ponto criado pelo recorte.
	local targetInFront = bz >= BULLET_NEAR_PLANE
	if az < BULLET_NEAR_PLANE then
		local ratio = (BULLET_NEAR_PLANE - az) / (bz - az)
		ax, ay, az = ax + (bx - ax) * ratio, ay + (by - ay) * ratio, BULLET_NEAR_PLANE
	elseif bz < BULLET_NEAR_PLANE then
		local ratio = (BULLET_NEAR_PLANE - az) / (bz - az)
		bx, by, bz = ax + (bx - ax) * ratio, ay + (by - ay) * ratio, BULLET_NEAR_PLANE
	end

	local x1, y1 = ax * width / az, ay * height / az
	local x2, y2 = bx * width / bz, by * height / bz
	if not (finiteProjection(x1) and finiteProjection(y1) and finiteProjection(x2) and finiteProjection(y2)) then
		return nil
	end
	local maxX, maxY = width - 1, height - 1
	local markerVisible = targetInFront and x2 >= 0 and x2 <= maxX and y2 >= 0 and y2 <= maxY
	local dx, dy = x2 - x1, y2 - y1
	local first, last = clipScreenEdge(-dx, x1, 0, 1)
	if not first then return nil end
	first, last = clipScreenEdge(dx, maxX - x1, first, last)
	if not first then return nil end
	first, last = clipScreenEdge(-dy, y1, first, last)
	if not first then return nil end
	first, last = clipScreenEdge(dy, maxY - y1, first, last)
	if not first then return nil end

	return math.max(0, math.min(maxX, x1 + dx * first)), math.max(0, math.min(maxY, y1 + dy * first)),
		math.max(0, math.min(maxX, x1 + dx * last)), math.max(0, math.min(maxY, y1 + dy * last)), markerVisible
end

local function drawBulletGroup(buffer, settings, projection, now)
	for index = 1, buffer.maxLines do
		local bullet = buffer[index]
		if bullet.enable and bullet.time >= now then
			local x1, y1, x2, y2, markerVisible = projectBulletSegment(bullet.o, bullet.t, projection)
			if x1 then
				renderDrawLine(x1, y1, x2, y2, settings.Thickness, bullet.color)
				if settings.PolygonActive and markerVisible then
					renderDrawPolygon(x2, y2, settings.PolygonSize, settings.PolygonSize, settings.PolygonType, settings.PolygonTurn, bullet.color)
				end
			end
		end
	end
end

local function clearTrackedBullets()
	for _, buffer in pairs({MeBulletSync, BulletSync}) do
		for index = 1, buffer.maxLines do
			if buffer[index] then
				buffer[index].enable = false
			end
		end
		buffer.lastId = 0
	end
end

local watchedPlayerId = nil
local observedPlayer = nil
local spectatorConfirmed = false
local countdown = nil
local lastProfileRefresh = nil
local hudFont, hudTitleFont = nil, nil
local hudFontSize = nil
local hudUI,referee
local sendingObservationCommand = false
local pendingTargets = {}
local lastObservationCommand = nil
local pendingProfile = nil
local pendingConnectionNotice = nil
local shotStats = nil
local pendingWallChecks = {}
local lastWallshotAlert = nil
local observedSince = nil
local vidaConfirm = nil
local reportQueue = {}
local observationHistory = {}

local REPORT_QUEUE_SIZE = 100
local QUEUE_CLEAR_HOLD = 5000
local queueClearHold = nil
local VIDA_CONFIRM_WINDOW = 2000

-- Admin chat mentions and local report affiliation policy.
adminMentions = {notice=nil,lastSound=nil}
function adminMentions.clean(value)
 return tostring(value or ''):gsub('{(%x+)}',function(c)return (#c==6 or #c==8)and''or'{'..c..'}'end):gsub('[%c]',' ')
end
function adminMentions.fold(value)
 return adminMentions.clean(value):lower():gsub('[\192-\222]',function(c)local b=c:byte();return b==215 and c or string.char(b+32)end)
end
function adminMentions.localNick()
 if type(sampGetPlayerIdByCharHandle)~='function'or type(sampGetPlayerNickname)~='function'then return ''end
 local ok,found,id=pcall(sampGetPlayerIdByCharHandle,PLAYER_PED)
 if not ok or not found or not id then return ''end
 local success,nick=pcall(sampGetPlayerNickname,id)
 return success and adminMentions.clean(nick)or''
end
function adminMentions.word(text,term)
 local from=1
 while term~=''do
  local a,b=text:find(term,from,true);if not a then return false end
  local function letter(c)return c~=''and(c:match('[%w_]')~=nil or c:byte()>=128)end
  if not letter(text:sub(a-1,a-1))and not letter(text:sub(b+1,b+1))then return true end
  from=b+1
 end
 return false
end
var_0_5.AdminMentions=type(var_0_5.AdminMentions)=='table'and var_0_5.AdminMentions or{}
adminMentions.settings=var_0_5.AdminMentions
adminMentions.settings.Sound=adminMentions.settings.Sound~=false
adminMentions.settings.Keywords=type(adminMentions.settings.Keywords)=='string'and adminMentions.clean(adminMentions.settings.Keywords):sub(1,240)or'ajuda; urgente; cf'
adminMentions.settings.Alias=type(adminMentions.settings.Alias)=='string'and adminMentions.clean(adminMentions.settings.Alias):sub(1,24)or''
function adminMentions.parse(text)
 local clean=adminMentions.clean(text)
 local payload=clean:match('^%s*%*%* Chat dos Admins?:%s*(.-)%s*%*%*%s*$')
 if not payload or payload:find('[AGT-',1,true)then return end
 local sender,body=payload:match('^([^%s:]+)%s+%(%d+%)%s*:%s*(.+)$')
 if not sender then sender,body=payload:match('^([^%s:]+)%s*:%s*(.+)$')end
 if sender and body then sender=sender:gsub('%(%d+%)$','');return sender,body,clean end
end
function adminMentions.receive(text,nick,now)
 if not modules.AdminMentions then return end
 local sender,body,clean=adminMentions.parse(text)
 if not sender or adminMentions.fold(sender)==adminMentions.fold(nick)then return end
 local folded=adminMentions.fold(body);local reason
 if nick~=''and adminMentions.word(folded,adminMentions.fold(nick))then reason='Seu nick foi mencionado'end
 local alias=adminMentions.settings.Alias:match('^%s*(.-)%s*$')
 if not reason and alias~=''and adminMentions.word(folded,adminMentions.fold(alias))then reason='Seu apelido foi mencionado'end
 if not reason then
  for term in adminMentions.settings.Keywords:gmatch('[^;,]+')do
   term=term:match('^%s*(.-)%s*$')
   if term~=''and adminMentions.word(folded,adminMentions.fold(term))then reason='Palavra: '..term;break end
  end
 end
 if not reason then return end
 adminMentions.notice={sender=sender,body=body:sub(1,360),reason=reason,at=now}
 local sound=adminMentions.settings.Sound and(not adminMentions.lastSound or(now-adminMentions.lastSound)%4294967296>=5000)
 if sound then adminMentions.lastSound=now end
 return clean,sound
end
function adminMentions.visible(now)
 return modEnabled and modules.AdminMentions and adminMentions.notice and(now-adminMentions.notice.at)%4294967296<6000
end
function adminMentions.reset()adminMentions.notice=nil;adminMentions.lastSound=nil;adminMentions.pendingSound=nil end
function adminMentions.draw(hidden)
 if hidden or not adminMentions.visible(getGameTimer())or isPauseMenuActive()then return end
 local ui=var_0_3;local sw,sh=getScreenResolution()
 ui.SetNextWindowPos(ui.ImVec2(sw/2,sh*.14),ui.Cond.Always,ui.ImVec2(.5,0))
 ui.SetNextWindowSize(ui.ImVec2(math.max(180,math.min(420,sw-24)),0),ui.Cond.Always)
 local f=ui.WindowFlags
 local flags=f.NoTitleBar+f.NoResize+f.NoMove+f.AlwaysAutoResize+f.NoSavedSettings+f.NoInputs+f.NoFocusOnAppearing
 local visible=ui.Begin('##AdminGTMencao',nil,flags)
 if visible then
  ui.PushTextWrapPos(0)
  ui.TextUnformatted(u8('CHAT ADMIN | '..adminMentions.notice.reason))
  ui.Separator();ui.TextUnformatted(u8(adminMentions.notice.sender..': '..adminMentions.notice.body))
  ui.PopTextWrapPos()
 end
 ui.End()
end

rptAffiliation={}
var_0_5.ReportAffiliation=type(var_0_5.ReportAffiliation)=='table'and var_0_5.ReportAffiliation or{}
rptAffiliation.settings=var_0_5.ReportAffiliation
rptAffiliation.settings.Clan=type(rptAffiliation.settings.Clan)=='string'and rptAffiliation.settings.Clan:upper():gsub('[^A-Z0-9]',''):sub(1,12)or''
function rptAffiliation.tag(nick)
 nick=adminMentions.clean(nick):upper():gsub('^%s*%[?','')
 local prefix,separator=nick:match('^([A-Z0-9]+)(.)')
 if prefix and #prefix==1 and separator=='.'then
  local dotted=nick:match('^([A-Z0-9%.]+)[%]_%[%-%s]')
  if dotted then return dotted:gsub('%.','')end
 end
 if prefix and separator:match('[^A-Z0-9]')then return prefix end
end
function rptAffiliation.clan()
 if rptAffiliation.settings.Clan~=''then return rptAffiliation.settings.Clan end
 return rptAffiliation.tag(adminMentions.localNick())
end
function rptAffiliation.blocked(nick,clan)
 if clan==nil then clan=rptAffiliation.clan()end
 if not clan or clan==''then return false end
 local clean=adminMentions.clean(nick):upper():gsub('^%s*%[?','')
 local pattern='^'..clan:sub(1,1)..clan:sub(2):gsub('.',function(c)return '%.?'..c end)..'()'
 local after=clean:match(pattern)
 return after~=nil and(after>#clean or clean:sub(after,after):match('[^A-Z0-9]')~=nil)
end
function adminMentions.drawSettings()
 local ui=var_0_3
 if not ui.CollapsingHeader(u8('Mencoes no @ e torcida'))then return end
 if not adminMentions.aliasInput then
  adminMentions.aliasInput=ui.ImBuffer(128);adminMentions.aliasInput.v=u8(adminMentions.settings.Alias)
  adminMentions.wordsInput=ui.ImBuffer(1024);adminMentions.wordsInput.v=u8(adminMentions.settings.Keywords)
  adminMentions.clanInput=ui.ImBuffer(64);adminMentions.clanInput.v=rptAffiliation.settings.Clan
 end
 ui.PushTextWrapPos(0)
 ui.TextUnformatted(u8('Seu nick completo e reconhecido automaticamente. Apelido e opcional.'))
 ui.InputText('Apelido para mencoes',adminMentions.aliasInput)
 ui.InputText('Palavras (separe por ;)',adminMentions.wordsInput)
 local sound=ui.ImBool(adminMentions.settings.Sound)
 local changed=ui.Checkbox('Som nas mencoes',sound)
 ui.TextUnformatted(u8('RPTs contra sua torcida sao ocultados do chat e das leituras.'))
 ui.TextUnformatted('Torcida detectada: '..(rptAffiliation.clan()or'nao identificada'))
 ui.InputText('Sigla da torcida (vazio = detectar)',adminMentions.clanInput)
 ui.TextUnformatted('Ex.: TOMA. Reconhece [TOMA], TOMA_, TOMA] e T.O.M.A].')
 if changed or ui.Button('Salvar mencoes e torcida')then
  local oldAlias,oldWords,oldSound,oldClan=adminMentions.settings.Alias,adminMentions.settings.Keywords,adminMentions.settings.Sound,rptAffiliation.settings.Clan
  local clan=adminMentions.clanInput.v:upper():gsub('[^A-Z0-9]',''):sub(1,12)
  adminMentions.settings.Alias=adminMentions.clean(u8:decode(adminMentions.aliasInput.v)):sub(1,24)
  adminMentions.settings.Keywords=adminMentions.clean(u8:decode(adminMentions.wordsInput.v)):sub(1,240)
  adminMentions.settings.Sound=sound.v;rptAffiliation.settings.Clan=clan
  local ok,saved=pcall(SaveToINI)
  if not ok or saved==false then
   adminMentions.settings.Alias,adminMentions.settings.Keywords,adminMentions.settings.Sound,rptAffiliation.settings.Clan=oldAlias,oldWords,oldSound,oldClan
   adminMentions.status='Falha ao salvar; configuracao anterior preservada.'
  else
   adminMentions.clanInput.v=clan;adminMentions.status='Mencoes e torcida salvas.'
  end
 end
 if adminMentions.status then ui.TextUnformatted(u8(adminMentions.status))end
 ui.PopTextWrapPos()
end
-- End admin chat mentions and affiliation policy.





-- Shared team workflow; credentials and private modules are never cloud profiles.
adminTeam={epoch=0,publicKeys={}}
for key in ('toggle tapa slaprt notice antirt slap testert ad countdown vida olhar olharoff report event ip media cursor hudcursor cbf_warning cbf_here cbf_middle cbf_pi_a cbf_pi_b cbf_yellow cbf_red cbf_goal_a cbf_goal_b cbf_teams'):gmatch('%S+')do adminTeam.publicKeys[key]=true end
var_0_5.TeamIdentity=type(var_0_5.TeamIdentity)=='table'and var_0_5.TeamIdentity or{}
function adminTeam.identity()
 local key=var_0_5.TeamIdentity.Key
 if type(key)=='string'and#key==64 and key:match('^%x+$')then return key:lower()end
 if adminTeam.identityRetry and os.time()<adminTeam.identityRetry then return end
 adminTeam.identityRetry=os.time()+30
 local a,b=VoiceMessage.onlineId(),VoiceMessage.onlineId();if not a or not b then return end
 var_0_5.TeamIdentity.Key=a..b
 local ok,saved=pcall(SaveToINI);if not ok or saved==false then var_0_5.TeamIdentity.Key=nil;return end
 return a..b
end
function adminTeam.copy(t)local out={};for k,v in pairs(t or{})do out[k]=v end;return out end
function adminTeam.capture()
 local snapshot={schema=1,modules={},keys={},hud={},agenda={}}
 for _,option in ipairs(moduleOptions)do if option[1]~='AutoOlhar'then snapshot.modules[option[1]]=modules[option[1]]==true end end
 for key in pairs(adminTeam.publicKeys)do snapshot.keys[key]=keybinds.values[key]end
 for _,key in ipairs{'Scale','X','Y','Discreet','Mode'}do snapshot.hud[key]=hudUI.settings[key]end
 for _,key in ipairs{'compactX','compactY','expandedX','expandedY'}do local n=tonumber(agenda.settings and agenda.settings[key]);if n and n==n then snapshot.agenda[key]=n end end
 return snapshot
end
function adminTeam.apply(snapshot)
 if type(snapshot)~='table'or snapshot.schema~=1 then return false,'Perfil invalido.'end
 for key in pairs(snapshot)do if not({schema=true,modules=true,keys=true,hud=true,agenda=true})[key]then return false,'Campo de perfil nao permitido.'end end
 for _,name in ipairs{'modules','keys','hud','agenda'}do if type(snapshot[name])~='table'then return false,'Perfil incompleto.'end end
 if not updater.canReload or not updater.canReload()then return false,'Saia do /olhar e conclua eventos, envios e acoes antes de restaurar.'end
 local oldModules,oldKeys,oldHud=var_0_5.Modules,var_0_5.Keybinds,var_0_5.HudSettings
 local newModules,newKeys,newHud=adminTeam.copy(oldModules),adminTeam.copy(oldKeys),adminTeam.copy(oldHud)
 local allowed={};for _,o in ipairs(moduleOptions)do if o[1]~='AutoOlhar'then allowed[o[1]]=true end end
 for key,value in pairs(snapshot.modules)do if not allowed[key]or type(value)~='boolean'then return false,'Modulo de perfil invalido.'end;newModules[key]=value end
 for key,value in pairs(snapshot.keys)do if not adminTeam.publicKeys[key]or type(value)~='string'or not value:match('^%d+,%d+$')then return false,'Atalho de perfil invalido.'end;newKeys[key]=value end
 local verify=require('lib.BulletTrack.f11_gesture').newBindings();verify:load(adminTeam.copy(newKeys),optionalAuto and optionalAuto.bindings)
 for key,value in pairs(snapshot.keys)do if verify.values[key]~=value then return false,'Atalhos invalidos ou em conflito neste computador.'end end
 for key,value in pairs(snapshot.hud)do
  local valid=key=='Discreet'and type(value)=='boolean'or key=='Mode'and(value=='admin'or value=='cbf')
   or(key=='Scale'or key=='X'or key=='Y')and type(value)=='number'and value==value and value>=(key=='Scale'and 70 or 0)and value<=(key=='Scale'and 150 or 100)
  if not valid then return false,'Posicao de painel invalida.'end;newHud[key]=value
 end
 for key,value in pairs(snapshot.agenda)do if not({compactX=true,compactY=true,expandedX=true,expandedY=true})[key]or type(value)~='number'or value~=value or value<0 or value>100 then return false,'Posicao da agenda invalida.'end end
 local oldAgenda=adminTeam.copy(agenda.settings);if next(snapshot.agenda)and not agenda:saveSettings(snapshot.agenda)then return false,'Falha ao salvar a agenda.'end
 var_0_5.Modules,var_0_5.Keybinds,var_0_5.HudSettings=newModules,newKeys,newHud
 local ok,saved=pcall(SaveToINI)
 if not ok or saved==false then var_0_5.Modules,var_0_5.Keybinds,var_0_5.HudSettings=oldModules,oldKeys,oldHud;agenda:saveSettings(oldAgenda);return false,'Falha ao salvar; configuracao anterior preservada.'end
 lua_thread.create(function()wait(100);thisScript():reload()end);return true
end
function adminTeam.share(state)
 local out={};local fields={teamA=true,teamB=true,scoreA=true,scoreB=true,city=true,match=true,sequence=true,finished=true,endedAt=true,statsRevision=true,summaryPartial=true}
 for key,value in pairs(state)do if fields[key]or key:match('^yellow_')or key:match('^expelled_')or key:match('^stat_')or key:match('^name_')then out[key]=type(value)=='string'and u8(value)or value end end
 return out
end
function adminTeam.hydrate(force)
 if not referee or not referee.ready or not adminTeam.api.ready or referee:busy()then return end
 local city=referee.state.city;local m=adminTeam.api:match(city)
 if not m then
  if force then
   for key in pairs(referee.state)do if key:match('^yellow_')or key:match('^expelled_')or key:match('^stat_')or key:match('^name_')then referee.state[key]=nil end end
   referee.state.teamA='';referee.state.teamB='';referee.state.scoreA=0;referee.state.scoreB=0;referee.state.match='';referee.state.finished='0';referee.state.summaryPending='0';referee.summaryQueue=nil;referee.sharedRevision=0
   referee:_save(referee.state)
  end
  return
 end
 if referee.sharedRevision==m.revision and referee.state.match==m.state.match then return end
 for key in pairs(referee.state)do if key:match('^yellow_')or key:match('^expelled_')or key:match('^stat_')or key:match('^name_')then referee.state[key]=nil end end
 local previous=referee.state.match
 for key,value in pairs(m.state)do referee.state[key]=type(value)=='string'and u8:decode(value)or value end
 if previous~=referee.state.match then
  referee.state.expulsion1='';referee.state.expulsion2='';referee.state.expulsionId='';referee.state.expulsionNick=''
  referee.state.summaryPending='0';referee.state.summaryIndex='0';referee.summaryQueue=nil;referee.summaryHeld=false
 end
 referee.sharedRevision=m.revision;referee:_save(referee.state)
 referee:_record('SYNC','EQUIPE',nil,referee.state,'Estado compartilhado por '..u8:decode(m.author or'admin'))
end
function adminTeam.bindReferee()
 referee.sharedCommit=function(kind,command,candidate,detail,done,changes)
  if not modules.OnlineAdmins then return false,'Ative Admins online e equipe em /agt config.'end
  if not adminTeam.api.ready then return false,'Aguarde a conexao da equipe em /agt admins.'end
  if not adminOnline.lastSuccess or require('lib.BulletTrack.obs_codec').elapsed(adminOnline.now(),adminOnline.lastSuccess)>20000 then
   adminOnline.nextAt=0;return false,'Aguardando atualizar a API. Aguarde sincronizar e tente novamente.'
  end
  if kind=='TIMES'then candidate.match=VoiceMessage.onlineId();changes.match=candidate.match end
  local id
  id=adminTeam.api:queue('cbf_commit',{city=candidate.city,revision=referee.sharedRevision or 0,kind=kind,state=adminTeam.share(candidate),detail=u8((detail or''):sub(1,120))},function(r)
   local uncertain=not r.ok and(r.code=='timeout'or r.code=='disconnected')
   done(r)
   if uncertain then adminTeam.api:queue('cbf_revert',{city=candidate.city,commitId=id})end
   if not r.ok then adminTeam.hydrate()end
  end)
  if not id then return false,adminTeam.api.status or'Aguarde as operacoes pendentes da equipe.'end
  referee.sharedRequest={id=id,city=candidate.city};return true
 end
 referee.sharedResult=function(ok)
  local pending=referee.sharedRequest;referee.sharedRequest=nil
  if pending then adminTeam.api:queue(ok and'cbf_ack'or'cbf_revert',{city=pending.city,commitId=pending.id})end
 end
end
function adminTeam.take(report)
 if report.claimConfirmed or report.helping or not adminTeam.api.ready then return true end
 local epoch=adminTeam.epoch;adminTeam.api.waiting=true
 local id=adminTeam.api:acquire(report.id,report.info,function(result)
  adminTeam.api.waiting=nil
  if epoch~=adminTeam.epoch then if result.ok then adminTeam.api:queue('claim_release',{nickname=report.info.nickname})end;return end
  if result.ok then report.claimConfirmed=true;table.insert(pendingTargets,1,report)
  elseif(result.code=='timeout'or result.code=='disconnected')and report.manual and isSampAvailable()then report.claimConfirmed=true;report.uncoordinated=true;table.insert(pendingTargets,1,report)
  elseif report.queueEntry and result.code=='claim_taken'then
   local exists=false;for _,e in ipairs(reportQueue)do if e.id==report.id then exists=true end end
   if not exists then reportQueue[#reportQueue+1]=report.queueEntry end
  end
 end)
 if not id then adminTeam.api.waiting=nil;if report.queueEntry then reportQueue[#reportQueue+1]=report.queueEntry end end;return false
end
adminTeam.api=VoiceMessage.attachTeam(adminOnline,{
 identity=adminTeam.identity,capture=adminTeam.capture,
 apply=function(snapshot)
  local cursor=hudUI.cursor;if cursor then hudUI.closeCursor(true)end
  local ok,err=adminTeam.apply(snapshot)
  if not ok and cursor and modEnabled then hudUI.cursor=true;hudUI.syncAgendaCursor()end
  return ok,err
 end,
 allowed=function(nick)return not rptAffiliation.blocked(nick)end,
 link=function(key)if adminTeam.api and(#adminTeam.api.actions>0 or adminTeam.api.waiting)then return false end;local old=var_0_5.TeamIdentity.Key;var_0_5.TeamIdentity.Key=key;local ok,saved=pcall(SaveToINI);if not ok or saved==false then var_0_5.TeamIdentity.Key=old;return false end;return true end,
 target=function()if observedPlayer and not rptAffiliation.blocked(observedPlayer.nickname)then return{id=observedPlayer.id,nickname=u8(observedPlayer.nickname),reason=u8(observedPlayer.reason or'Preciso de uma segunda opiniao.')}end end,
 observe=function(id,nickname,reason)
  if rptAffiliation.blocked(nickname)then return end
  adminTeam.epoch=adminTeam.epoch+1;pendingTargets={{id=id,info={nickname=u8:decode(nickname),reason=u8:decode(reason),reporter='--',receivedTick=adminOnline.now()},helping=true,claimConfirmed=true}}
 end,
 joinMatch=function(city)
  if not referee or referee:busy()or(referee.state.expulsion1 or'')~=''then return end
  referee:init();referee.state.city=city;referee.sharedRevision=nil;adminTeam.hydrate(true)
 end,
 publishMatch=function()
  if not referee or not referee:configured()or referee:busy()then return end
  local city=referee.state.city
  local id
  id=adminTeam.api:queue('cbf_commit',{city=city,revision=0,kind='TIMES',state=adminTeam.share(referee.state)},function(r)
   if r.ok then referee.sharedRevision=r.revision;adminTeam.api:queue('cbf_ack',{city=city,commitId=id})end
  end)
 end,
 tick=function()
  if referee and hudUI and hudUI.settings.Mode=='cbf'then
   referee:init();local changed=adminTeam.lastCity and adminTeam.lastCity~=referee.state.city
   adminTeam.lastCity=referee.state.city;adminTeam.hydrate(changed)
  end
 end,
 board=function()adminTeam.hydrate()end
})
-- End shared team workflow.

-- The red constant was captured from a real ReportSystem packet, not inferred
-- from the text. Every other packet color belongs to the non-red selection.
local rptFilter={red='0xFF0000AA',serial=0}
var_0_5.ReportFilter=type(var_0_5.ReportFilter)=='table' and var_0_5.ReportFilter or {}
rptFilter.mode=var_0_5.ReportFilter.Mode=='cf' and 'cf' or 'todos'
var_0_5.ReportFilter.Mode=rptFilter.mode
function rptFilter.color(value)
	local number=tonumber(value)
	if not number or number~=number or number<=-math.huge or number>=math.huge then return nil end
	return string.format('0x%08X',math.floor(number)%4294967296)
end
function rptFilter.accept(info)
	return not(info and rptAffiliation.blocked(info.nickname))and(rptFilter.mode=='todos' or not info or not rptFilter.isRed(info.rptColor))
end
function rptFilter.isRed(color)
	return type(color)=='string' and color:sub(1,8)==rptFilter.red:sub(1,8)
end
function rptFilter.view()
	local visible={}
	local clan=rptAffiliation.clan()or false
	for _,entry in ipairs(reportQueue) do
		local item=rptFilter.mode=='todos' and entry or entry.cf
		if item and not rptAffiliation.blocked(item.nickname,clan)and not(adminTeam and adminTeam.api:closed(item.info))then visible[#visible+1]=item end
	end
	table.sort(visible,function(a,b)return (a.order or 0)<(b.order or 0) end)
	return visible
end


local function reportedPlayerId(text)
    if type(text) ~= "string" then return nil end

    -- Remove apenas os codigos de cor usados no chat.
    local clean = text:gsub("{(%x+)}", function(color)
        if #color == 6 or #color == 8 then return "" end
        return "{" .. color .. "}"
    end)
    -- Aceita Denuncia e Denuncia com acento, em CP1252 ou UTF-8.
    clean = clean:gsub("Den\250ncia", "Denuncia"):gsub("Den\195\186ncia", "Denuncia")

    local reporter, reporterId, accused, accusedId, reason = clean:match(
        "^%s*%[ReportSystem%]:%s*Denuncia%s+de%s+(%S+)%s+%([iI][dD]:%s*(%d+)%)%s+contra%s+(%S+)%s+%([iI][dD]:%s*(%d+)%)%s*|%s*(.-)%s*$"
    )
    if not accusedId or reason == "" then return nil end

    local id = tonumber(accusedId)
    if not id or id < 0 or id > 65534 then return nil end
    return id, {nickname = accused, reporter = reporter, reporterId = tonumber(reporterId), reason = reason}
end

local function cleanPlayerText(value)
	return tostring(value or ""):gsub("{%x+}", ""):gsub("[%c]", " "):gsub("|", "/")
end

local function safePlayerValue(getter, id, fallback)
	if type(getter) ~= "function" then return fallback end
	local ok, value = pcall(getter, id)
	if ok and value ~= nil then return value end
	return fallback
end

local function observationLogPath()
	local root = type(getWorkingDirectory) == "function" and getWorkingDirectory() or "moonloader"
	return root .. "\\config\\BulletTrack", root .. "\\config\\BulletTrack\\Observacoes.log"
end

local function appendObservationLog(line)
	local directory, path = observationLogPath()
	if not doesDirectoryExist(directory) then createDirectory(directory) end
	local file, openError = io.open(path, "a")
	if not file then error(openError) end
	local written, writeError = file:write(line)
	local closed, closeError = file:close()
	if not written then error(writeError) end
	if not closed then error(closeError) end
end

local function addObservationHistory(nickname, day)
	local entry = observationHistory[nickname]
	if not entry then
		entry = {total = 0, days = {}}
		observationHistory[nickname] = entry
	end
	entry.total = entry.total + 1
	entry.days[day] = (entry.days[day] or 0) + 1
end

-- Le as observacoes ja gravadas; linhas de ACAO nao contam como observacao.
local function loadObservationHistory()
	observationHistory = {}
	noReloadHistory:clear()
	local ok, message = pcall(function()
		local _, path = observationLogPath()
		local file = io.open(path, "r")
		if not file then return end
		for line in file:lines() do
			local day, nickname = line:match("^%[(%d%d/%d%d/%d%d%d%d) [^%]]*%] ID=%d+ | Nick=(.-) | ")
			if day then addObservationHistory(nickname, day) end
			noReloadHistory:readLine(line)
		end
		file:close()
	end)
	if not ok then print("[AdminGT] Falha ao ler historico: " .. tostring(message)) end
end

local function saveObservation(profile)
	if not modEnabled then return end
	local ok, message = pcall(function()
		appendObservationLog(string.format("[%s] ID=%d | Nick=%s | Ping=%s | Score=%s | Denunciante=%s (ID %s) | Motivo=%s\n",
			profile.recordedAt, profile.id, cleanPlayerText(profile.nickname), tostring(profile.ping), tostring(profile.score),
			cleanPlayerText(profile.reporter), tostring(profile.reporterId or "--"), cleanPlayerText(profile.reason)))
		addObservationHistory(cleanPlayerText(profile.nickname), profile.recordedAt:sub(1, 10))
	end)
	if not ok then print("[AdminGT] Falha ao salvar observacao: " .. tostring(message)) end
end

local function shotSummary()
	if not shotStats or shotStats.shots == 0 then return "0 tiros" end
	local text = string.format("%d tiros, %d acertos (%d%%)", shotStats.shots, shotStats.hits,
		math.floor(shotStats.hits * 100 / shotStats.shots + 0.5))
	if shotStats.hits > 0 then text = text .. string.format(", %.0f m", shotStats.hitDistance / shotStats.hits) end
	return text
end

-- Registra punicoes no mesmo log das observacoes, junto com os tiros vistos ate ali.
local function saveAction(action, profile)
	if hudUI then hudUI.record(profile.nickname,action:find('suspeita',1,true) and 'Deteccao' or action=='parede' and 'Deteccao' or 'Acao',action)end
	local kind = action:find("^suspeita no%-reload:") and "suspeita no-reload" or (action:find("^suspeita stamina:") and "suspeita de stamina" or (action == "parede" and "suspeita de parede" or "acao administrativa"))
	if modules.Obs then obsBridge:mark(kind, cleanPlayerText(action)) end
	local recordedAt = os.date("%d/%m/%Y %H:%M:%S")
	local ok, message = pcall(appendObservationLog, string.format("[%s] ACAO=%s | ID=%d | Nick=%s | Motivo=%s | Tiros=%s\n",
		recordedAt, cleanPlayerText(action), profile.id, cleanPlayerText(profile.nickname),
		cleanPlayerText(profile.reason), shotSummary()))
	if not ok then print("[AdminGT] Falha ao registrar acao: " .. tostring(message)) end
	return ok, recordedAt
end

local function initializeObsBridge()
	local ok, message = pcall(function()
		local parent = (os.getenv("LOCALAPPDATA") or ".") .. "/BulletTrack"
		if not doesDirectoryExist(parent) then createDirectory(parent) end
		if not doesDirectoryExist(obsBridge.root) then createDirectory(obsBridge.root) end
		obsBridge:init()
	end)
	if not ok then print("[AdminGT] Falha ao iniciar integracao OBS: " .. tostring(message)) end
end

local function processObsBridge()
	local ok, message = pcall(function()
		obsBridge:process()
		for _, video in ipairs(obsBridge:takeCompleted()) do
			local line = string.format("[%s] VIDEO=%s | ID=%s | Nick=%s | Indice=%s | NoReload=%s\n",
				os.date("%d/%m/%Y %H:%M:%S"), cleanPlayerText(u8:decode(video.path)), video.player_id,
				cleanPlayerText(u8:decode(video.nick)), cleanPlayerText(u8:decode(video.index_path)), video.nr_count)
			local saved, err = pcall(appendObservationLog, line)
			if not saved then print("[AdminGT] Falha ao vincular video ao log: " .. tostring(err)) end
			sampAddChatMessage("{8c8c8c}AdminGT OBS: {FFFFFF}Video salvo: " .. u8:decode(video.path), -1)
		end
		local view = obsBridge:view()
		local watching = obsBridge.desired and obsBridge.desired.active == "1"
		local warning = watching and (not view.connected and "OBS desconectado. Abra o OBS para gravar a denuncia."
			or view.error or (obsBridge.status.state == "manual" and "OBS ja estava gravando. A gravacao manual foi preservada.")) or nil
		if warning and lastObsWarning ~= warning then
			lastObsWarning = warning
			sampAddChatMessage("{8c8c8c}AdminGT OBS: {FFCB77}" .. u8:decode(warning), -1)
		elseif not warning then lastObsWarning = nil end
	end)
	if not ok and lastObsWarning ~= tostring(message) then
		lastObsWarning = tostring(message)
		print("[AdminGT] Falha na integracao OBS: " .. tostring(message))
	end
end

-- Dados do GTA copiados fora dos eventos de rede. Sem tempos configurados a mao.
local function initializeWeaponMonitor()
	local ok, message = pcall(function()
		local clock, readable = WeaponMonitor.windows()
		weaponMonitor.clock = clock
		weaponProfileReadable = readable
		local profiles, failures = WeaponMonitor.loadGtaProfiles(var_0_0, readable)
		weaponMonitor.profiles = profiles
		local usable = 0
		for id = 22, 32 do
			local variants = profiles[id]
			if variants and variants[0] and variants[1] and variants[2] then usable = usable + 1 end
		end
		weaponMonitorReady = true
		print("[AdminGT] Leitura GTA validada: " .. usable .. "/11 perfis carregados. Os demais aguardam o streaming das animacoes.")
	end)
	if not ok then
		weaponMonitorReady = false
		print("[AdminGT] Analise de no-reload indisponivel: " .. tostring(message))
	end
	if not weaponMonitorReady then
		sampAddChatMessage("{8c8c8c}AdminGT: {FFCB77}Nao foi possivel ler os perfis do GTA. Analise de no-reload indisponivel; veja o log.", -1)
	end
end

local function processWeaponMonitor()
	if not modules.NoReload or not weaponMonitorReady then return end
	local weapon, now = weaponMonitor.weapon, getGameTimer()
	if weapon and weapon >= 22 and weapon <= 34 and (weaponProfileLastWeapon ~= weapon or not weaponProfileRefreshAt
		or now < weaponProfileRefreshAt or now - weaponProfileRefreshAt >= 500) then
		weaponProfileLastWeapon, weaponProfileRefreshAt = weapon, now
		local ok, profiles = pcall(WeaponMonitor.loadGtaProfiles, var_0_0, weaponProfileReadable, weapon)
		if ok then
			weaponMonitor.profiles[weapon] = profiles[weapon]
		else
			weaponMonitor.profiles[weapon] = nil
			weaponMonitor:reset("perfil GTA indisponivel")
		end
	end
	weaponMonitor:update()
	for _, alert in ipairs(weaponMonitor:takeAlerts()) do
		if spectatorConfirmed and observedPlayer and observedPlayer.detailsLoaded and watchedPlayerId == alert.id then
			local detail = string.format("suspeita no-reload: arma %d, %d tiros na sequencia / capacidade %d; recarga GTA %.3f s; duracao %.3f s%s",
				alert.weapon, alert.count, alert.clip, alert.reloadMs / 1000, alert.durationMs / 1000,
				alert.unknownSkill and "; habilidade desconhecida, capacidade maxima" or "")
			print("[AdminGT] ID " .. alert.id .. ": " .. detail)
			local saved, recordedAt = saveAction(detail, observedPlayer)
			if saved then noReloadHistory:add(observedPlayer.nickname, recordedAt) end
			sampAddChatMessage(string.format("{FFCB77}AdminGT: {FFFFFF}Suspeita de no-reload: %s [%d], arma %d, %d tiros / capacidade %d. Confira a sequencia.",
				observedPlayer.nickname, alert.id, alert.weapon, alert.count, alert.clip), -1)
			pcall(addOneOffSound, 0, 0, 0, 1052)
		end
	end
end

local function processSprintMonitor()
    if not modules.Sprint then return end
    local now = sprintMonitor.clock()

    if lastSprintPoll
        and (now - lastSprintPoll) % 4294967296 < 100 then
        return
    end

    lastSprintPoll = now

    sprintMonitor:update()

    for _, alert in ipairs(sprintMonitor:takeAlerts()) do
        if spectatorConfirmed
            and observedPlayer
            and observedPlayer.detailsLoaded
            and watchedPlayerId == alert.id then

            local detail = string.format(
                "suspeita stamina: sprint continuo %.3f s; limite > 40 s; revisar video",
                alert.durationMs / 1000
            )

            saveAction(detail, observedPlayer)

            print(
                "[AdminGT] ID " ..
                alert.id .. ": " .. detail
            )

            sampAddChatMessage(
                string.format(
                    "{FFCB77}AdminGT: {FFFFFF}Suspeita de stamina: %s [%d], %.1f s de sprint continuo. Confira o video.",
                    observedPlayer.nickname,
                    alert.id,
                    alert.durationMs / 1000
                ),
                -1
            )

            pcall(addOneOffSound, 0, 0, 0, 1052)
        end
    end
end


local function removeQueuedReport(id)
	for index = #reportQueue, 1, -1 do
		if reportQueue[index].id == id then table.remove(reportQueue, index) end
	end
end

-- Guarda denuncias que nao foram atendidas; repetidas somam no contador.
local function queueReport(id, info)
	if rptAffiliation.blocked(info.nickname)then return end
	local entry
	for index, item in ipairs(reportQueue) do
		if item.id == id then
			entry = table.remove(reportQueue, index)
			break
		end
	end
	entry = entry or {id = id, count = 0}
	entry.count = entry.count + 1
	entry.info = info
	entry.nickname = cleanPlayerText(info.nickname)
	entry.reason = cleanPlayerText(info.reason)
	rptFilter.serial=rptFilter.serial+1;entry.order=rptFilter.serial
	if not rptFilter.isRed(info.rptColor) then
		entry.cf=entry.cf or {id=id,count=0}
		entry.cf.count=entry.cf.count+1;entry.cf.info=info
		entry.cf.nickname=entry.nickname;entry.cf.reason=entry.reason;entry.cf.order=entry.order
	end
	reportQueue[#reportQueue + 1] = entry
	while #reportQueue > REPORT_QUEUE_SIZE do table.remove(reportQueue, 1) end
end

local function selectObservedPlayer(id, report, save)
	if not sampIsPlayerConnected(id) then return false end
	local changed = watchedPlayerId ~= id
	if changed then
		countdown = nil
		spectatorConfirmed = false
		clearTrackedBullets()
	end
	watchedPlayerId = id
	trackedPlayerId = id
	var_0_5.Other.Active = true
	if OtherBulletActive then OtherBulletActive.v = true end
	local old = not changed and observedPlayer or nil
	observedPlayer = {
		id = id,
		nickname = cleanPlayerText(safePlayerValue(sampGetPlayerNickname, id, report and report.nickname or old and old.nickname or ("ID " .. id))),
		ping = safePlayerValue(sampGetPlayerPing, id, "--"),
		score = safePlayerValue(sampGetPlayerScore, id, "--"),
		reason = report and report.reason or old and old.reason or "Observacao manual",
		reporter = report and report.reporter or old and old.reporter or "--",
		reporterId = report and report.reporterId or old and old.reporterId,
		recordedAt = report and os.date("%d/%m/%Y %H:%M:%S") or old and old.recordedAt or os.date("%d/%m/%Y %H:%M:%S"),
		vitals = old and old.vitals or nil,
		detailsLoaded = true
	}
	lastProfileRefresh = nil
	noReloadHistory:beginObservation(observedPlayer.nickname)
	if modules.Obs then obsBridge:observe(observedPlayer) end
	if save then saveObservation(observedPlayer) end
	return true
end

local function stageObservedPlayer(id, report, save, confirmed)
	local changed = watchedPlayerId ~= id
	local old = not changed and observedPlayer or nil
	-- Repeating /olhar for the same confirmed player may not produce another RPC.
	-- A new ID or nickname still needs explicit server confirmation.
	local sameIdentity=old and(not report or not report.nickname or cleanPlayerText(report.nickname)==old.nickname)
	if old and not sameIdentity then changed=true;old=nil end
	confirmed=confirmed==true or(spectatorConfirmed and sameIdentity)or false
	if not confirmed then spectatorConfirmed=false end
	if changed then
		countdown = nil
		vidaConfirm = nil
		spectatorConfirmed = false
		clearTrackedBullets()
		noReloadHistory:leaveObservation()
		obsBridge:stop("troca de alvo")
		shotStats = {id = id, shots = 0, hits = 0, hitDistance = 0, wallHits = 0}
		observedSince = nil
	end
	removeQueuedReport(id)
	watchedPlayerId = id
	trackedPlayerId = id
	weaponMonitor:setTarget(id)
	sprintMonitor:setTarget(id)
	observedPlayer = {
		id = id,
		nickname = cleanPlayerText(report and report.nickname or old and old.nickname or ("ID " .. id)),
		ping = old and old.ping or "--",
		score = old and old.score or "--",
		reason = report and report.reason or old and old.reason or "Observacao manual",
		reporter = report and report.reporter or old and old.reporter or "--",
		reporterId = report and report.reporterId or old and old.reporterId,
		recordedAt = old and old.recordedAt or os.date("%d/%m/%Y %H:%M:%S"),
		vitals = old and old.vitals or nil,
		detailsLoaded = confirmed and old and old.detailsLoaded==true or false
	}
	local previous = pendingProfile and pendingProfile.id == id and pendingProfile or nil
	pendingProfile = {id = id, report = report or previous and previous.report,
		save = save or previous and previous.save or false, confirmed = confirmed or false,
		requestNotice = not confirmed}
	if confirmed then spectatorConfirmed = true end
end

local function clearObservedPlayer(reason)
	if adminTeam then adminTeam.epoch=adminTeam.epoch+1 end
	local oldId = watchedPlayerId
	if oldId ~= nil then print("[AdminGT] Saiu do /olhar do ID " .. oldId .. ": " .. tostring(reason or "sem motivo")) end
	pendingProfile = nil
	weaponMonitor:setTarget(nil)
	sprintMonitor:setTarget(nil)
	noReloadHistory:leaveObservation()
	obsBridge:stop(reason or "observacao encerrada")
	watchedPlayerId = nil
	observedPlayer = nil
	spectatorConfirmed = false
	countdown = nil
	vidaConfirm = nil
	shotStats = nil
	observedSince = nil
	pendingTargets = {}
	if trackedPlayerId == oldId then
		-- Um ID que desconectou nao deve ficar reservado para o proximo ocupante.
		trackedPlayerId = nil
		clearTrackedBullets()
	end
end

local function processObservedProfile()
	if not pendingProfile then return end
	local request = pendingProfile
	if request.requestNotice then
		print("[AdminGT] /olhar solicitado para ID " .. request.id .. "; aguardando confirmacao do servidor.")
		request.requestNotice = false
	end
	if not request.confirmed then return end
	pendingProfile = nil
	if watchedPlayerId ~= request.id or not spectatorConfirmed then return end
	print("[AdminGT] Espectador confirmado para ID " .. request.id .. "; carregando dados fora do evento de rede.")
	local ok, message = xpcall(function()
		if not selectObservedPlayer(request.id, request.report, request.save) then
			clearObservedPlayer("jogador nao esta conectado")
			return
		end
		spectatorConfirmed = true
		if not observedSince or observedSince.id ~= request.id then
			observedSince = {id = request.id, at = os.time()}
		end
		print("[AdminGT] Dados do ID " .. request.id .. " carregados.")
	end, debug.traceback)
	if not ok then
		print("[AdminGT] Falha ao carregar ID " .. request.id .. ": " .. tostring(message))
		clearObservedPlayer("falha ao carregar dados")
	end
end

local function refreshObservedPlayer()
	if not observedPlayer or not observedPlayer.detailsLoaded or not spectatorConfirmed or not modEnabled then return end
	local now = getGameTimer()
	if lastProfileRefresh and now >= lastProfileRefresh and now - lastProfileRefresh < 1000 then return end
	lastProfileRefresh = now
	if not sampIsPlayerConnected(observedPlayer.id) then clearObservedPlayer("jogador desconectou"); return end
	local nick = cleanPlayerText(safePlayerValue(sampGetPlayerNickname, observedPlayer.id, observedPlayer.nickname))
	if nick ~= observedPlayer.nickname then clearObservedPlayer("outro jogador assumiu o ID"); return end
	observedPlayer.ping = safePlayerValue(sampGetPlayerPing, observedPlayer.id, observedPlayer.ping)
	observedPlayer.score = safePlayerValue(sampGetPlayerScore, observedPlayer.id, observedPlayer.score)
end

local function validObservedTarget()
	if not modEnabled or not spectatorConfirmed or not observedPlayer or not observedPlayer.detailsLoaded or watchedPlayerId ~= observedPlayer.id then return nil end
	if not sampIsPlayerConnected(watchedPlayerId) then clearObservedPlayer("jogador desconectou"); return nil end
	local nickname = cleanPlayerText(safePlayerValue(sampGetPlayerNickname, watchedPlayerId, observedPlayer.nickname))
	if nickname ~= observedPlayer.nickname then clearObservedPlayer("outro jogador assumiu o ID"); return nil end
	return observedPlayer
end

local function observedTargetWarning()
	local text="Nenhum jogador confirmado no /olhar."
	if pendingProfile and watchedPlayerId==pendingProfile.id then
		text=string.format("Aguardando %s do /olhar %d. Aguarde o painel confirmar.",
			spectatorConfirmed and "os dados" or "a confirmacao do servidor",pendingProfile.id)
	end
	sampAddChatMessage("{8c8c8c}AdminGT: {FFFFFF}"..text,-1)
end

local function sendObservedAction(command)
	local profile = validObservedTarget()
	if not profile then
		observedTargetWarning()
		return
	end
	local text
	if command == "ad" then
		text = "/ad Jogador " .. profile.nickname .. " - Sem anti jogo! Procure X1 - Se continuar irei aplicar vida 0."
	elseif command == "vida" then
		text = "/vida " .. profile.id .. " 0"
	elseif command == "olharoff" then
		text = "/olhar off"
	else
		text = "/" .. command .. " " .. profile.id
	end
	local ok, message = pcall(sampSendChat, text)
	if not ok then
		print("[AdminGT] Falha no atalho: " .. tostring(message))
	elseif command ~= "olhar" and command ~= "olharoff" then
		saveAction(text, profile)
	end
end

-- O 9 fica entre o 8 e o 0: o /vida so sai no segundo aperto dentro da janela.
local function requestVida()
	local profile = validObservedTarget()
	if not profile then
		observedTargetWarning()
		return
	end
	local now = getGameTimer()
	if vidaConfirm and vidaConfirm.id == profile.id and now >= vidaConfirm.at and now - vidaConfirm.at <= VIDA_CONFIRM_WINDOW then
		vidaConfirm = nil
		sendObservedAction("vida")
		return
	end
	vidaConfirm = {id = profile.id, at = now}
	sampAddChatMessage(string.format("{8c8c8c}AdminGT: {FFCB77}Aperte %s de novo em %g s para confirmar /vida %d 0 (%s).",
		keybinds:label("vida"), VIDA_CONFIRM_WINDOW / 1000, profile.id, profile.nickname), -1)
end

-- Avisa no chat da administracao qual denuncia esta sendo atendida.
local function sendReportNotice()
	local profile = validObservedTarget()
	if profile and rptAffiliation.blocked(profile.nickname)then return end
	if not profile then
		observedTargetWarning()
		return
	end
	if not profile.reporter or profile.reporter == "--" then
		sampAddChatMessage("{8c8c8c}AdminGT: {FFFFFF}Esse /olhar nao veio de uma denuncia; nao ha denunciante para citar.", -1)
		return
	end
	local text = string.format("@Estou lendo o RPT de %s no jogador %s", cleanPlayerText(profile.reporter), profile.nickname)
	local ok, message = pcall(sampSendChat, text)
	if not ok then print("[AdminGT] Falha ao avisar a administracao: " .. tostring(message)) end
end

local function olharNextReport()
	local visible=rptFilter.view()
	while #visible > 0 do
		-- Read the latest eligible report; excluded colors remain in the backlog.
		local entry = table.remove(visible)
		if sampIsPlayerConnected(entry.id)and not(adminTeam and adminTeam.api:unavailable(entry.info))then
			removeQueuedReport(entry.id)
			adminTeam.epoch=adminTeam.epoch+1
			print("[AdminGT] Atalho de RPT escolheu o ID " .. entry.id .. " da fila.")
			pendingTargets = {{id = entry.id, info = entry.info, repeatCurrent = false,manual=true,queueEntry=entry}}
			lastObservationCommand = nil
			sampAddChatMessage(string.format("{8c8c8c}AdminGT: {FFFFFF}Solicitando denuncia da fila: %s [%d] (%dx).",
				entry.nickname, entry.id, entry.count), -1)
			return
		end
	end
	sampAddChatMessage("{8c8c8c}AdminGT: {FFFFFF}Nenhuma denuncia na fila.", -1)
end

-- Numero inicial da contagem e intervalo (ms) entre cada /ad.
local COUNTDOWN_START = 10
local COUNTDOWN_INTERVAL = 1500

-- Optional local extensions receive only the host callbacks they need.
if optionalAuto then
	local ok, extension = pcall(optionalAuto.new, {
		canUse=function()return modEnabled and modules.AutoOlhar and(not hudUI or hudUI.settings.Mode~='cbf')end,
		modEnabled=function()return modEnabled end,
		target=function()return watchedPlayerId end,
		clear=function()pendingTargets={};lastObservationCommand=nil end,
		enqueue=function(id,info,repeatCurrent)pendingTargets[#pendingTargets+1]={id=id,info=info,repeatCurrent=repeatCurrent} end,
		message=function(text)sampAddChatMessage("{8c8c8c}AutoOlhar: {FFFFFF}"..text,-1)end,
		register=function(name,callback)sampRegisterChatCommand(name,callback)end,
		keyLabel=function(id)return keybinds:label(id)end
	})
	if ok and type(extension)=="table" then privateRuntime=extension
	else
		optionalAuto=nil;modules.AutoOlhar=false
		for index=#moduleOptions,1,-1 do if moduleOptions[index][1]=="AutoOlhar" then table.remove(moduleOptions,index) end end
	end
end

local function sendCountdownSecond(value)
	local ok, message = pcall(sampSendChat, "/ad " .. value)
	if not ok then
		print("[AdminGT] Falha na contagem /ad: " .. tostring(message))
		countdown = nil
		return false
	end
	return true
end

local function startObservedCountdown()
	-- Apertar 8 durante a contagem cancela os /ad restantes.
	if countdown and not countdown.finished then
		local stoppedAt = countdown.value
		countdown = nil
		sampAddChatMessage("{8c8c8c}AdminGT: {FFFFFF}Contagem /ad cancelada no " .. stoppedAt .. ".", -1)
		return
	end
	local profile = validObservedTarget()
	if not profile then
		observedTargetWarning()
		return
	end
	local now = getGameTimer()
	if not sendCountdownSecond(COUNTDOWN_START) then return end
	countdown = {id = profile.id, nickname = profile.nickname, lastSentAt = now, value = COUNTDOWN_START, finished = false}
	saveAction("contagem /ad " .. COUNTDOWN_START .. " ate 0", profile)
	sampAddChatMessage(string.format("{8c8c8c}AdminGT: {FFFFFF}Contagem /ad de %d ate 0 (a cada %g s) iniciada para %s.",
		COUNTDOWN_START, COUNTDOWN_INTERVAL / 1000, profile.nickname), -1)
end

local function updateObservedCountdown()
	if not countdown then return end
	if not modEnabled or not spectatorConfirmed or not observedPlayer or observedPlayer.id ~= countdown.id or observedPlayer.nickname ~= countdown.nickname then
		countdown = nil
		return
	end
	if countdown.finished then return end
	local now = getGameTimer()
	local elapsed = now - countdown.lastSentAt
	if elapsed < 0 then countdown = nil; return end
	if elapsed < COUNTDOWN_INTERVAL then return end
	local profile = validObservedTarget()
	if not profile or not countdown then countdown = nil; return end
	local nextValue = countdown.value - 1
	if not sendCountdownSecond(nextValue) then return end
	countdown.value = nextValue
	countdown.lastSentAt = now
	if nextValue == 0 then
		countdown.finished = true
		sampAddChatMessage("{8c8c8c}AdminGT: {FFFFFF}Contagem /ad finalizada: 0. Aperte "..keybinds:label("vida").." duas vezes para /vida ID 0.", -1)
	end
end

local ipLookup = {pending = nil, queue = {}, job = nil, numpadEnter = false, revision = 0}
local function resetIpLookup()
	ipLookup.pending, ipLookup.queue, ipLookup.numpadEnter = nil, {}, false
	ipLookup.revision = ipLookup.revision + 1
	-- A consulta em andamento é drenada para liberar o processo do curl.
	if ipLookup.job then ipLookup.job.discard = true end
end

local gradeCF = GradeCF.new({
    message = function(message)
        sampAddChatMessage("{8c8c8c}AdminGT CF: {FFFFFF}" .. message, -1)
    end,
    ready = function()
        if not modEnabled then return false, "mod desativado" end
        if not modules.GradeCF then return false, "habilite Grades do CF em /agt" end
        if not isSampAvailable() then return false, "conexao com o servidor indisponivel" end
        if spectatorConfirmed then return false, "saia do /olhar antes de criar as grades" end
        if not doesCharExist(PLAYER_PED) or not sampIsLocalPlayerSpawned() or isCharDead(PLAYER_PED) then
            return false, "o jogador precisa estar vivo e spawnado"
        end
        if isCharInAnyCar(PLAYER_PED) then return false, "saia do veiculo antes de criar as grades" end
        if isPauseMenuActive() then return false, "jogo pausado" end
        return true
    end,
    teleport = function(x, y, z, heading)
        requestCollision(x, y)
        loadScene(x, y, z)
        setCharCoordinatesNoOffset(PLAYER_PED, x, y, z)
        setCharHeading(PLAYER_PED, heading)
    end,
    position = function()
        local x, y, z = getCharCoordinates(PLAYER_PED)
        return x, y, z, getCharHeading(PLAYER_PED)
    end,
    send = function(command) sampSendChat(command) end
})

local function setModEnabled(enabled)
	adminTeam.epoch=adminTeam.epoch+1
	forum:setEnabled(enabled and modules.ForumEvents)
	if agenda then agenda:setEnabled(enabled and modules.AgendaCF) end
	modEnabled = enabled
	if privateRuntime then privateRuntime:setModEnabled(enabled) end
	if not enabled then
		cf:close("mod desativado")
		cf.window.v = false
		gradeCF:cancel("mod desativado")
		obsBridge:stop("mod desativado")
		resetIpLookup()
		printShare:reset()
		voice:reset()
		pendingWallChecks = {}
		vidaConfirm = nil
	end
	weaponMonitor:reset(enabled and "mod reativado" or "mod desativado")
	weaponMonitor:takeAlerts()
	sprintMonitor:reset(enabled and "mod reativado" or "mod desativado")
	sprintMonitor:takeAlerts()
	if enabled and modules.Obs then
		local profile = validObservedTarget()
		if profile then obsBridge:observe(profile) end
	end
	print("[AdminGT] Mod " .. (enabled and "ativado" or "desativado") .. " pela tecla DEL.")
	pendingTargets = {}
	lastObservationCommand = nil
	countdown = nil
	main_window_state.v = false
	hudUI.closeCursor(false);hudUI.cancelEdit()
	clearTrackedBullets()
	local status = enabled and "Mod ativado." or "Mod desativado. "..keybinds:label("toggle").." para reativar."
	sampAddChatMessage("{8c8c8c}AdminGT: {FFFFFF}" .. status, -1)
end

-- /verip pelo Enter do numpad: pega o IP da resposta do servidor, consulta a localizacao
-- aproximada e manda no chat dos admins.
local VERIP_WAIT = 15

function onWindowMessage(msg, wparam, lparam)
	if msg == 0x0008 or (msg == 0x001C and wparam == 0) then
		voiceFocused=false;F11:reset();voice:reset();keybinds:resetInput()
		keybinds.waiting=nil;keybinds.pending=nil
	elseif msg == 0x0007 or (msg == 0x001C and wparam ~= 0) then
		voiceFocused=true
	elseif voiceFocused then
		local action=keybinds:onMessage(msg,wparam,lparam)
		if action=="capture" and type(consumeWindowMessage)=="function" then consumeWindowMessage()
		elseif action=="media_down" then F11:press()
		elseif action=="media_up" then F11:release() end
	end
end

local function requestVerip()
	if not modules.GeoIP then return end
	local profile = validObservedTarget()
	if not profile then
		observedTargetWarning()
		return
	end
	if ipLookup.pending and os.time() - ipLookup.pending.at <= VERIP_WAIT then return end
	ipLookup.pending = {id = profile.id, nickname = profile.nickname, at = os.time()}
	local ok, message = pcall(sampSendChat, "/verip " .. profile.id)
	if not ok then
		ipLookup.pending = nil
		print("[AdminGT] Falha ao enviar /verip: " .. tostring(message))
	end
end

-- Resposta do servidor com IPv4 ou hash MD5, vinculada ao nick solicitado.
local function handleVeripMessage(text)
	local pending = ipLookup.pending
	if not pending then return false end
	if os.time() - pending.at > VERIP_WAIT then
		ipLookup.pending = nil
		return false
	end
	local nick, identifier, kind = IpLookup.parseServerMessage(text)
	if not nick then return false end
	nick = cleanPlayerText(nick):match("^%s*(.-)%s*$")
	if nick:lower() ~= pending.nickname:lower() then return false end
	ipLookup.pending = nil
	ipLookup.queue[#ipLookup.queue + 1] = {id = pending.id, nickname = pending.nickname,
		ip = kind == "ipv4" and identifier or nil, ipHash = kind == "md5" and identifier or nil}
	return true
end

local function ipText(value)
	local text = cleanPlayerText(u8:decode(value or "")):match("^%s*(.-)%s*$")
	return text ~= "" and text or "?"
end

local function sendIpInfo(request, info)
	local yes = function(value) return value and "sim" or "nao" end
	local place = string.format("@IP de %s [%d]: %s, %s, %s, bairro %s", request.nickname, request.id,
		ipText(info.country), ipText(info.region), ipText(info.city), info.district and info.district ~= "" and ipText(info.district) or "nao informado")
	local network = string.format("@Provedor: %s | Movel: %s | VPN/Proxy: %s | Hospedagem: %s",
		ipText(info.isp), yes(info.mobile), yes(info.proxy), yes(info.hosting))
	local lines
	if request.ipHash then
		local basis = "aproximada"
		if info.locationBasis == "proxy_exit" then basis = "saida do proxy"
		elseif info.locationBasis == "network_infrastructure" then basis = "infraestrutura catalogada" end
		place = string.format("@IP de %s [%d]: %s, %s, %s (%s).", request.nickname, request.id,
			ipText(info.country), ipText(info.region), ipText(info.city), basis)
		network = string.format("@Provedor: %s | Tipo: %s | Fonte: %s", ipText(info.isp), ipText(info.proxyType), ipText(info.source))
	end
	lines = {place, network}
	if request.ipHash and info.historical then
		lines[#lines + 1] = "@Registro historico RIPE; ultima aparicao em " .. ipText(info.sourceLastSeen) .. "."
	end
	print("[AdminGT] /verip " .. request.id .. ": " .. place .. " / " .. network)
	local revision = ipLookup.revision
	lua_thread.create(function()
		for index, line in ipairs(lines) do
			if index > 1 then wait(1200) end
			if not modEnabled or not modules.GeoIP or revision ~= ipLookup.revision then return end
			local ok, message = pcall(sampSendChat, line:sub(1, 140))
			if not ok then print("[AdminGT] Falha ao enviar info do IP: " .. tostring(message)) end
		end
	end)
end

-- Uma consulta por vez, no loop principal e sem travar o jogo.
local function processIpLookups()
	if not ipLookup.job then
		if not modEnabled or not modules.GeoIP then return end
		local request = table.remove(ipLookup.queue, 1)
		if not request then return end
		local job, message
		local outPath = observationLogPath() .. "\\verip_resposta.txt"
		if request.ipHash then
			job, message = IpLookup.startHash(request.ipHash, outPath)
		else
			job, message = IpLookup.start(request.ip, outPath)
		end
		if not job then
			sampAddChatMessage("{8c8c8c}AdminGT: {FF6B6B}Consulta do IP falhou: " .. tostring(message), -1)
			return
		end
		job.request = request
		ipLookup.job = job
		return
	end
	local ok, done = pcall(IpLookup.poll, ipLookup.job)
	if ok and not done then return end
	local job = ipLookup.job
	ipLookup.job = nil
	if job.discard or not modEnabled or not modules.GeoIP then return end
	local info, err, resultKind
	if ok then
		if job.request.ipHash then info, err, resultKind = IpLookup.parseHash(job) else info, err = IpLookup.parse(job) end
	else err = tostring(done) end
	if not info then
		if resultKind == "not_found" then
			sampAddChatMessage(string.format("{8c8c8c}AdminGT: {FFCB77}Hash de %s [%d] sem correspondencia nas bases locais.",
				job.request.nickname, job.request.id), -1)
			print("[AdminGT] Hash do ID " .. job.request.id .. " sem correspondencia local.")
			return
		end
		print("[AdminGT] Consulta do IP do ID " .. job.request.id .. " falhou: " .. tostring(err))
		sampAddChatMessage("{8c8c8c}AdminGT: {FF6B6B}Consulta do IP falhou (" .. tostring(err) .. ").", -1)
		return
	end
	if job.request.ipHash then
		local basis = "Localizacao aproximada da conexao"
		if info.locationBasis == "proxy_exit" then basis = "Ponto de saida do proxy"
		elseif info.locationBasis == "network_infrastructure" then basis = "Infraestrutura catalogada" end
		sampAddChatMessage(string.format("{8c8c8c}AdminGT: {FFFFFF}%s de %s [%d]: %s, %s, %s.",
			basis, job.request.nickname, job.request.id, ipText(info.country), ipText(info.region), ipText(info.city)), -1)
		sampAddChatMessage(string.format("{8c8c8c}AdminGT: {FFFFFF}Tipo: %s | Provedor: %s | Fonte: %s",
			ipText(info.proxyType), ipText(info.isp), ipText(info.source)), -1)
		if info.historical then
			sampAddChatMessage("{8c8c8c}AdminGT: {FFCB77}Registro historico RIPE; ultima aparicao em " .. info.sourceLastSeen .. ".", -1)
		end
	end
	sendIpInfo(job.request, info)
end

function var_0_2.onServerMessage(color, text)
	if not modEnabled then return end
	if modules.PrintShare then printShare:receive(text) end
	if modules.Voice then voice:receive(text) end
	local mention,beep=adminMentions.receive(text,adminMentions.localNick(),getGameTimer())
	if mention then
		if beep then adminMentions.pendingSound=true end
		return {0xFFCB77FF,"{FFCB77}[AGT @] "..mention}
	end
	if modules.GeoIP and ipLookup.pending and handleVeripMessage(text) then return end
	local targetId, info = reportedPlayerId(text)
	if targetId == nil then return end
	if rptAffiliation.blocked(info.nickname)then return false end

	info.receivedTick=adminOnline.now()
	info.rptColor=rptFilter.color(color)
	hudUI.record(info.nickname,'RPT',info.reason..' / por '..info.reporter,info.rptColor)
	-- A new eligible report may reread the current confirmed target for everyone.
	-- This is independent of the optional extension that selects another target.
	if targetId == watchedPlayerId then
		if hudUI.settings.Mode~='cbf'and modules.RptReread and spectatorConfirmed and rptFilter.accept(info) then
			pendingTargets[#pendingTargets+1]={id=targetId,info=info,repeatCurrent=true}
		end
		return
	end
	if hudUI.settings.Mode~='cbf'and rptFilter.accept(info) and privateRuntime and privateRuntime:onReport(targetId, info) then return end
	if targetId ~= watchedPlayerId then queueReport(targetId, info) end
	-- Mantem a mensagem original no chat e nao altera o pacote.
end

function var_0_2.onSendCommand(command)
	if sendingObservationCommand or type(command) ~= "string" then return end
	local id = command:match("^%s*/[oO][lL][hH][aA][rR]%s+(%d+)%s*$")
	id = tonumber(id)
	if id and id <= 65534 then
		adminTeam.epoch=adminTeam.epoch+1
		stageObservedPlayer(id, nil, false, false)
		pendingTargets = {}
		lastObservationCommand = nil
	end
end

function var_0_2.onSpectatePlayer(playerId, cameraType)
	if watchedPlayerId ~= playerId then pendingTargets = {} end
	stageObservedPlayer(playerId, nil, false, true)
end

function var_0_2.onTogglePlayerSpectating(state)
	if state == false or state == 0 then
		clearObservedPlayer("servidor encerrou o modo espectador")
	end
end

-- O servidor passa a mostrar o veiculo quando o jogador observado esta num carro ou moto; o alvo continua o mesmo.
-- Se o /olhar foi dado com o jogador ja dentro do veiculo, essa e a unica confirmacao que chega.
function var_0_2.onSpectateVehicle(vehicleId, cameraType)
	sprintMonitor:reset("jogador no veiculo")
	if watchedPlayerId == nil then return end
	if spectatorConfirmed then
		print("[AdminGT] Espectador mudou para o veiculo " .. tostring(vehicleId) .. "; mantendo o ID " .. watchedPlayerId .. ".")
		stageObservedPlayer(watchedPlayerId, nil, false, true)
		return
	end
	print("[AdminGT] Espectador confirmado pelo veiculo " .. tostring(vehicleId) .. " para o ID " .. watchedPlayerId .. ".")
	stageObservedPlayer(watchedPlayerId, nil, false, true)
end

function var_0_2.onPlayerQuit(playerId, reason)
	cf.monitor:remove(playerId)
	weaponMonitor:clearPlayer(playerId)
	sprintMonitor:interrupt(playerId, "jogador desconectou")
	removeQueuedReport(playerId)
	if watchedPlayerId == playerId then clearObservedPlayer("jogador saiu do servidor") end
end

function var_0_2.onConnectionLost()
	if cf.monitor.enabled then cf.disconnectReason = "conexao encerrada"; cf.monitor.players = {}; cf.monitor.alerts = {} end
	printShare:reset()
	voice:reset()
	adminMentions.reset()
	weaponMonitor:clearConnection()
	pendingConnectionNotice = "Conexao perdida (evento recebido do SA-MP)."
	reportQueue = {}
	hudUI.history={};hudUI.order={};hudUI.expanded=false;hudUI.closeCursor(false);hudUI.cancelEdit()
	clearObservedPlayer("conexao encerrada")
end

function var_0_2.onConnectionClosed()
	if cf.monitor.enabled then cf.disconnectReason = "conexao encerrada"; cf.monitor.players = {}; cf.monitor.alerts = {} end
	printShare:reset()
	voice:reset()
	adminMentions.reset()
	weaponMonitor:clearConnection()
	pendingConnectionNotice = "Conexao encerrada (evento recebido do SA-MP)."
	reportQueue = {}
	hudUI.history={};hudUI.order={};hudUI.expanded=false;hudUI.closeCursor(false);hudUI.cancelEdit()
	clearObservedPlayer("conexao encerrada")
end

function var_0_2.onConnectionRejected(reason)
	if cf.monitor.enabled then cf.disconnectReason = "conexao encerrada"; cf.monitor.players = {}; cf.monitor.alerts = {} end
	printShare:reset()
	voice:reset()
	adminMentions.reset()
	weaponMonitor:clearConnection()
	pendingConnectionNotice = "Conexao rejeitada pelo servidor; motivo=" .. tostring(reason)
	reportQueue = {}
	hudUI.history={};hudUI.order={};hudUI.expanded=false;hudUI.closeCursor(false);hudUI.cancelEdit()
	clearObservedPlayer("conexao encerrada")
end

-- Prints de evento (Numpad /): 1o aperto = tipo, torcidas, /ad de inicio e print;
-- 2o aperto = /ad de fim e print. Os links vao para um .txt semanal.
local EVENT_KINDS = {"CF", "X5", "CAMP"}
local EVENT_DIALOG_ID = 23817
local EVENT_AD_DELAY = 1500
local eventPrint = {state = nil, pending = {}, busy = false, hideHud = false, jobs = {}, lastPoll = nil, dirty = false}

-- Local presentation settings and a bounded session history. No disk IO in callbacks.
hudUI={editor=var_0_3.ImBool(false),expanded=false,history={},order={},serial=0,status=''}
function hudUI.number(value,fallback,low,high)
	value=tonumber(value)
	if not value or value~=value or math.abs(value)==math.huge then return fallback end
	return math.max(low,math.min(high,math.floor(value+0.5)))
end
var_0_5.HudSettings=type(var_0_5.HudSettings)=='table' and var_0_5.HudSettings or {}
hudUI.settings=var_0_5.HudSettings
hudUI.settings.Scale=hudUI.number(hudUI.settings.Scale,100,70,150)
hudUI.settings.X=hudUI.number(hudUI.settings.X,100,0,100)
hudUI.settings.Y=hudUI.number(hudUI.settings.Y,20,0,100)
if type(hudUI.settings.Discreet)~='boolean' then hudUI.settings.Discreet=true end
hudUI.settings.Mode=hudUI.settings.Mode=='cbf'and'cbf'or'admin'
keybinds:setContext(hudUI.settings.Mode)
function hudUI.save(changes)
	local previous={}
	for key,value in pairs(changes)do previous[key]=hudUI.settings[key];hudUI.settings[key]=value end
	local ok,saved=pcall(SaveToINI)
	if not ok or saved==false then
		for key,value in pairs(previous)do hudUI.settings[key]=value end
		hudUI.status='Falha ao salvar o painel. A configuracao anterior foi preservada.'
		return false
	end
	hudUI.status='Configuracao do painel salva.'
	return true
end
function hudUI.record(nickname,kind,detail,color)
	nickname=cleanPlayerText(nickname):sub(1,64)
	if nickname=='' then return end
	local key=nickname:lower()
	local rows=hudUI.history[key]
	if not rows then
		rows={};hudUI.history[key]=rows;hudUI.order[#hudUI.order+1]=key
		if #hudUI.order>100 then hudUI.history[table.remove(hudUI.order,1)]=nil end
	end
	hudUI.serial=hudUI.serial+1
	rows[#rows+1]={at=os.date('%H:%M:%S'),kind=kind,detail=cleanPlayerText(detail):sub(1,240),color=color,serial=hudUI.serial}
	if #rows>20 then table.remove(rows,1)end
end
function hudUI.recent(nickname)
	local visible={}
	local blocked=rptAffiliation.blocked(nickname)
	for _,entry in ipairs(hudUI.history[cleanPlayerText(nickname):lower()]or{})do
		if entry.kind~='RPT' or(not blocked and(rptFilter.mode~='cf' or not rptFilter.isRed(entry.color)))then visible[#visible+1]=entry end
	end
	return visible
end
cf.onAlert=function(nickname,kind,summary)hudUI.record(nickname,'CF '..kind,summary)end
function hudUI.syncAgendaCursor()
	if adminOnline and type(adminOnline.setCursor)=='function'then adminOnline:setCursor(hudUI.cursor==true)end
	if agenda and type(agenda.setCursor)=='function'then agenda:setCursor(hudUI.cursor==true)end
end
function hudUI.releaseCursorDrag()
	if not hudUI.cursorBefore then return end
	local changes={X=hudUI.settings.X,Y=hudUI.settings.Y}
	hudUI.settings.X=hudUI.cursorBefore.X;hudUI.settings.Y=hudUI.cursorBefore.Y
	if changes.X~=hudUI.settings.X or changes.Y~=hudUI.settings.Y then hudUI.save(changes)end
	hudUI.cursorBefore=nil;hudUI.cursorDrag=nil
end
function hudUI.closeCursor(save)
	if save then hudUI.releaseCursorDrag()
	elseif hudUI.cursorBefore then
		hudUI.settings.X=hudUI.cursorBefore.X;hudUI.settings.Y=hudUI.cursorBefore.Y
	end
	hudUI.cursor=false;hudUI.cursorBefore=nil;hudUI.cursorDrag=nil
	hudUI.syncAgendaCursor()
end
function hudUI.toggleCursor()
	if hudUI.cursor then hudUI.closeCursor(true)
	else hudUI.cursor=true;F11:reset();hudUI.syncAgendaCursor()end
end
function hudUI.hit(rect,mouse)
	return rect and mouse.x>=rect.x and mouse.x<=rect.x+rect.w and mouse.y>=rect.y and mouse.y<=rect.y+rect.h
end
function hudUI.drawCursor()
	if not hudUI.cursor then return end
	if not modEnabled or not(modules.Hud or(agenda and agenda.enabled and agenda.window.v)or(adminOnline and adminOnline.window.v))or not voiceFocused then hudUI.closeCursor(false);return end
	if main_window_state.v or hudUI.editor.v or cf.window.v or forum:isOpen() or (referee and referee.logWindow.v)
		or printShare.viewer.v or printShare.cursor or eventPrint.hideHud or printShare.capturing then
		hudUI.closeCursor(true);return
	end
	local ui=var_0_3
	-- The native card has no ImGui window; explicitly capture its mouse input.
	if type(ui.CaptureMouseFromApp)=='function' then ui.CaptureMouseFromApp(true)end
	local mouse=ui.GetMousePos()
	if adminOnline and(adminOnline.consumedMouse or(adminOnline.window.v and hudUI.hit(adminOnline.bounds,mouse)))and not hudUI.cursorDrag then return end
	local hits=hudUI.hits or{}
	local bounds=hudUI.bounds
	if agenda and agenda.cursor and hudUI.hit(agenda.bounds,mouse)and not hudUI.cursorDrag then return end
	if ui.IsMouseClicked(0)then
		for _,button in ipairs(hits.cbf or{})do
			if button.enabled and hudUI.hit(button,mouse)then
				if button.action=='config'then hudUI.closeCursor(true);main_window_state.v=true
				elseif referee then referee:request(button.action)end
				return
			end
		end
		if hudUI.hit(hits.config,mouse)then hudUI.closeCursor(true);main_window_state.v=true;return
		elseif hudUI.hit(hits.history,mouse)then hudUI.expanded=not hudUI.expanded;return
		elseif bounds and hudUI.hit(hits.header,mouse)then
			hudUI.cursorBefore={X=hudUI.settings.X,Y=hudUI.settings.Y}
			hudUI.cursorDrag={x=mouse.x-bounds.x,y=mouse.y-bounds.y}
		end
	end
	if hudUI.cursorDrag and bounds then
		if ui.IsMouseDown(0)then
			local sw=getScreenResolution()
			local horizontal=math.max(0,sw-bounds.w-bounds.margin*2)
			local vertical=math.max(0,bounds.bottom-bounds.h-12)
			hudUI.settings.X=horizontal>0 and hudUI.number((mouse.x-hudUI.cursorDrag.x-bounds.margin)*100/horizontal,100,0,100)or 0
			hudUI.settings.Y=vertical>0 and hudUI.number((mouse.y-hudUI.cursorDrag.y-12)*100/vertical,20,0,100)or 0
		else hudUI.releaseCursorDrag()end
	end
end

function hudUI.startEdit()
	hudUI.closeCursor(true)
	if hudUI.editor.v then return end
	hudUI.before={X=hudUI.settings.X,Y=hudUI.settings.Y}
	hudUI.editor.v=true;hudUI.drag=nil;main_window_state.v=false
	keybinds:resetInput();F11:reset()
end
function hudUI.cancelEdit()
	if hudUI.before then hudUI.settings.X=hudUI.before.X;hudUI.settings.Y=hudUI.before.Y end
	hudUI.editor.v=false;hudUI.drag=nil;hudUI.before=nil
end
function hudUI.finishEdit()
	local changes={X=hudUI.settings.X,Y=hudUI.settings.Y}
	if hudUI.before then hudUI.settings.X=hudUI.before.X;hudUI.settings.Y=hudUI.before.Y end
	if hudUI.save(changes)then hudUI.editor.v=false;hudUI.drag=nil;hudUI.before=nil;main_window_state.v=true end
end
function hudUI.anchor(sw,sh,width,height,bottom,margin)
	local x=margin+math.max(0,sw-width-margin*2)*hudUI.settings.X/100
	local y=12+math.max(0,bottom-height-12)*hudUI.settings.Y/100
	return math.floor(x),math.floor(y)
end
function hudUI.wrapped(text)
	var_0_3.PushTextWrapPos(0);var_0_3.TextUnformatted(u8(text));var_0_3.PopTextWrapPos()
end
function hudUI.drawEditor()
	if not hudUI.editor.v then return end
	if not modEnabled or not modules.Hud then hudUI.cancelEdit();return end
	local ui=var_0_3
	local sw,sh=getScreenResolution()
	local bounds=hudUI.bounds
	if bounds and not eventPrint.hideHud and not printShare.capturing then
		local mouse=ui.GetMousePos()
		if ui.IsMouseClicked(0)and mouse.x>=bounds.x and mouse.x<=bounds.x+bounds.w
			and mouse.y>=bounds.y and mouse.y<=bounds.y+math.min(bounds.h,40)then
			hudUI.drag={x=mouse.x-bounds.x,y=mouse.y-bounds.y}
		end
		if hudUI.drag then
			if ui.IsMouseDown(0)then
				local horizontal=math.max(0,sw-bounds.w-bounds.margin*2)
				local vertical=math.max(0,bounds.bottom-bounds.h-12)
				hudUI.settings.X=horizontal>0 and hudUI.number((mouse.x-hudUI.drag.x-bounds.margin)*100/horizontal,100,0,100)or 0
				hudUI.settings.Y=vertical>0 and hudUI.number((mouse.y-hudUI.drag.y-12)*100/vertical,20,0,100)or 0
			else hudUI.drag=nil end
		end
	end
	ui.SetNextWindowPos(ui.ImVec2(12,12),ui.Cond.FirstUseEver)
	ui.SetNextWindowSize(ui.ImVec2(math.min(370,sw-24),155),ui.Cond.Always)
	local visible=ui.Begin('Posicionar painel | AdminGT',hudUI.editor,ui.WindowFlags.NoResize+ui.WindowFlags.NoCollapse)
	if visible then
		ui.TextUnformatted('Arraste o cabecalho do cartao para mover.')
		ui.TextUnformatted('O painel sera mantido dentro da tela.')
		if ui.Button('Salvar posicao')then hudUI.finishEdit()end
		ui.SameLine()
		if ui.Button('Cancelar')then hudUI.cancelEdit();main_window_state.v=true end
		if hudUI.status~='' then hudUI.wrapped(hudUI.status)end
	end
	ui.End()
	if not hudUI.editor.v and hudUI.before then hudUI.cancelEdit();main_window_state.v=true end
end
function hudUI.isDiscreet(player,reports,countdown,event,recording)
	return hudUI.settings.Discreet and not player and reports==0 and not hudUI.cursor and not hudUI.editor.v and not main_window_state.v
		and not countdown and not event.state and not event.busy and #event.jobs==0 and not recording
end
function hudUI.drawSettings()
	local ui=var_0_3
	if not ui.CollapsingHeader('Painel: posicao, escala e historico')then return end
	ui.TextUnformatted('Modo atual: '..hudUI.settings.Mode:upper())
	if ui.Button('Modo Admin')then hudUI.setMode('admin')end
	ui.SameLine();if ui.Button('Modo CBF')then hudUI.setMode('cbf')end
	local scale=ui.ImInt(hudUI.settings.Scale)
	if ui.SliderInt('Escala do painel (%)',scale,70,150)then hudUI.save({Scale=scale.v})end
	local x,y=ui.ImInt(hudUI.settings.X),ui.ImInt(hudUI.settings.Y)
	if ui.SliderInt('Posicao horizontal (%)',x,0,100)then hudUI.save({X=x.v})end
	if ui.SliderInt('Posicao vertical (%)',y,0,100)then hudUI.save({Y=y.v})end
	if ui.Button('Arrastar painel com o mouse')then
		if modules.Hud and modEnabled then hudUI.startEdit()else hudUI.status='Ative o mod e o modulo Painel para reposicionar.'end
	end
	ui.SameLine()
	if ui.Button('Restaurar painel')then hudUI.save({Scale=100,X=100,Y=20,Discreet=true})end
	local discreet=ui.ImBool(hudUI.settings.Discreet)
	if ui.Checkbox('Modo discreto sem alvo e sem denuncias',discreet)then hudUI.save({Discreet=discreet.v})end
	local expanded=ui.ImBool(hudUI.expanded)
	if ui.Checkbox('Expandir historico do alvo no painel',expanded)then hudUI.expanded=expanded.v end
	ui.TextDisabled(keybinds:hudLabel('hudcursor')..' ativa o cursor: clique no historico ou arraste o cabecalho.')
	ui.TextDisabled('Ultimas 20 ocorrencias por nick, nesta sessao.')
	if observedPlayer then
		local rows=hudUI.recent(observedPlayer.nickname)
		hudUI.wrapped('Historico: '..observedPlayer.nickname)
		ui.BeginChild('historico_alvo_admingt',ui.ImVec2(0,130),true)
		for index=#rows,1,-1 do
			local entry=rows[index]
			hudUI.wrapped(entry.at..' ['..entry.kind..'] '..entry.detail)
		end
		if #rows==0 then ui.TextUnformatted('Nenhuma ocorrencia recebida nesta sessao.')end
		ui.EndChild()
	end
	if hudUI.status~=''then hudUI.wrapped(hudUI.status)end
end


local function eventMessage(text, color)
	sampAddChatMessage("{8c8c8c}AdminGT Evento: {" .. (color or "FFFFFF") .. "}" .. text, -1)
end

referee=Agenda.newReferee({ui=var_0_3,encode=function(text)return u8(text)end,
 message=function(text)sampAddChatMessage('{8c8c8c}AdminGT CBF: {FFFFFF}'..text,-1)end,
 send=function(command)return sampSendChat(command)end,
 canUse=function()return modEnabled and hudUI.settings.Mode=='cbf' and isSampAvailable()end,
 beforeDialog=function()hudUI.closeCursor(true);main_window_state.v=false;F11:reset()end})
function hudUI.setMode(mode)
 adminTeam.epoch=adminTeam.epoch+1
 adminOnline.nextAt=0
	if mode~='admin'and mode~='cbf'then return false end
	if not hudUI.save({Mode=mode})then return false end
	keybinds:setContext(mode)
	hudUI.closeCursor(true);hudUI.cancelEdit();referee:cancel();referee.logWindow.v=false
	pendingTargets={};lastObservationCommand=nil;countdown=nil;vidaConfirm=nil
	if referee.state.expulsion1 and referee.state.expulsion1~=''then referee.queueHeld=true end
	if referee.state.summaryPending=='1'then referee.summaryHeld=true end
	if mode=='cbf'then
		referee:init()
		if privateRuntime then privateRuntime:setModEnabled(false)end
	elseif privateRuntime then privateRuntime:setModEnabled(modEnabled)end
	eventMessage('Modo '..mode:upper()..' ativado.')
	return true
end

local function eventDirectory()
	local parent = observationLogPath()
	if not doesDirectoryExist(parent) then createDirectory(parent) end
	local directory = parent .. "\\Prints"
	if not doesDirectoryExist(directory) then createDirectory(directory) end
	return directory
end

local function eventName(event)
	return string.format("[%s] %s x %s", event.kind, event.teamA, event.teamB)
end

local function saveEventState()
	local ok, message = pcall(function()
		local saved, err = EventPrints.saveState(eventDirectory() .. "\\evento_aberto.txt", eventPrint.state, eventPrint.pending)
		if not saved then error(err) end
	end)
	eventPrint.dirty = not ok
	eventPrint.saveRetryAt = os.time() + 5
	if not ok and eventPrint.saveError ~= tostring(message) then
		print("[AdminGT] Falha ao salvar os eventos: " .. tostring(message))
	end
	eventPrint.saveError = not ok and tostring(message) or nil
	return ok
end

local function cleanTeamName(value)
	local text = cleanPlayerText(value):gsub("[%(%)%[%]]", "")
	return (text:match("^%s*(.-)%s*$") or ""):sub(1, 24)
end

-- Mostra um dialogo e espera a resposta; um dialogo do servidor por cima cancela.
local function eventDialog(caption, text, style)
	sampShowDialog(EVENT_DIALOG_ID, caption, text, "OK", "Cancelar", style)
	local shownAt = getGameTimer()
	while true do
		wait(0)
		local responded, button, list, input = sampHasDialogRespond(EVENT_DIALOG_ID)
		if responded then return button == 1, list, input end
		if getGameTimer() - shownAt > 500 and (not sampIsDialogActive() or sampGetCurrentDialogId() ~= EVENT_DIALOG_ID) then
			return false
		end
	end
end

local function sendEventAd(event, stage)
	local ok, message = pcall(sampSendChat, string.format("/ad [%s] %s x %s - %s - (%s)",
		event.kind, event.teamA, event.teamB, stage, event.day))
	if not ok or message == false then error("falha ao enviar o /ad: " .. tostring(message)) end
end

local function startEventUpload(event, which)
	local job, message = EventPrints.startUpload(event[which .. "Path"],
		eventDirectory() .. "\\upload_" .. which .. "_" .. tostring(event.time) .. ".txt")
	if not job then
		event[which .. "Error"] = message
		eventMessage("Falha ao enviar o print: " .. tostring(message), "FF6B6B")
		return false
	end
	eventPrint.jobs[#eventPrint.jobs + 1] = {job = job, event = event, which = which}
	return true
end

local function eventResult(event, which)
	if event[which .. "Link"] then return event[which .. "Link"] end
	if event[which .. "Error"] then
		local name = event[which .. "Path"] and event[which .. "Path"]:match("[^\\]+$")
		return "FALHOU " .. (name or "sem print")
	end
	return nil
end

-- Grava a linha quando o fim foi pedido e os dois envios terminaram (com link ou falha).
local function tryFinishEvent(event)
	if event.cancelled or not event.finished or event.written or (event.retryAt and os.time() < event.retryAt) then return end
	-- Reserva e confirma uma linha por vez, na ordem dos encerramentos.
	if eventPrint.pending[1] ~= event then return end
	local startText, endText = eventResult(event, "start"), eventResult(event, "end")
	if not startText or not endText then return end
	local ok, line, err = pcall(function()
		local path = EventPrints.weekFile(eventDirectory(), event.time)
		local prepared, prepareError = EventPrints.prepareEntry(path, event, startText, endText)
		if not prepared then return nil, prepareError end
		if not saveEventState() then return nil, "falha ao persistir a linha pendente" end
		return EventPrints.appendEntry(path, event, startText, endText)
	end)
	if ok and line and modules.ForumEvents then
		local found, localId = sampGetPlayerIdByCharHandle(PLAYER_PED)
		local nick = found and safePlayerValue(sampGetPlayerNickname, localId, "") or ""
		local queued, result, problem = pcall(forum.enqueue, forum, event, nick)
		if not queued or not result then
			ok, err = false, queued and problem or result
			line = tostring(err or "falha ao guardar o evento para o forum")
		end
	end
	if ok and line then
		event.written = true
		for index = #eventPrint.pending, 1, -1 do
			if eventPrint.pending[index] == event then table.remove(eventPrint.pending, index) end
		end
		saveEventState()
		print("[AdminGT] Evento salvo: " .. line)
		eventMessage("Salvo no .txt da semana: " .. line, "7BE0A1")
	else
		event.retryAt = os.time() + 5
		local failure = tostring(ok and err or line)
		if event.writeError ~= failure then
			print("[AdminGT] Falha ao salvar o evento: " .. failure)
			eventMessage("Falha ao salvar o evento no .txt. Uma nova tentativa sera feita em 5 s.", "FF6B6B")
		end
		event.writeError = failure
	end
end

-- Aperta o F8 do SA-MP (sem o painel na tela) e espera o arquivo terminar de ser gravado.
local function captureEventPrint(event, which)
	local label = which == "start" and "inicio" or "fim"
	local directory = EventPrints.screensDir()
	local before = EventPrints.listScreenshots(directory)
	wait(EVENT_AD_DELAY)
	eventPrint.hideHud = true
	wait(50)
	EventPrints.pressScreenshotKey(true)
	wait(80)
	EventPrints.pressScreenshotKey(false)
	local path, lastSize, ready = nil, nil, false
	local deadline = getGameTimer() + 10000
	while not ready and getGameTimer() < deadline do
		wait(250)
		if not path then
			path = EventPrints.findNewScreenshot(directory, before)
			if path then
				event[which .. "Path"] = path
				saveEventState()
			end
		end
		if path then
			eventPrint.hideHud = false
			ready, lastSize = EventPrints.fileReady(path, lastSize)
		end
	end
	eventPrint.hideHud = false
	if not ready then
		event[which .. "Path"] = path
		event[which .. "Error"] = "print nao encontrado"
		saveEventState()
		eventMessage("O print de " .. label .. " nao apareceu em " .. directory .. ". Tire com F8.", "FF6B6B")
		return
	end
	event[which .. "Path"] = path
	saveEventState()
	eventMessage("Print de " .. label .. " feito (" .. path:match("[^\\]+$") .. "). Enviando ao Cloudflare R2...")
	startEventUpload(event, which)
	saveEventState()
end

local function startEventPrint(seed)
	eventPrint.busy = true
	lua_thread.create(function()
		local ok, message = pcall(function()
			local kind, teamA, teamB
			if seed then
				kind=seed.kind
				teamA=cleanTeamName(u8:decode(seed.teamA));teamB=cleanTeamName(u8:decode(seed.teamB))
				if not ({CF=true,X5=true,CAMP=true})[kind] or teamA=="" or teamB=="" then error("Confronto invalido") end
			else
			local chosen, list = eventDialog("Evento: tipo", "CF\nX5\nCAMP", 2)
			kind = chosen and EVENT_KINDS[(tonumber(list) or -1) + 1]
			if not kind then eventMessage("Evento cancelado."); return end
			local okA, _, inputA = eventDialog("Evento " .. kind .. ": Torcida A", "{FFFFFF}Sigla da Torcida A (ex.: TFJ):", 1)
			teamA = okA and cleanTeamName(inputA) or ""
			if teamA == "" then eventMessage("Evento cancelado."); return end
			local okB, _, inputB = eventDialog("Evento " .. kind .. ": " .. teamA .. " x Torcida B", "{FFFFFF}Sigla da Torcida B (ex.: TJG):", 1)
			teamB = okB and cleanTeamName(inputB) or ""
			if teamB == "" then eventMessage("Evento cancelado."); return end
			end
			local now = os.time()
			local event = {kind = kind, teamA = teamA, teamB = teamB, day = os.date("%d/%m", now), time = now, agendaId = seed and seed.id or nil}
			sendEventAd(event, "Inicio")
			eventPrint.state = event
			saveEventState()
			print("[AdminGT] Evento aberto: " .. eventName(event))
			captureEventPrint(event, "start")
			eventMessage("Evento " .. eventName(event) .. " aberto. No fim, aperte "..keybinds:label("event").." de novo.")
		end)
		eventPrint.busy, eventPrint.hideHud = false, false
		if not ok then
			print("[AdminGT] Falha no print de evento: " .. tostring(message))
			eventMessage("Falha no print de evento; veja o moonloader.log.", "FF6B6B")
		end
	end)
end

local function finishEventPrint()
	local event = eventPrint.state
	eventPrint.busy = true
	lua_thread.create(function()
		local ok, message = pcall(function()
			sendEventAd(event, "Fim")
			event.finished = true
			eventPrint.pending[#eventPrint.pending + 1] = event
			eventPrint.state = nil
			saveEventState()
			if event.agendaId then
				agenda:init()
				if not agenda:markFinished(event.agendaId) then eventMessage("Evento encerrado; falha ao guardar a marcacao na agenda.") end
			end
			print("[AdminGT] Evento encerrado: " .. eventName(event))
			captureEventPrint(event, "end")
		end)
		eventPrint.busy, eventPrint.hideHud = false, false
		if not ok then
			print("[AdminGT] Falha no print de fim: " .. tostring(message))
			if event.finished then
				event.endError = event.endError or tostring(message)
				saveEventState()
			else
				eventMessage("O /ad de fim falhou; o evento continua aberto. Tente de novo.", "FF6B6B")
			end
		end
		tryFinishEvent(event)
	end)
end

local function onEventKey()
	if not modules.EventPrints then return end
	if eventPrint.busy or printShare.capturing then
		eventMessage("Aguarde: o print anterior ainda esta em andamento.")
	elseif eventPrint.state then
		finishEventPrint()
	else
		startEventPrint()
	end
end

local function cancelEventPrint()
	if not modules.EventPrints then eventMessage("Habilite Prints de eventos em /agt.");return false end
	if eventPrint.busy then eventMessage("Aguarde o print em andamento terminar.");return false end
	local event=eventPrint.state
	if not event then eventMessage("Nenhum evento aberto.");return false end
	eventPrint.state=nil
	if not saveEventState() then
		eventPrint.state=event
		saveEventState()
		eventMessage("Falha ao salvar o cancelamento. O evento continua aberto.","FF6B6B")
		return false
	end
	event.cancelled=true
	eventMessage("Evento "..eventName(event).." cancelado. Sem AD de fim e sem registro no TXT/forum.")
	return true
end

agenda = Agenda.new(var_0_3, tostring, {
	getActive=function()
		local state=eventPrint.state
		local view=state and {agendaId=state.agendaId,kind=state.kind,time=state.time,teamA=u8(state.teamA),teamB=u8(state.teamB)} or nil
		return view, eventPrint.busy or printShare.capturing or not modEnabled
			or not modules.EventPrints or not modules.AgendaCF or not isSampAvailable()
	end,
	action=function(stage, selected)
		local canStart, canFinish=agenda:permissions(selected)
		if stage=="start" and canStart then agenda.cursor=false;startEventPrint(selected)
		elseif stage=="finish" and canFinish then agenda.cursor=false;finishEventPrint()
		elseif stage=="cancel" and canFinish then cancelEventPrint()
		else eventMessage("Acao indisponivel. Confira o confronto aberto, a data e os modulos de eventos.") end
	end
})

agenda.onReleaseCursor=function()hudUI.closeCursor(true)end

-- Confere os envios em andamento sem travar o jogo.
local function processEventUploads()
	if #eventPrint.jobs == 0 and #eventPrint.pending == 0 and not eventPrint.dirty then return end
	local now = getGameTimer()
	if eventPrint.lastPoll and now >= eventPrint.lastPoll and now - eventPrint.lastPoll < 250 then return end
	eventPrint.lastPoll = now
	for index = #eventPrint.jobs, 1, -1 do
		local entry = eventPrint.jobs[index]
		local ok, done = pcall(EventPrints.pollUpload, entry.job)
		if not ok then
			entry.job.done, entry.job.error, done = true, tostring(done), true
		end
		if done then
			table.remove(eventPrint.jobs, index)
			local event, which = entry.event, entry.which
			if not event.cancelled then
			local label = which == "start" and "inicio" or "fim"
			if entry.job.link then
				event[which .. "Link"] = entry.job.link
				print("[AdminGT] Print de " .. label .. " de " .. eventName(event) .. ": " .. entry.job.link)
				eventMessage("Link do print de " .. label .. ": " .. entry.job.link, "7BE0A1")
			else
				event[which .. "Error"] = entry.job.error
				print("[AdminGT] Envio do print de " .. label .. " falhou: " .. tostring(entry.job.error))
				eventMessage("Envio do print de " .. label .. " falhou; veja o moonloader.log.", "FF6B6B")
			end
			saveEventState()
			tryFinishEvent(event)
			end -- cancelled uploads are drained without publishing event results
		end
	end
	for index = #eventPrint.pending, 1, -1 do tryFinishEvent(eventPrint.pending[index]) end
	if eventPrint.dirty and os.time() >= eventPrint.saveRetryAt then saveEventState() end
end

-- Retoma o evento aberto e os encerramentos que ainda aguardam envio ou escrita.
local function loadEventState()
	if eventPrint.loaded then return end
	local ok, event, pending = pcall(EventPrints.loadState, eventDirectory() .. "\\evento_aberto.txt")
	if not ok then print("[AdminGT] Falha ao ler os eventos: " .. tostring(event)); return end
	eventPrint.loaded = true
	eventPrint.state, eventPrint.pending = event, pending or {}
	local function resumeUpload(record, which)
		if record[which .. "Link"] or record[which .. "Error"] then return end
		if record[which .. "Path"] then
			startEventUpload(record, which)
		else
			record[which .. "Error"] = "jogo encerrado antes do print de " .. (which == "start" and "inicio" or "fim")
		end
	end
	if event then
		resumeUpload(event, "start")
		eventMessage("Evento " .. eventName(event) .. " (" .. event.day .. ") continua aberto. Aperte "..keybinds:label("event").." para o fim.")
	end
	for _, record in ipairs(eventPrint.pending) do
		resumeUpload(record, "start")
		resumeUpload(record, "end")
	end
	if event or #eventPrint.pending > 0 then saveEventState() end
end

local function setModuleEnabled(key, enabled)
	if modules[key] == enabled then return end
	if key == "EventPrints" and not enabled and eventPrint.busy then
		eventMessage("Aguarde o print em andamento terminar para desativar o modulo.")
		return
	end

	local previous = modules[key]
	modules[key] = enabled
	local ok, saved = pcall(SaveToINI)
	if not ok or saved == false then
		modules[key] = previous
		sampAddChatMessage("{8c8c8c}AdminGT: {FF6B6B}Nao foi possivel salvar o modulo. Verifique a pasta de configuracoes.", -1)
		return
	end

	if privateRuntime then privateRuntime:moduleChanged(key,enabled) end
	if key == "Trajectories" and not enabled then
		clearTrackedBullets()
	elseif key == "NoReload" then
		weaponMonitor:setTarget(enabled and watchedPlayerId or nil)
		if enabled and not weaponMonitorReady then initializeWeaponMonitor() end
	elseif key == "Sprint" then
		sprintMonitor:setTarget(enabled and watchedPlayerId or nil)
		lastSprintPoll = nil
	elseif key == "Wallshots" and not enabled then
		pendingWallChecks, lastWallshotAlert = {}, nil
	elseif key == "Obs" then
		if enabled then
			local profile = validObservedTarget()
			if profile then obsBridge:observe(profile) end
		else
			obsBridge:stop("gravacao automatica desativada no menu")
		end
	elseif key == "GeoIP" and not enabled then
		resetIpLookup()
	elseif key == "EventPrints" and enabled then
		loadEventState()
	elseif key == "ForumEvents" then
		forum:setEnabled(enabled and modEnabled)
	elseif key == "AgendaCF" then
		agenda:setEnabled(enabled and modEnabled)
	elseif key == "ModUpdates" then
		updater:setEnabled(enabled)
	elseif key == "PrintShare" and not enabled then
		printShare:reset()
	elseif key == "Voice" and not enabled then
		voice:reset()
	elseif key == "OnlineAdmins" and not enabled then
		adminOnline:reset()
	elseif key == "AdminMentions" and not enabled then
		adminMentions.reset()
	elseif key == "AdminKeys" and not enabled then
		countdown, vidaConfirm = nil, nil
	end
end

local hotkeyCodes = keybinds:codes()
local hotkeyDown = {}
local hotkeysNeedRelease = false

local function inputFlag(value)
	return value == true or (type(value) == "number" and value ~= 0)
end

local function interfaceInputActive(getter)
	return type(getter) == "function" and inputFlag(getter())
end

local function processAdminKeys()
	local edgeReader = type(wasKeyPressed) == "function" and wasKeyPressed or isKeyJustPressed
	local physicalReader = type(isKeyDown) == "function" and isKeyDown or nil
	if not physicalReader and type(edgeReader) ~= "function" then return end

	local pressed, held, anyDown = keybinds:sample(physicalReader,edgeReader)
	hotkeyDown=held
	local numpadEnter=pressed[0x100D]
	ipLookup.numpadEnter=false

	if not voiceFocused or main_window_state.v or cf.window.v or forum:isOpen() or (agenda:isOpen() and not hudUI.cursor) or (referee and(referee:busy()or referee.logWindow.v)) or interfaceInputActive(sampIsChatInputActive)
		or interfaceInputActive(sampIsDialogActive)
		or interfaceInputActive(isSampfuncsConsoleActive)
		or interfaceInputActive(isPauseMenuActive) then
		if hudUI.cursor then hudUI.closeCursor(true)end
		hotkeysNeedRelease = true
		queueClearHold = nil
		return
	end
	-- Team textdraw uses X, while keeping every administrative shortcut blocked.
	if adminOnline.window.v then
		if pressed[0x58] and not adminOnline:typing()then hudUI.toggleCursor()end
		hotkeysNeedRelease=true;queueClearHold=nil;return
	end
	-- The cursor toggle remains reachable while other administrative keys are blocked.
	if hudUI.cursor or hudUI.editor.v then
		if pressed[0x58] then
			if hudUI.editor.v then hudUI.cancelEdit()else hudUI.closeCursor(true)end
		end
		hotkeysNeedRelease=true;queueClearHold=nil;return
	end
	-- Ao fechar o chat, aguarda soltar todas as teclas antes de aceitar novo atalho.
	if hotkeysNeedRelease then
		if not anyDown then hotkeysNeedRelease = false end
		queueClearHold = nil
		return
	end

	if pressed[0x58] and modEnabled and(modules.Hud or(agenda.enabled and agenda.window.v)or adminOnline.window.v)and not printShare.viewer.v and not printShare.cursor then
		if hudUI.editor.v then hudUI.cancelEdit()else hudUI.toggleCursor()end
		queueClearHold=nil;F11:reset();return
	end
	if pressed[0x2E] then setModEnabled(not modEnabled); return end
	if not modEnabled then queueClearHold = nil; return end
	if modules.PrintShare and pressed[PrintShare.cursorKey] and (printShare.viewer.v or #printShare.notice > 0) then
		printShare:toggleCursor()
		queueClearHold = nil
		return
	end
	if printShare.viewer.v or printShare.cursor then queueClearHold = nil; return end

	if hudUI.settings.Mode=='cbf'then
		if pressed[112]then referee:request('warning');return end
		if pressed[113]then referee:request('ball_here');return end
		if pressed[114]then referee:request('ball_middle');return end
		if pressed[115]then referee:request('pi_a');return end
		if pressed[116]then referee:request('pi_b');return end
		if pressed[117]then referee:request('yellow');return end
		if pressed[118]then referee:request('red');return end
		if pressed[119]then referee:request('goal_a');return end
		if pressed[120]then referee:request('goal_b');return end
		if pressed[121]then referee:request('teams');return end
		return -- Administrative punishment shortcuts do not run in refereeing mode.
	end
	-- Numpad *: soltar antes de 5 s olha a proxima denuncia; segurar 5 s zera a fila.
	if physicalReader then
		local now = getGameTimer()
		if hotkeyDown[0x6A] then
			if not queueClearHold then
				queueClearHold = {since = now, cleared = false}
			elseif not queueClearHold.cleared and now - queueClearHold.since >= QUEUE_CLEAR_HOLD then
				queueClearHold.cleared = true
				local removed = #reportQueue
				reportQueue = {}
				sampAddChatMessage("{8c8c8c}AdminGT: {FFFFFF}Fila de denuncias zerada (" .. removed .. " jogadores).", -1)
			end
		elseif queueClearHold then
			if not queueClearHold.cleared then olharNextReport() end
			queueClearHold = nil
		end
	elseif pressed[0x6A] then
		olharNextReport()
	end
	if privateRuntime and privateRuntime:onKeys(pressed) then return end
	if pressed[0x6F] then
		onEventKey()
	elseif numpadEnter then
		requestVerip()
	elseif not modules.AdminKeys then
		return
	elseif pressed[0x31] or pressed[0x61] then
		sendObservedAction("tapa")
	elseif pressed[0x32] or pressed[0x62] then
		sendObservedAction("slaprt")
	elseif pressed[0x33] or pressed[0x63] then
		sendReportNotice()
	elseif pressed[0x34] or pressed[0x64] then
		sendObservedAction("antirt")
	elseif pressed[0x35] or pressed[0x65] then
		sendObservedAction("slap")
	elseif pressed[0x36] or pressed[0x66] then
		sendObservedAction("testert")
	elseif pressed[0x37] or pressed[0x67] then
		sendObservedAction("ad")
	elseif pressed[0x38] or pressed[0x68] then
		startObservedCountdown()
	elseif pressed[0x39] or pressed[0x69] then
		requestVida()
	elseif pressed[0x30] or pressed[0x60] then
		sendObservedAction("olhar")
	elseif pressed[0xBE] or pressed[0x6E] then
		sendObservedAction("olharoff")
	end
end

-- Tiro atraves de parede: testa se algo solido fica entre a arma e o ponto acertado.
local WALLSHOT_MARGIN = 0.6
local WALLSHOT_ALERT_COOLDOWN = 3000
local WALLSHOT_SOUND = 1052
local WALLSHOT_MAX_PENDING = 32

local function wallBetween(origin, target)
	local dx, dy, dz = target.x - origin.x, target.y - origin.y, target.z - origin.z
	local length = math.sqrt(dx * dx + dy * dy + dz * dz)
	if length < WALLSHOT_MARGIN * 2 + 0.5 then return false end
	-- Encurta as pontas para nao contar a propria arma nem o corpo do alvo.
	local a = WALLSHOT_MARGIN / length
	local b = 1 - a
	-- Ignora vidro e grades (see-through e shoot-through), carros e jogadores.
	local blocked = processLineOfSight(origin.x + dx * a, origin.y + dy * a, origin.z + dz * a,
		origin.x + dx * b, origin.y + dy * b, origin.z + dz * b,
		true, false, false, true, false, true, true, true)
	return blocked == true
end

-- Roda no loop principal, fora do evento de rede.
local function processWallChecks()
	if not modules.Wallshots or #pendingWallChecks == 0 then return end
	local checks = pendingWallChecks
	pendingWallChecks = {}
	if type(processLineOfSight) ~= "function" then return end
	for _, check in ipairs(checks) do
		if shotStats and shotStats.id == check.id then
			local ok, blocked = pcall(wallBetween, check.origin, check.target)
			if not ok then
				print("[AdminGT] Falha ao testar parede: " .. tostring(blocked))
			elseif blocked then
				shotStats.wallHits = (shotStats.wallHits or 0) + 1
				print(string.format("[AdminGT] Possivel tiro atraves de parede do ID %d (%d no total).", check.id, shotStats.wallHits))
				if observedPlayer and observedPlayer.id == check.id then saveAction("parede", observedPlayer) end
				local now = getGameTimer()
				if not lastWallshotAlert or now - lastWallshotAlert >= WALLSHOT_ALERT_COOLDOWN then
					lastWallshotAlert = now
					sampAddChatMessage(string.format("{FF6B6B}AdminGT: {FFFFFF}Acerto atraves de parede detectado (%d no total).", shotStats.wallHits), -1)
					pcall(addOneOffSound, 0, 0, 0, WALLSHOT_SOUND)
				end
			end
		end
	end
end

local function processAdminRuntime()
	if pendingConnectionNotice then
		print("[AdminGT] " .. pendingConnectionNotice)
		pendingConnectionNotice = nil
	end
	if not isSampAvailable() then
		weaponMonitor:clearConnection()
		if privateRuntime then privateRuntime:reset() end
		pendingTargets = {}
		lastObservationCommand = nil
		reportQueue = {}
		clearObservedPlayer("SA-MP indisponivel")
		return
	end
	if modEnabled then processObservedProfile() end
	processAdminKeys()
	if not modEnabled then return end
	if privateRuntime then privateRuntime:tick() end
	refreshObservedPlayer()
	updateObservedCountdown()
	processWallChecks()
	processWeaponMonitor()
	processSprintMonitor()
	if #pendingTargets == 0 or(adminTeam and adminTeam.api.waiting)then return end

	local now = getGameTimer()
	if lastObservationCommand and now >= lastObservationCommand and now - lastObservationCommand < 150 then
		return
	end
	lastObservationCommand = now
	local report = table.remove(pendingTargets, 1)
	if not rptFilter.accept(report.info) then return end
	local targetId = report.id
	-- Um report antigo nao deve fazer voltar ao alvo anterior depois de trocar /olhar.
	if report.repeatCurrent and (not modules.RptReread or not spectatorConfirmed or targetId ~= watchedPlayerId) then return end
	if not adminTeam.take(report)then return end
	local ok, message = pcall(function()
		if sampIsPlayerConnected(targetId) then
			local currentNickname=cleanPlayerText(sampGetPlayerNickname(targetId))
			if rptAffiliation.blocked(currentNickname)or(report.info and report.info.nickname and currentNickname:lower()~=report.info.nickname:lower())then return end
			sendingObservationCommand = true
			local sent, sendError = pcall(sampSendChat, "/olhar " .. targetId)
			sendingObservationCommand = false
			if not sent then error(sendError) end
			stageObservedPlayer(targetId, report.info, true, spectatorConfirmed and watchedPlayerId == targetId)
			if privateRuntime then privateRuntime:onSelected(report) end
		else
			if watchedPlayerId == targetId then clearObservedPlayer("jogador desconectou") end
			print("[AdminGT] Jogador ID " .. targetId .. " desconectado; comando ignorado.")
		end
	end)
	if not ok then
		print("[AdminGT] Falha ao enviar /olhar " .. targetId .. ": " .. tostring(message))
	end
end

-- Painel local, sem janela, cursor ou textdraw enviado ao servidor.
local function drawModHud()
	if not modEnabled or not modules.Hud or isPauseMenuActive() or type(renderCreateFont) ~= "function" then return end
	-- Fora do print de evento.
	if eventPrint.hideHud or printShare.capturing then return end
	hudUI.hits={cbf={}}
	local sw, sh = getScreenResolution()
	local size = math.max(5,math.floor(math.max(7, math.min(10, math.floor(sh / 110 + 0.5)))*hudUI.settings.Scale/100+0.5))
	if not hudFont or hudFontSize ~= size then
		if type(renderReleaseFont) == "function" then
			if hudFont then renderReleaseFont(hudFont) end
			if hudTitleFont then renderReleaseFont(hudTitleFont) end
		end
		hudFont = renderCreateFont("Tahoma", size, 0)
		hudTitleFont = renderCreateFont("Tahoma", size+2, 1)
		hudFontSize = size
		hudUI.fontActual=size
	end
	-- O tamanho pedido a renderCreateFont nao e a altura final dos caracteres.
	local fontHeight = type(renderGetFontDrawHeight) == "function" and renderGetFontDrawHeight(hudFont) or math.ceil(size * 1.4)
	if type(fontHeight) ~= "number" or fontHeight <= 0 then fontHeight = math.ceil(size * 1.4) end
	-- Keep readable bounds when large system fonts and user scaling combine.
	local maxFontHeight=math.max(16,math.floor(sh/(hudUI.settings.Mode=='cbf'and 35 or 28)))
	local actual=hudUI.fontActual or size
	while fontHeight>maxFontHeight and actual>5 do
		local reduced=math.max(5,math.min(actual-1,math.floor(actual*maxFontHeight/fontHeight)))
		if type(renderReleaseFont)=='function' then renderReleaseFont(hudFont);renderReleaseFont(hudTitleFont)end
		hudFont=renderCreateFont('Tahoma',reduced,0);hudTitleFont=renderCreateFont('Tahoma',reduced+2,1)
		actual=reduced;hudUI.fontActual=reduced
		fontHeight=type(renderGetFontDrawHeight)=='function' and renderGetFontDrawHeight(hudFont) or math.ceil(actual*1.4)
	end
	size=actual
	local measure = type(renderGetFontDrawTextLength) == "function"
		and function(value) return renderGetFontDrawTextLength(hudFont, value) end
		or function(value) return #value * size * 0.6 end

	local white, muted, accent, good, warn = 0xFFF2F5FA, 0xFF8FA0B5, 0xFF57D7EE, 0xFF7BE0A1, 0xFFFFCB77
	local bad = 0xFFFF6B6B
	local line = math.ceil(fontHeight)
	local row = line + math.max(2, math.floor(line * 0.35))
	local padding = math.max(5, math.floor(line * 0.7))
	local sectionGap = math.floor(row * 0.6)
	local columnGap = math.max(5, math.floor(line * 0.8))

	local player = observedPlayer
	local weaponView = weaponMonitor:view()
	local sprintView = sprintMonitor:view()
	local obsView = obsBridge:view(player and player.nickname)
	local previousNoReload = player and player.detailsLoaded and spectatorConfirmed
		and noReloadHistory:view(player.nickname, os.date("%d/%m/%Y")) or nil
	local noReloadBefore = previousNoReload and string.format("%d hoje / %d total", previousNoReload.previousToday, previousNoReload.previousTotal) or "--"
	local noReloadLast = previousNoReload and previousNoReload.previousLastAt and previousNoReload.previousLastAt:sub(1,16) or "--"
	local olharText = "--"
	if player then
		olharText = spectatorConfirmed and "OK" or "pendente"
		if spectatorConfirmed and observedSince and observedSince.id == player.id then
			local seconds = math.max(0, os.time() - observedSince.at)
			olharText = string.format("OK   %02d:%02d", math.floor(seconds / 60), seconds % 60)
		end
	end
	local historyText = "--"
	if player then
		local entry = observationHistory[player.nickname]
		historyText = entry and string.format("%dx hoje, %d total", entry.days[os.date("%d/%m/%Y")] or 0, entry.total) or "nenhum registro"
	end
    local cfStats = cf.monitor:stats()
	local info = {
        {"Modo CF", cf.monitor.enabled and string.format("%d monitorados | %d com colete", cfStats.tracked, cfStats.withArmor) or "DESATIVADO",
            cf.monitor.enabled and good or muted},
		{"Traces", trackedPlayerId ~= nil and ("somente ID " .. trackedPlayerId) or "todos"},
		{"Jogador", player and (player.nickname .. " [" .. player.id .. "]") or "--"},
		{"Olhar", olharText, player and (spectatorConfirmed and good or warn) or muted},
		{"Ping", player and (player.ping .. " ms   Score " .. player.score) or "--"},
		{"OBS", modules.Obs and obsView.label or "DESATIVADO", obsView.active and ((obsView.paused or obsView.reconnecting) and warn or good) or warn},
		{"Video", u8:decode(obsView.file)},
		{"Video ant.", u8:decode(obsView.previousLabel)},
		{"Tiros", player and shotSummary() or "--"},
		{"Arma", player and weaponView.weapon or "--"},
		{"Cap. pente", player and weaponView.capacity or "--"},
		{"Recarga GTA", player and weaponView.reload or "--"},
		{"Sequencia", player and weaponView.sequence or "--", weaponView.suspicious and bad or white},
		{"No-reload", not modules.NoReload and "DESATIVADO" or player and (weaponMonitorReady and weaponView.status or "perfis GTA indisponiveis") or "--", weaponView.suspicious and warn or muted},
		{"Parede", player and shotStats and (shotStats.wallHits or 0) > 0 and string.format("%d acerto(s) suspeito(s)", shotStats.wallHits) or (player and "nenhum" or "--"),
			player and shotStats and (shotStats.wallHits or 0) > 0 and bad or muted},
		{"Historico", historyText},
		{"Corrida", not modules.Sprint and "DESATIVADO" or player and sprintView.label or "--", sprintView.suspicious and warn or muted},
		{"NR antes", noReloadBefore, previousNoReload and previousNoReload.previousTotal > 0 and warn or muted},
		{"Ultimo NR", noReloadLast},
		{"Motivo", player and player.reason or "--"},
		{"Contagem", countdown and (countdown.value == 0 and "0 - finalizada" or tostring(countdown.value)) or "--", countdown and warn or muted},
		{"Evento", eventPrint.state and (eventName(eventPrint.state) .. " - falta FIM")
			or (eventPrint.busy and "fazendo print..." or (#eventPrint.jobs > 0 and ("enviando " .. #eventPrint.jobs .. " print(s)") or "--")),
			(eventPrint.state or eventPrint.busy or #eventPrint.jobs > 0) and warn or muted}
	}
	-- OBS rows follow the live bridge heartbeat, without keeping empty slots.
	if not modules.Obs or not obsView.connected then
		for index=#info,1,-1 do
			local label=info[index][1]
			if label=="OBS" or label=="Video" or label=="Video ant." then table.remove(info,index) end
		end
	end
	table.insert(info,2,{"Filtro RPT",rptFilter.mode=='cf' and "CF (sem vermelhos)" or "TODOS"})
	if not shootingMode then
		for index=#info,1,-1 do if shootingRows[info[index][1]] then table.remove(info,index) end end
	end
	if privateRuntime then table.insert(info,2,privateRuntime:hudRow(watchedPlayerId,good,warn)) end
	-- Mais recente primeiro, respeitando o filtro de cores.
	local visibleReports=rptFilter.view()
	local queue = {}
	for index = #visibleReports, 1, -1 do
		local entry = visibleReports[index]
		queue[#queue + 1] = {tostring(entry.id), string.format("%s x%d - %s", entry.nickname, entry.count, entry.reason..(adminTeam.api:claim(entry.nickname)and(' | '..(adminTeam.api:claim(entry.nickname).owner or''))or'')),
			entry.count > 1 and warn or white}
	end
	local queueTotal = 0
	for _, entry in ipairs(visibleReports) do queueTotal = queueTotal + entry.count end
	local now = getGameTimer()
	local queueTitle = string.format("FILA DE DENUNCIAS [%s]: %d (%d jogadores)", rptFilter.mode:upper(), queueTotal, #visibleReports)
	local queueTitleColor = accent
	if queueClearHold and not queueClearHold.cleared and now - queueClearHold.since >= 500 then
		local remaining = math.max(0, QUEUE_CLEAR_HOLD - (now - queueClearHold.since))
		queueTitle = string.format("ZERANDO A FILA EM %d s...", math.ceil(remaining / 1000))
		queueTitleColor = warn
	end
	local vidaArmed = vidaConfirm and now >= vidaConfirm.at and now - vidaConfirm.at <= VIDA_CONFIRM_WINDOW

	-- Size the columns independently and reserve readable space for values.
	local function fit(value, maxWidth)
		value=tostring(value or '')
		if maxWidth<=0 then return '' end
		if measure(value)<=maxWidth then return value end
		if measure('...')>maxWidth then return '' end
		while #value>0 and measure(value..'...')>maxWidth do value=value:sub(1,-2) end
		return value..'...'
	end
	local function wrap(value, maxWidth, limit)
		value=cleanPlayerText(value)
		local lines,current={},''
		for word in value:gmatch('%S+')do
			local joined=current==''and word or current..' '..word
			if current~=''and measure(joined)>maxWidth then lines[#lines+1]=current;current='' end
			while measure(word)>maxWidth and #word>1 do
				local count=#word
				while count>1 and measure(word:sub(1,count))>maxWidth do count=count-1 end
				if current~=''then lines[#lines+1]=current;current='' end
				lines[#lines+1]=word:sub(1,count);word=word:sub(count+1)
			end
			current=current==''and word or current..' '..word
		end
		if current~=''or #lines==0 then lines[#lines+1]=current end
		if limit and #lines>limit then
			local tail=table.concat(lines,' ',limit)
			while #lines>limit do table.remove(lines)end
			lines[limit]=fit(tail,maxWidth)
		end
		return lines
	end
	local margin=math.max(8,math.floor(sw*0.006))
	-- Two alternative keys per action; display abbreviations never change bindings.
	local dock = {}
	local function add(id, label, color)
		local keys=keybinds:hudLabel(id):gsub('Num','N'):gsub(' / ','/')
		dock[#dock+1]={keys,label,color or white}
	end
	if hudUI.settings.Mode=='cbf'then
		add('cbf_warning','Advertencia')
		add('cbf_here','Bola aqui')
		add('cbf_middle','Bola meio')
		add('cbf_pi_a','PI A')
		add('cbf_pi_b','PI B')
		add('cbf_yellow','Amarelo')
		add('cbf_red','Vermelho')
		add('cbf_goal_a','Gol A')
		add('cbf_goal_b','Gol B')
		add('cbf_teams','Times')
		add('media','Print/Voz');add('toggle','Liga mod');add('hudcursor','Cursor')
	else
	add('tapa','Tapa');add('ad','Aviso')
	add('slaprt','Slap RT');add('countdown','Contagem')
	add('notice','Lendo RPT');add('vida',vidaArmed and 'CONFIRMAR' or 'Vida 0 (2x)',vidaArmed and warn or white)
	add('antirt','Anti RT');add('olhar','Olhar ID')
	add('slap','Slap');add('olharoff','Olhar off')
	add('testert','Teste RT');add('report','Ultimo RPT')
	add('event','Inicio/Fim');add('ip','Ver IP')
	add('media','Print/Voz');add('toggle','Liga mod');add('hudcursor','Cursor')
	if privateRuntime then
		local private=privateRuntime:shortcut({label=function(_,id)return keybinds:hudLabel(id):gsub('Num','N'):gsub(' / ','/')end})
		if private then dock[#dock+1]={private[1],'AutoOlhar',white} end
	end
	end
	local gap=math.max(6,math.floor(line*0.7))
	local dockPadding=math.max(4,math.floor(line*0.4))
	local dockRow=line+4
	local limit=sw-margin*2
	local rows,columns,widths,dockWidth=2
	repeat
		columns=math.ceil(#dock/rows);widths={};dockWidth=dockPadding*2
		for col=1,columns do
			local w=0
			for r=1,rows do
				local item=dock[(col-1)*rows+r]
				if item then w=math.max(w,measure(item[1])+gap+measure(item[2])+gap) end
			end
			widths[col]=w;dockWidth=dockWidth+w
		end
		if dockWidth<=limit or columns==1 then break end
		rows=rows+1
	until rows>#dock
	dockWidth=math.min(dockWidth,limit)
	local dockHeight=rows*dockRow+dockPadding*2
	local dx=math.floor((sw-dockWidth)/2)
	local dy=sh-dockHeight-math.max(8,math.floor(sh*0.018))
	renderDrawBox(dx,dy,dockWidth,dockHeight,0xD0121924)
	renderDrawBox(dx,dy,2,dockHeight,accent)
	local cx=dx+dockPadding
	for col=1,columns do
		for r=1,rows do
			local item=dock[(col-1)*rows+r]
			if item then
				local cy=dy+dockPadding+(r-1)*dockRow
				local keyWidth=measure(item[1])
				renderDrawBox(cx-1,cy-1,keyWidth+4,line+2,0xB02C3949)
				renderFontDrawText(hudFont,item[1],cx+1,cy,accent)
				renderFontDrawText(hudFont,item[2],cx+keyWidth+gap,cy,item[3])
			end
		end
		cx=cx+widths[col]
		if col<columns then renderDrawBox(cx-math.floor(gap/2),dy+dockPadding,1,dockHeight-dockPadding*2,0x25FFFFFF) end
	end

	-- Plan the card before drawing, so long names and small screens keep their bounds.
	local watching=player and spectatorConfirmed and watchedPlayerId==player.id
	local cardWidth=math.floor(math.min(sw-margin*2,math.max(250,math.min(340,sw*0.20),line*18)))
	local inset=math.max(10,math.floor(line*0.8))
	local cardInner=cardWidth-inset*2
	local cardRow=line+math.max(4,math.floor(line*0.30))
	local titleHeight=type(renderGetFontDrawHeight)=='function' and renderGetFontDrawHeight(hudTitleFont) or line+3
	local function titleText(value,tx,ty,maxWidth,color)
		local function length(text)
			return type(renderGetFontDrawTextLength)=='function' and renderGetFontDrawTextLength(hudTitleFont,text) or measure(text)*(size+2)/size
		end
		value=cleanPlayerText(value)
		if length(value)>maxWidth then
			while #value>0 and length(value..'...')>maxWidth do value=value:sub(1,-2) end
			value=value..'...'
		end
		renderFontDrawText(hudTitleFont,value,tx,ty,color or white)
	end
	local steps,total={},inset
	local bottom=math.min(math.floor(sh*0.90),dy-sectionGap)
	local maxHeight=bottom-12
	local discreet=hudUI.isDiscreet(player,#queue,countdown,eventPrint,obsView.active)
	local function push(kind,data,height,priority)
		steps[#steps+1]={kind=kind,data=data,height=height,priority=priority or 0};total=total+height
	end
	local function copy(value,color,priority)
		for _,text in ipairs(wrap(value,cardInner,2))do push('text',{text,color or white},cardRow,priority)end
	end
	local function rule()push('rule',{},math.max(9,math.floor(line*0.75)),4)end
	local function pair(label,value,color,priority)
		local labelWidth=math.min(measure(label),cardInner*0.38)
		local values=wrap(value,cardInner-labelWidth-columnGap,2)
		push('pair',{fit(label,labelWidth),values,labelWidth,color or white},cardRow*#values,priority)
	end
	local displayVersion='v'..require('lib.BulletTrack.github_source').version
	local autoState=privateRuntime and privateRuntime:hudRow(watchedPlayerId,good,warn) or nil
	if autoState and not modules.AutoOlhar then autoState={'AutoOlhar','DESATIVADO',warn}end
	if hudUI.settings.Mode=='cbf' then
		local match=referee.state
		push('header',{},math.max(cardRow,titleHeight)+5);rule()
		copy(match.finished=='1'and'JOGO ENCERRADO'or'ARBITRAGEM',match.finished=='1'and warn or muted)
		local half=math.floor((cardInner-columnGap)/2)
		local a=wrap(match.teamA~=''and match.teamA or'Torcida A',half,2)
		local b=wrap(match.teamB~=''and match.teamB or'Torcida B',half,2)
		push('cbfteams',{a,b},math.max(#a,#b)*cardRow)
		push('cbfscore',{tostring(match.scoreA)..'   x   '..tostring(match.scoreB)},math.max(cardRow,titleHeight)+6)
		local configured=referee:active()
		local pending=match.expulsion1 and match.expulsion1~=''
		local available=not referee:busy()and not pending
		local function buttons(items)
			push('cbfbuttons',items,cardRow+7)
		end
		buttons({{'Estadio: '..match.city:upper(),'city',muted,available},{'Editar times','teams',accent,available}})
		rule()
		buttons({{'Bola aqui','ball_here',white,available},{'Bola meio','ball_middle',white,available}})
		buttons({{'PI / '..(match.teamA~=''and match.teamA or'A'),'pi_a',white,configured and available},{'PI / '..(match.teamB~=''and match.teamB or'B'),'pi_b',white,configured and available}})
		buttons({{'Amarelo','yellow',warn,configured and available},{'Vermelho','red',bad,configured and available}})
		buttons({{'Gol / '..(match.teamA~=''and match.teamA or'A'),'goal_a',good,configured and available},{'Gol / '..(match.teamB~=''and match.teamB or'B'),'goal_b',good,configured and available}})
		buttons({{'Advertencia','warning',warn,available and match.finished~='1'},{'Corrigir placar','score',muted,configured and available}})
		buttons({{'Encerrar jogo','finish',bad,configured and available}})
		if pending then
			copy('EXPULSAO '..(referee.queueHeld and'PAUSADA'or'EM ENVIO'),warn)
			if referee.queueHeld then buttons({{'Retomar expulsao','resume',warn,true},{'Cancelar fila','dropPending',muted,true}})end
		end
		if match.summaryPending=='1'then
			copy(referee.summaryHeld and'RESUMO PAUSADO'or'ENVIANDO RESUMO / 2s entre mensagens',accent,2)
			local controls={{'Cancelar resumo','cancelSummary',muted,true}}
			if referee.summaryHeld then table.insert(controls,1,{'Retomar resumo','summary',accent,true})end
			buttons(controls)
		end
		rule()
		local recent=referee:recent(2)
		for _,entry in ipairs(recent)do copy(entry.at:sub(-8)..' / '..entry.kind..' / '..(entry.command~=''and entry.command or(entry.teamA..' '..entry.scoreA..' x '..entry.scoreB..' '..entry.teamB)),muted,3)end
		if #recent==0 then copy('Defina os times antes de apitar.',muted,3)end
		copy(referee.status,muted,3)
		buttons({{'LOG','log',accent,true},{'Configuracoes','config',muted,true}})
		copy(keybinds:hudLabel('hudcursor')..': cursor / arraste o cabecalho',muted,3)
	elseif discreet then
		push('discreet',{displayVersion},cardRow+3)
		if autoState then pair(autoState[1],autoState[2],autoState[3])end
	else
	push('header',{},math.max(cardRow,titleHeight)+5)
	rule()
	copy(watching and 'EM OBSERVACAO' or player and 'AGUARDANDO CONFIRMACAO' or 'SEM OBSERVACAO',muted)
	push('name',{player and player.nickname or 'Aguardando jogador',player and ('#'..player.id)},math.max(cardRow,titleHeight)+3)
	if watching then
		local sample=player.vitals
		local clock=require('lib.BulletTrack.obs_codec')
		if sample and clock.elapsed(clock.tick(),sample.at)>3000 then sample=nil end
		push('vitals',{sample and sample.health,sample and sample.armor},cardRow+10)
		local status=olharText:gsub('^OK%s*','')
		copy('Olhar ativo'..(status~='' and '  '..status or '')..'  |  '..tostring(player.ping)..' ms',good)
	elseif player then
		copy('Aguardando o servidor confirmar /olhar.',warn,1)
	else
		copy('Selecione um RPT ou use /olhar ID',muted,1)
	end
	push('pills',{'CF '..(cf.monitor.enabled and 'ativo' or 'desativado'),'RPT: '..(rptFilter.mode=='cf' and 'CF' or 'todos')},cardRow+5)
	if cf.monitor.enabled then copy(string.format('%d monitorados / %d com colete',cfStats.tracked,cfStats.withArmor),muted,2)end
	if autoState then pair(autoState[1],autoState[2],autoState[3],2)end
	if watching then
		copy('MOTIVO',muted,2);copy(player.reason or 'Observacao manual',white,2)
        local claim=adminTeam.api:claim(player.nickname)
        if claim and claim.status=='claimed'then pair('RPT',claim.mine and'Seu atendimento'or claim.owner,accent,2)end
		if historyText~='--' and historyText~='nenhum registro' then pair('Historico',historyText,white,3)end
		if modules.Sprint and ((sprintView.durationMs or 0)>0 or sprintView.suspicious) then pair('Corrida',sprintView.label,sprintView.suspicious and warn or muted,3)end
	end
	if countdown then pair('Contagem',countdown.value==0 and 'Finalizada' or tostring(countdown.value),warn)end
	if eventPrint.state or eventPrint.busy or #eventPrint.jobs>0 then
		for _,item in ipairs(info)do if item[1]=='Evento' then pair(item[1],item[2],warn)end end
	end
	if watching then
		local recent=hudUI.recent(player.nickname)
		rule()
		push('history',{'HISTORICO RECENTE '..(hudUI.expanded and '[-] ' or '[+] ')..#recent},cardRow,2)
		if hudUI.expanded then
			if #recent==0 then copy('Sem ocorrencias nesta sessao.',muted,3)end
			for index=#recent,math.max(1,#recent-5),-1 do
				local entry=recent[index]
				copy(entry.at..' ['..entry.kind..'] '..entry.detail,entry.kind=='RPT' and muted or warn,3+(#recent-index)*0.01)
			end
		else copy(keybinds:hudLabel('hudcursor')..': cursor / clique para expandir',muted,3)end
	end
	if modules.Obs and obsView.connected then
		rule();pair('OBS',obsView.label,obsView.active and good or muted)
		if obsView.file and obsView.file~='--' then copy(u8:decode(obsView.file),muted,3)end
		if obsView.previousLabel and obsView.previousLabel~='--' then pair('Video ant.',u8:decode(obsView.previousLabel),muted,3)end
	end
	-- Shooting details remain opt-in; reserve room for the footer and queue summary.
	local reserve=cardRow*3+inset*2
	local omitted=0
	if shootingMode and watching then
		rule()
		for _,item in ipairs(info)do
			if shootingRows[item[1]] then
				if total+cardRow*2+reserve<=maxHeight then pair(item[1],item[2],item[3])else omitted=omitted+1 end
			end
		end
	end
	rule()
	copy(queueClearHold and not queueClearHold.cleared and queueTitle or string.format('DENUNCIAS  %d  /  %d jogadores',queueTotal,#queue),queueTitleColor)
	local shown=0
	for index=1,math.min(3,#queue)do
		if total+cardRow+inset+cardRow*2>maxHeight then break end
		local entry=queue[index]
		local original=visibleReports[#visibleReports-index+1]
		push('queue',{'#'..entry[1]..' '..original.nickname,'x'..original.count},cardRow,2)
		shown=shown+1
	end
	if #queue>shown then copy('+'..(#queue-shown)..' jogadores na fila',muted,2)end
	if omitted>0 then copy('+'..omitted..' campos de tiro sem espaco',muted,3)end
	rule()
	push('footer',{},cardRow)
	end -- full card
	total=total+inset
	-- On unusually large text scaling, remove optional tail items while keeping a bounded card.
	while total>maxHeight and #steps>5 do
		local selected,priority=nil,-1
		for index,step in ipairs(steps)do if step.priority>priority then selected,priority=index,step.priority end end
		if priority<=0 then break end
		local removed=table.remove(steps,selected);total=total-removed.height
	end
	local x,y=hudUI.anchor(sw,sh,cardWidth,total,bottom,margin)
	hudUI.bounds={x=x,y=y,w=cardWidth,h=total,bottom=bottom,margin=margin}
	hudUI.hits.header={x=x,y=y,w=cardWidth,h=math.min(total,math.max(cardRow,titleHeight)+inset+5)}
	local left,right=x+inset,x+cardWidth-inset
	local cursor=y+inset
	local function rounded(bx,by,bw,bh,r,color)
		r=math.min(r,math.floor(bw/2),math.floor(bh/2))
		if r<1 then renderDrawBox(bx,by,bw,bh,color);return end
		renderDrawBox(bx,by+r,bw,bh-r*2,color)
		for yy=0,r-1 do
			local edge=math.ceil(r-math.sqrt(r*r-(r-yy-0.5)^2))
			renderDrawBox(bx+edge,by+yy,bw-edge*2,1,color)
			renderDrawBox(bx+edge,by+bh-yy-1,bw-edge*2,1,color)
		end
	end
	rounded(x,y,cardWidth,total,8,0x88586A7D)
	rounded(x+1,y+1,cardWidth-2,total-2,7,0xED171E28)
	local function text(value,tx,ty,color)renderFontDrawText(hudFont,value,tx,ty,color or white)end
	for _,step in ipairs(steps)do
		local data=step.data
		if step.kind=='discreet' then
			local name='AdminGT '..data[1];local mode=cf.monitor.enabled and 'CF ativo' or 'Sem RPTs'
			text(name,left,cursor,accent)
			text(fit(mode,cardInner-measure(name)-columnGap),right-measure(fit(mode,cardInner-measure(name)-columnGap)),cursor,muted)
		elseif step.kind=='header' then
			rounded(left,cursor+math.floor(line/2)-2,5,5,2,accent)
			local versionWidth=measure(displayVersion)
			titleText('AdminGT',left+12,cursor,cardInner-measure('ADMIN')-versionWidth-48,white)
			local brandWidth=type(renderGetFontDrawTextLength)=='function' and renderGetFontDrawTextLength(hudTitleFont,'AdminGT')or measure('AdminGT')*(size+2)/size
			text(displayVersion,left+18+brandWidth,cursor+1,muted)
			local label=hudUI.settings.Mode=='cbf'and'CBF'or'ADMIN';local w=measure(label)+12
			rounded(right-w,cursor-2,w,line+5,5,0xFF284451)
			text(label,right-w+6,cursor,accent)
		elseif step.kind=='cbfteams' then
			for index,value in ipairs(data[1])do text(value,left,cursor+(index-1)*cardRow,white)end
			for index,value in ipairs(data[2])do text(value,right-measure(value),cursor+(index-1)*cardRow,white)end
		elseif step.kind=='cbfscore' then
			local w=type(renderGetFontDrawTextLength)=='function'and renderGetFontDrawTextLength(hudTitleFont,data[1])or measure(data[1])
			titleText(data[1],left+math.max(0,(cardInner-w)/2),cursor,cardInner,white)
		elseif step.kind=='cbfbuttons' then
			local cell=#data==1 and cardInner or math.floor((cardInner-columnGap)/2)
			for index,button in ipairs(data)do
				local bx=left+(index-1)*(cell+columnGap)
				rounded(bx,cursor-1,cell,cardRow+3,4,button[4]and 0xFF2B3946 or 0xFF222A33)
				text(fit(button[1],cell-10),bx+5,cursor+1,button[4]and button[3]or muted)
				hudUI.hits.cbf[#hudUI.hits.cbf+1]={x=bx,y=cursor-1,w=cell,h=cardRow+3,action=button[2],enabled=button[4]}
			end
		elseif step.kind=='rule' then
			renderDrawBox(left,cursor+math.floor(step.height/2),cardInner,1,0x305C6D7C)
		elseif step.kind=='text' then text(data[1],left,cursor,data[2])
		elseif step.kind=='history' then
			text(fit(data[1],cardInner),left,cursor,accent)
			hudUI.hits.history={x=left,y=cursor,w=cardInner,h=cardRow}
		elseif step.kind=='name' then
			local idWidth=data[2] and measure(data[2])+columnGap or 0
			titleText(data[1],left,cursor,cardInner-idWidth,white)
			if data[2] then text(data[2],right-measure(data[2]),cursor,muted)end
		elseif step.kind=='pair' then
			text(data[1],left,cursor,muted)
			for index,value in ipairs(data[2])do text(value,left+data[3]+columnGap,cursor+(index-1)*cardRow,data[4])end
		elseif step.kind=='pills' then
			local half=math.floor((cardInner-columnGap)/2)
			for index,label in ipairs(data)do
				local px=left+(index-1)*(half+columnGap)
				rounded(px,cursor-1,half,cardRow,5,0xFF28343F)
				text(fit(label,half-12),px+6,cursor+1,index==1 and(cf.monitor.enabled and good or muted)or accent)
			end
		elseif step.kind=='vitals' then
			local half=math.floor((cardInner-columnGap)/2)
			for index,label in ipairs({'Vida','Colete'})do
				local px=left+(index-1)*(half+columnGap)
				local value=data[index];local number=value and tostring(math.floor(value+0.5))or '--'
				local color=index==1 and 0xFFF45D6C or 0xFF52BDEB
				text(label,px,cursor,color);text(number,px+half-measure(number),cursor,white)
				rounded(px,cursor+line+3,half,4,2,0xFF34404D)
				if value and value>0 then rounded(px,cursor+line+3,math.max(1,math.floor(half*math.min(100,value)/100)),4,2,color)end
			end
		elseif step.kind=='queue' then
			local countWidth=measure(data[2])
			text(fit(data[1],cardInner-countWidth-columnGap),left,cursor,white)
			text(data[2],right-countWidth,cursor,accent)
		elseif step.kind=='footer' then
			local config='/agt config';local w=measure(config)
			text(fit(keybinds:hudLabel('report'):gsub('Num','N'):gsub(' / ','/')..'  Ultimo RPT',cardInner-w-columnGap),left,cursor,muted)
			text(config,right-w,cursor,accent)
			hudUI.hits.config={x=right-w,y=cursor,w=w,h=cardRow}
		end
		cursor=cursor+step.height
	end

end

function main()
	if not isSampLoaded() or not isSampfuncsLoaded() then
		return
	end

	while not isSampAvailable() do
		wait(100)
	end

	sampAddChatMessage(string.format("{8c8c8c}AdminGT: {ffffff}Autor: {8c8c8c}Dima_Fax{ffffff}. Configurações: {8c8c8c}/agt{ffffff}."), 16777215)
	LoadingINI()
	activateVoiceDefaults()
	forum:setEnabled(modEnabled and modules.ForumEvents)
	agenda:setEnabled(modEnabled and modules.AgendaCF)
	updater:setEnabled(modules.ModUpdates)
	if modules.NoReload then initializeWeaponMonitor() end
	loadObservationHistory()
	initializeObsBridge()
	if modules.EventPrints then loadEventState() end
	Register_CMD()
	adminTeam.bindReferee()
	updater.canReload=function()
		return not eventPrint.busy and not eventPrint.state and #eventPrint.jobs==0 and #eventPrint.pending==0
			and watchedPlayerId==nil and not adminOnline.job and #adminTeam.api.actions==0 and not adminTeam.api.waiting and not referee:busy()and not(referee.state.summaryPending=='1'and not referee.summaryHeld)and not hudUI.cursor and not hudUI.editor.v and not voice.record and not voice.upload and not voice.download and not voice.playing
			and not printShare.capturing and not printShare.upload and not forum.active and not forum.network and not gradeCF.active
	end
	if AdminGTLoader and not AdminGTLoader.healthy() then error("Falha ao confirmar versao no loader.ini") end
	local voiceDirectory = observationLogPath()
    adminOnline.actor=function()
        if not isSampAvailable()then return end
        local ip,port=sampGetCurrentServerAddress()
        local nick=adminMentions.localNick()
        if type(ip)~='string'or not tonumber(port)or nick==''then return end
        return {room=ip..':'..tostring(port),nick=u8(nick),mode=hudUI.settings.Mode,voice=modules.Voice==true,clan=rptAffiliation.clan()or''}
    end

	while true do
		wait(1)
		if adminMentions.pendingSound then
			adminMentions.pendingSound=nil
			if modEnabled and modules.AdminMentions and adminMentions.settings.Sound then pcall(addOneOffSound,0,0,0,1052)end
		end
		if not main_window_state.v then keybinds.waiting=nil end
		local keysChanged=keybinds:apply(SaveToINI)
		if keybinds.restoreRequested then keybinds.restoreRequested=nil;keysChanged=keybinds:restore(SaveToINI) or keysChanged end
		if keysChanged then F11:reset();hotkeysNeedRelease=true;queueClearHold=nil;hotkeyCodes=keybinds:codes() end
		gradeCF:update()
		processAdminRuntime()
		processObsBridge()
		processEventUploads()
        local onlineOk=pcall(function()
            local actor=adminOnline.actor()
            pcall(require('lib.BulletTrack.r2_prints').updateRemote,modEnabled and actor and actor.room or nil)
            adminOnline:update(actor,modEnabled and modules.OnlineAdmins)
        end)
        if not onlineOk then adminOnline:fail()end
		hudUI.syncAgendaCursor()
		agenda:update()
		local cbfOk,cbfError=pcall(referee.update,referee)
		if not cbfOk then referee:cancel();if referee.lastError~=tostring(cbfError)then referee.lastError=tostring(cbfError);print("[AdminGT CBF] "..referee.lastError)end end
		updater:poll()
		local updateNotice=updater:takeNotice()
		if updateNotice then print("[AdminGT Update] "..updateNotice);eventMessage(updateNotice) end
		if not eventPrint.hideHud and not printShare.capturing then updater:draw() end
		local forumNotice = forum:poll()
		if forum.justLinked then forum.justLinked=nil;setModuleEnabled("ForumEvents",true);forum:setEnabled(modEnabled and modules.ForumEvents) end
		if forumNotice then print("[AdminGT Forum] " .. forumNotice);eventMessage(forumNotice) end
		processIpLookups()
		processCF()

		local connected = isSampAvailable()
		local voiceEnabled = connected and modEnabled and modules.Voice
		local canUseF11 = connected and modEnabled and voiceFocused and not hudUI.cursor and not hudUI.editor.v and not referee:busy()and not referee.logWindow.v and not main_window_state.v and not adminOnline.window.v and not cf.window.v and not forum:isOpen() and not agenda:isOpen()
			and not printShare.viewer.v and not printShare.cursor and not eventPrint.busy and not printShare.capturing
			and not interfaceInputActive(sampIsChatInputActive) and not interfaceInputActive(sampIsDialogActive)
			and not interfaceInputActive(isSampfuncsConsoleActive) and not interfaceInputActive(isPauseMenuActive)
		local tap, recordingHeld = F11:update(canUseF11, voiceEnabled)
		if voiceEnabled or voice.record or voice.playing or voice.upload or voice.download or voice.cancelRequested or voice.keyHeld then
			voice:update(recordingHeld, voiceEnabled, canUseF11, voiceDirectory)
		end
		if tap and modules.PrintShare then
			local found, id = sampGetPlayerIdByCharHandle(PLAYER_PED)
			local sender = found and sampGetPlayerNickname(id) or nil
			local target = validObservedTarget()
			printShare:start(eventDirectory(), sender, target and target.id)
		end
		if not connected and printShare.connected then printShare:reset() end
		printShare.connected = connected
		if printShare.upload or printShare.download or printShare.openRequest or printShare.texture then
			printShare:update(eventDirectory())
		end
		local showPrint = connected and modEnabled and modules.PrintShare and not printShare.capturing and not eventPrint.hideHud
			and (printShare.viewer.v or #printShare.notice > 0)
		var_0_3.Process = (adminTeam and adminTeam.api:hasToast())or adminOnline.window.v or adminMentions.visible(getGameTimer()) or referee.logWindow.v or hudUI.cursor or hudUI.editor.v or main_window_state.v or cf.window.v or forum:isOpen() or agenda:isOpen() or showPrint or (agenda.enabled and agenda.window.v and not eventPrint.hideHud and not printShare.capturing)
		var_0_3.ShowCursor = (adminOnline.window.v and adminOnline.cursor)or referee.logWindow.v or hudUI.cursor or hudUI.editor.v or main_window_state.v or cf.window.v or forum:isOpen() or agenda:isOpen() or (showPrint and (printShare.cursor or printShare.viewer.v)) or false
		var_0_3.DisableInput = not var_0_3.ShowCursor
		_, ID = sampGetPlayerIdByCharHandle(PLAYER_PED)
		cf.localId = ID

		if modEnabled and not isPauseMenuActive() then
			drawModHud()
			if modules.Trajectories and not printShare.capturing then
				local projection = readBulletProjection()
				local now = os.time()
				drawBulletGroup(MeBulletSync, var_0_5.Me, projection, now)
				drawBulletGroup(BulletSync, var_0_5.Other, projection, now)
			end
		end
	end
end

function var_0_3.OnDrawFrame()
	adminMentions.draw(eventPrint.hideHud or printShare.capturing)
	adminTeam.api:drawToast(eventPrint.hideHud or printShare.capturing or not modEnabled or isPauseMenuActive())
	cf:draw()
	referee:drawLog()
	if not eventPrint.hideHud and not printShare.capturing then adminOnline:draw()end
	forum:draw()
	if not eventPrint.hideHud and not printShare.capturing then agenda:draw() end
	local var_2_0, var_2_1 = getScreenResolution()
	hudUI.drawCursor()
	hudUI.drawEditor()
	if printShare.connected and modEnabled and modules.PrintShare and not eventPrint.hideHud then
		printShare:draw(var_2_0, var_2_1, printShare.cursor or main_window_state.v or cf.window.v or forum:isOpen() or (adminOnline.window.v and adminOnline.cursor)or agenda:isOpen())
	end

	if main_window_state.v then
		var_0_3.SetNextWindowPos(var_0_3.ImVec2(var_2_0 / 2, var_2_1 / 2), var_0_3.Cond.FirstUseEver, var_0_3.ImVec2(0.5, 0.5))
		var_0_3.SetNextWindowSize(var_0_3.ImVec2(shootingMode and 530 or 500, shootingMode and 520 or 430),
			settingsLayoutChanged and var_0_3.Cond.Always or var_0_3.Cond.FirstUseEver)
		settingsLayoutChanged = false
		local visible = var_0_3.Begin(u8("Configurações | AdminGT por Dima_Fax"), main_window_state)
		if not visible then var_0_3.End(); return end
		if var_0_3.CollapsingHeader(u8("Módulos"), var_0_3.TreeNodeFlags.DefaultOpen) then
			for _, option in ipairs(moduleOptions) do
				local key, label = option[1], option[2]
				if shootingMode or not shootingModules[key] then
					local checked = var_0_3.ImBool(modules[key])
					if var_0_3.Checkbox(u8(label), checked) then
						setModuleEnabled(key, checked.v)
					end
				end
			end
			var_0_3.TextDisabled(u8("As alterações dos módulos são salvas na hora."))
		end
		var_0_3.TextUnformatted(shootingMode and "Modo tiro: ATIVADO | /agt volta ao menu reduzido."
			or "Menu reduzido | /agt modotiro abre tiros e armas.")
		hudUI.drawSettings()
		adminMentions.drawSettings()
		if var_0_3.Button('Admins online (/agt admins)')then main_window_state.v=false;adminTeam.api:open('Admins');hudUI.syncAgendaCursor()end
		keybinds:draw(var_0_3,SaveToINI)
		var_0_3.TextUnformatted("Filtro de RPT: "..rptFilter.mode:upper().." | /agt rpt todos | /agt rpt cf")
		if var_0_3.CollapsingHeader("Agenda CF e atualizacoes") then
			var_0_3.TextUnformatted("/agt cf: mostrar/ocultar agenda | X move os dois paineis")
			var_0_3.PushTextWrapPos(0)
			var_0_3.TextUnformatted(u8(agenda.status))
			var_0_3.TextUnformatted(u8(updater:statusText()))
			var_0_3.PopTextWrapPos()
			if var_0_3.Button("Sincronizar agenda") then agenda:refresh() end
			var_0_3.SameLine()
			if var_0_3.Button(updater.phase=="ready" and "Aplicar e recarregar" or "Verificar atualizacao") then
				if updater.phase=="ready" then updater:install() else updater:check(true) end
			end
		end
		if var_0_3.CollapsingHeader(u8("Compartilhar prints")) then
			var_0_3.TextUnformatted(keybinds:label("media")..": toque para enviar um print.")
			var_0_3.TextUnformatted(u8("Segure "..keybinds:label("media").." para gravar voz, se o módulo estiver ativo."))
			var_0_3.TextUnformatted(keybinds:label("cursor").." ativa o cursor do aviso ou fecha o visualizador.")
		end
		var_0_3.Separator()
		if shootingMode then
			var_0_3.Text(u8(trackedPlayerId ~= nil and ("Filtro: jogador ID " .. trackedPlayerId) or "Filtro: todos os jogadores"))
			var_0_3.Text("/agt ID | /agt todos")
		end
		var_0_3.Text("/agt modocf | /agt logcf")
		var_0_3.Text("Modo CF: " .. (cf.monitor.enabled and "ATIVADO" or "DESATIVADO"))
        local cfStats = cf.monitor:stats()
        var_0_3.Text(string.format("CF: %d jogadores monitorados | %d com colete", cfStats.tracked, cfStats.withArmor))
		if privateRuntime then var_0_3.TextUnformatted(privateRuntime:menuStatus()) end
		var_0_3.Text(watchedPlayerId ~= nil and ("Olhando: ID " .. watchedPlayerId) or "Olhando: nenhum jogador")
		var_0_3.Separator()

		if shootingMode then
		if var_0_3.CollapsingHeader(u8("Meus disparos")) then
			if var_0_3.Checkbox(u8("Ativar rastreamento"), MeBulletActive) then
				var_0_5.Me.Active = MeBulletActive.v

				addOneOffSound(0, 0, 0, 1057)
				SaveToINI()
			end

			var_0_3.PushItemWidth(200)

			if var_0_3.SliderInt(u8("Duração das linhas (s)"), MeBulletTime, 1, 40) then
				var_0_5.Me.Time = MeBulletTime.v
			end

			if var_0_3.SliderInt(u8("Quantidade máxima de linhas"), MeBulletMaxLines, 1, 100) then
				var_0_5.Me.MaxLines = MeBulletMaxLines.v
				MeBulletSync = {
					lastId = 0,
					maxLines = var_0_5.Me.MaxLines
				}

				for iter_2_0 = 1, MeBulletSync.maxLines do
					MeBulletSync[iter_2_0] = {
						tType = 0,
						time = 0,
						color = -1,
						enable = false,
						o = {
							x,
							y,
							z
						},
						t = {
							x,
							y,
							z
						}
					}
				end
			end

			if var_0_3.SliderInt(u8("Espessura das linhas"), MeBulletThickness, 1, 10) then
				var_0_5.Me.Thickness = MeBulletThickness.v
			end

			var_0_3.Separator()

			if var_0_3.Checkbox(u8("Mostrar marcador na ponta"), MeBulletPolygonActive) then
				var_0_5.Me.PolygonActive = MeBulletPolygonActive.v

				addOneOffSound(0, 0, 0, 1057)
				SaveToINI()
			end

			if var_0_3.SliderInt(u8("Tamanho do marcador"), MeBulletPolygonSize, 1, 50) then
				var_0_5.Me.PolygonSize = MeBulletPolygonSize.v
			end

			if var_0_3.SliderInt(u8("Número de lados do marcador"), MeBulletPolygonType, 3, 50) then
				var_0_5.Me.PolygonType = MeBulletPolygonType.v
			end

			if var_0_3.SliderInt(u8("Rotação do marcador (graus)"), MeBulletPolygonTurn, 0, 360) then
				var_0_5.Me.PolygonTurn = MeBulletPolygonTurn.v
			end

			var_0_3.Separator()

			if var_0_3.Checkbox(u8("Usar a cor do jogador"), MeBulletColorClist) then
				var_0_5.Me.ColorClist = MeBulletColorClist.v

				addOneOffSound(0, 0, 0, 1057)
				SaveToINI()
			end

			if var_0_3.SliderInt(u8("Opacidade da cor do jogador"), MeBulletTransparencyClist, 0, 255) then
				var_0_5.Me.TransparencyClist = MeBulletTransparencyClist.v
			end

			if var_0_3.ColorEdit4(u8("Cor ao atingir jogador"), MeBulletColorPed) then
				var_0_5.Me.ColorPed = var_0_3.ImColor(var_0_3.ImColor.FromFloat4(MeBulletColorPed.v[3], MeBulletColorPed.v[2], MeBulletColorPed.v[1], MeBulletColorPed.v[4]):GetVec4()):GetU32()
			end

			if var_0_3.ColorEdit4(u8("Cor ao atingir jogador AFK"), MeBulletColorPedAFK) then
				var_0_5.Me.ColorPedAFK = var_0_3.ImColor(var_0_3.ImColor.FromFloat4(MeBulletColorPedAFK.v[3], MeBulletColorPedAFK.v[2], MeBulletColorPedAFK.v[1], MeBulletColorPedAFK.v[4]):GetVec4()):GetU32()
			end

			if var_0_3.ColorEdit4(u8("Cor ao atingir veículo"), MeBulletColorCar) then
				var_0_5.Me.ColorCar = var_0_3.ImColor(var_0_3.ImColor.FromFloat4(MeBulletColorCar.v[3], MeBulletColorCar.v[2], MeBulletColorCar.v[1], MeBulletColorCar.v[4]):GetVec4()):GetU32()
			end

			if var_0_3.ColorEdit4(u8("Cor ao atingir objeto estático"), MeBulletColorObjectStatic) then
				var_0_5.Me.ColorObjectStatic = var_0_3.ImColor(var_0_3.ImColor.FromFloat4(MeBulletColorObjectStatic.v[3], MeBulletColorObjectStatic.v[2], MeBulletColorObjectStatic.v[1], MeBulletColorObjectStatic.v[4]):GetVec4()):GetU32()
			end

			if var_0_3.ColorEdit4(u8("Cor ao atingir objeto dinâmico"), MeBulletColorObjectDinamic) then
				var_0_5.Me.ColorObjectDinamic = var_0_3.ImColor(var_0_3.ImColor.FromFloat4(MeBulletColorObjectDinamic.v[3], MeBulletColorObjectDinamic.v[2], MeBulletColorObjectDinamic.v[1], MeBulletColorObjectDinamic.v[4]):GetVec4()):GetU32()
			end

			var_0_3.PopItemWidth()
		end

		if var_0_3.CollapsingHeader(u8("Disparos de outros jogadores")) then
			if var_0_3.Checkbox(u8("Ativar rastreamento "), OtherBulletActive) then
				var_0_5.Other.Active = OtherBulletActive.v

				addOneOffSound(0, 0, 0, 1057)
				SaveToINI()
			end

			var_0_3.PushItemWidth(200)

			if var_0_3.SliderInt(u8("Duração das linhas (s) "), OtherBulletTime, 1, 40) then
				var_0_5.Other.Time = OtherBulletTime.v
			end

			if var_0_3.SliderInt(u8("Quantidade máxima de linhas "), OtherBulletMaxLines, 1, 100) then
				var_0_5.Other.MaxLines = OtherBulletMaxLines.v
				BulletSync = {
					lastId = 0,
					maxLines = var_0_5.Other.MaxLines
				}

				for iter_2_1 = 1, BulletSync.maxLines do
					BulletSync[iter_2_1] = {
						tType = 0,
						time = 0,
						color = -1,
						enable = false,
						o = {
							x,
							y,
							z
						},
						t = {
							x,
							y,
							z
						}
					}
				end
			end

			if var_0_3.SliderInt(u8("Espessura das linhas "), OtherBulletThickness, 1, 10) then
				var_0_5.Other.Thickness = OtherBulletThickness.v
			end

			var_0_3.Separator()

			if var_0_3.Checkbox(u8("Mostrar marcador na ponta "), OtherBulletPolygonActive) then
				var_0_5.Other.PolygonActive = OtherBulletPolygonActive.v

				addOneOffSound(0, 0, 0, 1057)
				SaveToINI()
			end

			if var_0_3.SliderInt(u8("Tamanho do marcador "), OtherBulletPolygonSize, 1, 50) then
				var_0_5.Other.PolygonSize = OtherBulletPolygonSize.v
			end

			if var_0_3.SliderInt(u8("Número de lados do marcador "), OtherBulletPolygonType, 3, 50) then
				var_0_5.Other.PolygonType = OtherBulletPolygonType.v
			end

			if var_0_3.SliderInt(u8("Rotação do marcador (graus) "), OtherBulletPolygonTurn, 0, 360) then
				var_0_5.Other.PolygonTurn = OtherBulletPolygonTurn.v
			end

			var_0_3.Separator()

			if var_0_3.Checkbox(u8("Usar a cor do jogador "), OtherBulletColorClist) then
				var_0_5.Other.ColorClist = OtherBulletColorClist.v

				addOneOffSound(0, 0, 0, 1057)
				SaveToINI()
			end

			if var_0_3.SliderInt(u8("Opacidade da cor do jogador "), OtherBulletTransparencyClist, 0, 255) then
				var_0_5.Other.TransparencyClist = OtherBulletTransparencyClist.v
			end

			if var_0_3.ColorEdit4(u8("Cor ao atingir jogador "), OtherBulletColorPed) then
				var_0_5.Other.ColorPed = var_0_3.ImColor(var_0_3.ImColor.FromFloat4(OtherBulletColorPed.v[3], OtherBulletColorPed.v[2], OtherBulletColorPed.v[1], OtherBulletColorPed.v[4]):GetVec4()):GetU32()
			end

			if var_0_3.ColorEdit4(u8("Cor ao atingir jogador AFK "), OtherBulletColorPedAFK) then
				var_0_5.Other.ColorPedAFK = var_0_3.ImColor(var_0_3.ImColor.FromFloat4(OtherBulletColorPedAFK.v[3], OtherBulletColorPedAFK.v[2], OtherBulletColorPedAFK.v[1], OtherBulletColorPedAFK.v[4]):GetVec4()):GetU32()
			end

			if var_0_3.ColorEdit4(u8("Cor ao atingir veículo "), OtherBulletColorCar) then
				var_0_5.Other.ColorCar = var_0_3.ImColor(var_0_3.ImColor.FromFloat4(OtherBulletColorCar.v[3], OtherBulletColorCar.v[2], OtherBulletColorCar.v[1], OtherBulletColorCar.v[4]):GetVec4()):GetU32()
			end

			if var_0_3.ColorEdit4(u8("Cor ao atingir objeto estático "), OtherBulletColorObjectStatic) then
				var_0_5.Other.ColorObjectStatic = var_0_3.ImColor(var_0_3.ImColor.FromFloat4(OtherBulletColorObjectStatic.v[3], OtherBulletColorObjectStatic.v[2], OtherBulletColorObjectStatic.v[1], OtherBulletColorObjectStatic.v[4]):GetVec4()):GetU32()
			end

			if var_0_3.ColorEdit4(u8("Cor ao atingir objeto dinâmico "), OtherBulletColorObjectDinamic) then
				var_0_5.Other.ColorObjectDinamic = var_0_3.ImColor(var_0_3.ImColor.FromFloat4(OtherBulletColorObjectDinamic.v[3], OtherBulletColorObjectDinamic.v[2], OtherBulletColorObjectDinamic.v[1], OtherBulletColorObjectDinamic.v[4]):GetVec4()):GetU32()
			end

			var_0_3.PopItemWidth()
		end

		var_0_3.Separator()

		end -- shooting options
		if var_0_3.Button(u8("Salvar configurações"), var_0_3.ImVec2(150, 20)) then
			sampAddChatMessage(string.format("{8c8c8c}AdminGT: {FFFFFF}Configurações salvas."), 16777215)
			addOneOffSound(0, 0, 0, 1057)
			SaveToINI()
		end

		var_0_3.End()
	end
end


function rptFilter.command(args)
	local requested=args:lower():match('^rpt%s+(%a+)$')
	if args:lower()~='rpt' and requested~='todos' and requested~='cf' then return false end
	if requested then
		local previous=rptFilter.mode
		rptFilter.mode=requested;var_0_5.ReportFilter.Mode=requested
		local ok,saved=pcall(SaveToINI)
		if not ok or saved==false then
			rptFilter.mode=previous;var_0_5.ReportFilter.Mode=previous
			sampAddChatMessage('{8c8c8c}AdminGT RPT: {FF6B6B}Falha ao salvar o filtro. A selecao anterior foi preservada.',-1)
			return true
		end
	end
	local description=rptFilter.mode=='cf' and 'CF: somente RPTs que nao sejam vermelhos.' or 'TODOS: RPTs vermelhos e demais cores.'
	sampAddChatMessage('{8c8c8c}AdminGT RPT: {FFFFFF}'..description..' /agt rpt todos | /agt rpt cf',-1)
	return true
end


function Register_CMD()
	sampRegisterChatCommand("agt", function(args)
		args = tostring(args or ""):match("^%s*(.-)%s*$")
		if args == "" or args:lower() == "config" then
			if hudUI.editor.v then hudUI.cancelEdit()end
			local wasShooting=shootingMode
			setShootingMode(false)
			main_window_state.v = wasShooting or not main_window_state.v
			return
		end
		if args:lower()=='admins'then adminTeam.api.tab='Admins';adminOnline:open();hudUI.syncAgendaCursor();return end
		local teamTabs={equipe='RPTs',recados='Recados',ajuda='Ajuda',perfis='Perfis'}
		if teamTabs[args:lower()]then adminTeam.api:open(teamTabs[args:lower()]);hudUI.syncAgendaCursor();return end
		if args:lower()=='painel' then
			if modEnabled and modules.Hud then hudUI.startEdit()else eventMessage('Ative o mod e o painel em /agt config.')end
			return
		end
		if args:lower()=='historico' then
			hudUI.expanded=not hudUI.expanded
			eventMessage(observedPlayer and ('Historico do alvo '..(hudUI.expanded and 'expandido.' or 'recolhido.'))or 'Entre no /olhar para ver o historico do alvo.')
			return
		end
		if args:lower()=='modo admin'or args:lower()=='modo cbf'then hudUI.setMode(args:lower():sub(6));return end
		if args:lower()=='cbf log'and hudUI.settings.Mode=='cbf'then referee:request('log');return end
		if args:lower()=='cbf encerrar'and hudUI.settings.Mode=='cbf'then referee:request('finish');return end
		if args:lower()=='cbf resumo'and hudUI.settings.Mode=='cbf'then referee:request('summary');return end
		if rptFilter.command(args) then return end
		if args:lower()=="modotiro" then
			setShootingMode(not shootingMode)
			main_window_state.v=true
			sampAddChatMessage("{8c8c8c}AdminGT: {FFFFFF}" .. (shootingMode and "Modo tiro: interface completa ativada." or "Modo tiro desativado: interface reduzida."),-1)
			return
		end
		if cf:command(args, modEnabled) then return end
		if args:lower() == "forum" then forum:open();return end
		if args:lower()=="cf" or args:lower()=="cf expandir" then
			if not modEnabled then eventMessage("Ative o mod com "..keybinds:label("toggle").." antes de abrir a agenda.");return end
			local disabled=not modules.AgendaCF
			if disabled then setModuleEnabled('AgendaCF',true)end
			if args:lower()=='cf expandir'then agenda:open(true)elseif disabled then agenda:open(false)else agenda:toggle()end
			hudUI.syncAgendaCursor();return
		end
		if args:lower()=="update" then
			if not modules.ModUpdates then eventMessage("Ative Atualizacao automatica em /agt config.");return end
			if updater.phase=="ready" then updater:install() else updater:check(true) end
			eventMessage(updater:statusText());return
		end
		if not modEnabled then
			sampAddChatMessage("{8c8c8c}AdminGT: {FFFFFF}Mod desativado. Use "..keybinds:label("toggle").." para reativar.", -1)
			return
		end

		if args:lower() == "gradecf" then
			gradeCF:start()
			return
		elseif args:lower() == "gradecf cancelar" then
			if not gradeCF:cancel("cancelado pelo administrador") then
				sampAddChatMessage("{8c8c8c}AdminGT CF: {FFFFFF}Nenhuma sequencia em andamento.", -1)
			end
			return
		end

		if args:lower() == "videos" or args:lower():sub(1, 7) == "videos " then
			local nick = args:sub(8):match("^%s*(.-)%s*$")
			if nick == "" then nick = observedPlayer and observedPlayer.detailsLoaded and observedPlayer.nickname or nil end
			if not nick then
				sampAddChatMessage("{8c8c8c}AdminGT: {FFFFFF}Use /agt videos NICK ou entre no /olhar de um jogador.", -1)
				return
			end
			local videos = obsBridge:videos(nick)
			if #videos == 0 then sampAddChatMessage("{8c8c8c}AdminGT: {FFFFFF}Nenhum video local registrado para " .. nick .. ".", -1); return end
			for index = 1, math.min(5, #videos) do
				local video = videos[index]
				sampAddChatMessage(string.format("{8c8c8c}Video %d: {FFFFFF}%s | NR: %s", index, u8:decode(video.path), video.nr_count), -1)
				print("[AdminGT] Video: " .. video.path .. " | Indice: " .. video.index_path .. " | NR: " .. video.nr_count)
			end
			return
		end

		if args:lower() == "evento cancelar" then
			cancelEventPrint()
			return
		end

		if args:lower() == "todos" then
			trackedPlayerId = nil
			clearTrackedBullets()
			sampAddChatMessage("{8c8c8c}AdminGT: {FFFFFF}Filtro removido. Exibindo todos os jogadores habilitados no menu.", -1)
			return
		end

		local playerId = args:match("^%d+$") and tonumber(args) or nil
		if not playerId or playerId > 65534 then
			sampAddChatMessage("{8c8c8c}AdminGT: {FFFFFF}Use /agt, /agt ID, /agt gradecf, /agt modocf, /agt logcf, /agt forum, /agt cf, /agt modotiro ou /agt update.", -1)
			return
		end

		if not sampIsPlayerConnected(playerId) then
			sampAddChatMessage("{8c8c8c}AdminGT: {FFFFFF}Esse jogador não está conectado. O filtro atual foi mantido.", -1)
			return
		end

		trackedPlayerId = playerId
		clearTrackedBullets()
		sampAddChatMessage(string.format("{8c8c8c}AdminGT: {FFFFFF}Exibindo apenas os disparos do jogador ID %d. Use /agt todos para remover o filtro.", playerId), -1)
	end)
	if privateRuntime then privateRuntime:register() end
end

-- Valida os pontos recebidos sem consultar ponteiros de outros jogadores.
local function finiteCoordinate(value)
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function validBullet(data)
	if data == nil then
		return false
	end

	local targetType = tonumber(data.targetType)
	if not targetType or targetType < 0 or targetType > 3 or targetType % 1 ~= 0 then
		return false
	end

	local origin, target = data.origin, data.target
	if origin == nil or target == nil then
		return false
	end

	return finiteCoordinate(origin.x) and finiteCoordinate(origin.y) and finiteCoordinate(origin.z)
		and finiteCoordinate(target.x) and finiteCoordinate(target.y) and finiteCoordinate(target.z)
end

local bulletErrors = {}
local function safelyCaptureBullet(context, callback, ...)
	local args = {...}
	local ok, message = xpcall(function()
		callback(unpack(args))
	end, debug.traceback)

	if not ok then
		local now = os.time()
		if not bulletErrors[context] or now - bulletErrors[context] >= 5 then
			bulletErrors[context] = now
			print("[AdminGT] Falha ao registrar " .. context .. ": " .. tostring(message))
		end
	end
	-- Nao retorna false nem uma tabela: os pacotes do jogo seguem intactos.
end

local function captureOwnBullet(arg_6_0)
	if trackedPlayerId ~= nil then
		local found, playerId = sampGetPlayerIdByCharHandle(PLAYER_PED)
		if not found or playerId ~= trackedPlayerId then
			return
		end
	end

	if var_0_5.Me.Active and MeBulletSync and validBullet(arg_6_0) then
		MeBulletSync.lastId = MeBulletSync.lastId + 1

		if MeBulletSync.lastId < 1 or MeBulletSync.lastId > MeBulletSync.maxLines then
			MeBulletSync.lastId = 1
		end

		local var_6_0 = MeBulletSync.lastId

		if var_0_5.Me.ColorClist then
			local hasPlayerId, playerId = sampGetPlayerIdByCharHandle(PLAYER_PED)
			local playerColor = hasPlayerId and sampGetPlayerColor(playerId) or -1
			local var_6_1, var_6_2, var_6_3, var_6_4 = explode_argb(playerColor)

			MeBulletSync[var_6_0].color = join_argb(var_6_1, var_6_2, var_6_3, var_0_5.Me.TransparencyClist)
		else
			if arg_6_0.targetType == 0 then
				MeBulletSync[var_6_0].color = var_0_5.Me.ColorObjectStatic
			end

			if arg_6_0.targetType == 1 and sampIsPlayerConnected(arg_6_0.targetId) then
				if sampIsPlayerPaused(arg_6_0.targetId) then
					MeBulletSync[var_6_0].color = var_0_5.Me.ColorPedAFK
				else
					MeBulletSync[var_6_0].color = var_0_5.Me.ColorPed
				end
			end

			if arg_6_0.targetType == 2 then
				MeBulletSync[var_6_0].color = var_0_5.Me.ColorCar
			end

			if arg_6_0.targetType == 3 then
				MeBulletSync[var_6_0].color = var_0_5.Me.ColorObjectDinamic
			end
		end

		MeBulletSync[var_6_0].tType = arg_6_0.targetType
		MeBulletSync[var_6_0].time = os.time() + var_0_5.Me.Time
		MeBulletSync[var_6_0].o.x, MeBulletSync[var_6_0].o.y, MeBulletSync[var_6_0].o.z = arg_6_0.origin.x, arg_6_0.origin.y, arg_6_0.origin.z
		MeBulletSync[var_6_0].t.x, MeBulletSync[var_6_0].t.y, MeBulletSync[var_6_0].t.z = arg_6_0.target.x, arg_6_0.target.y, arg_6_0.target.z
		MeBulletSync[var_6_0].enable = true
	end
end

local function captureOtherBullet(arg_7_0, arg_7_1)
	if var_0_5.Other.Active and BulletSync and validBullet(arg_7_1) and type(arg_7_0) == "number" and sampIsPlayerConnected(arg_7_0) then
		BulletSync.lastId = BulletSync.lastId + 1

		if BulletSync.lastId < 1 or BulletSync.lastId > var_0_5.Other.MaxLines then
			BulletSync.lastId = 1
		end

		local var_7_0 = BulletSync.lastId

		if var_0_5.Other.ColorClist then
			local var_7_1, var_7_2, var_7_3, var_7_4 = explode_argb(sampGetPlayerColor(arg_7_0))

			BulletSync[var_7_0].color = join_argb(var_7_1, var_7_2, var_7_3, var_0_5.Other.TransparencyClist)
		else
			if arg_7_1.targetType == 0 then
				BulletSync[var_7_0].color = var_0_5.Other.ColorObjectStatic
			end

			if arg_7_1.targetType == 1 then
				BulletSync[var_7_0].color = var_0_5.Other.ColorPed
			end

			if arg_7_1.targetType == 1 and sampIsPlayerConnected(arg_7_1.targetId) then
				if sampIsPlayerPaused(arg_7_1.targetId) then
					BulletSync[var_7_0].color = var_0_5.Other.ColorPedAFK
				else
					BulletSync[var_7_0].color = var_0_5.Other.ColorPed
				end
			end

			if arg_7_1.targetType == 2 then
				BulletSync[var_7_0].color = var_0_5.Other.ColorCar
			end

			if arg_7_1.targetType == 3 then
				BulletSync[var_7_0].color = var_0_5.Other.ColorObjectDinamic
			end
		end

		BulletSync[var_7_0].maxLines = var_0_5.Other.MaxLines
		BulletSync[var_7_0].tType = arg_7_1.targetType
		BulletSync[var_7_0].time = os.time() + var_0_5.Other.Time
		BulletSync[var_7_0].o.x, BulletSync[var_7_0].o.y, BulletSync[var_7_0].o.z = arg_7_1.origin.x, arg_7_1.origin.y, arg_7_1.origin.z
		BulletSync[var_7_0].t.x, BulletSync[var_7_0].t.y, BulletSync[var_7_0].t.z = arg_7_1.target.x, arg_7_1.target.y, arg_7_1.target.z
		BulletSync[var_7_0].enable = true
	end
end

function var_0_2.onSendBulletSync(data)
	if not modEnabled or not modules.Trajectories then return end
	safelyCaptureBullet("seus disparos", captureOwnBullet, data)
end

-- Conta os tiros do jogador observado, independente dos filtros de desenho.
local function recordShotStats(playerId, data)
	if not shotStats or shotStats.id ~= playerId or not validBullet(data) then return end
	shotStats.shots = shotStats.shots + 1
	if data.targetType == 1 then
		local dx, dy, dz = data.target.x - data.origin.x, data.target.y - data.origin.y, data.target.z - data.origin.z
		shotStats.hits = shotStats.hits + 1
		shotStats.hitDistance = shotStats.hitDistance + math.sqrt(dx * dx + dy * dy + dz * dz)
		-- Copia as coordenadas; o teste de parede roda depois, no loop principal.
		if modules.Wallshots and #pendingWallChecks < WALLSHOT_MAX_PENDING then
			pendingWallChecks[#pendingWallChecks + 1] = {id = playerId,
				origin = {x = data.origin.x, y = data.origin.y, z = data.origin.z},
				target = {x = data.target.x, y = data.target.y, z = data.target.z}}
		end
	end
end

-- Apenas dados Lua e relogio Win32 nos novos eventos; nenhum opcode GTA.
function var_0_2.onPlayerSync(playerId, data)
	-- Cache only the confirmed target's sync; no game opcode or IO in this callback.
	if modEnabled and spectatorConfirmed and observedPlayer and watchedPlayerId==playerId and data then
		local health,armor=tonumber(data.health),tonumber(data.armor)
		if health and armor and health==health and armor==armor and health>=0 and health<=255 and armor>=0 and armor<=255 then
			observedPlayer.vitals={health=health,armor=armor,at=require('lib.BulletTrack.obs_codec').tick()}
		else observedPlayer.vitals=nil end
	end
	if modEnabled then cf.monitor:onSync(playerId, data) end
	if modEnabled and modules.Sprint and spectatorConfirmed and watchedPlayerId == playerId then
		sprintMonitor:onSync(playerId, data)
	end
	if modEnabled and modules.NoReload and weaponMonitorReady and spectatorConfirmed and watchedPlayerId == playerId then
		weaponMonitor:onSync(playerId, data)
	end
end

function var_0_2.onPlayerStreamIn(playerId)
	if observedPlayer and observedPlayer.id==playerId then observedPlayer.vitals=nil end
    cf.monitor:remove(playerId)
end

function var_0_2.onPlayerDeathNotification(killerId, killedId)
	if observedPlayer and observedPlayer.id==killedId then observedPlayer.vitals=nil end
    cf.monitor:remove(killedId)
end

function var_0_2.onSendGiveDamage(playerId, damage, weaponId)
    if modEnabled then
        cf.monitor:onHit(cf.localId, tonumber(playerId), tonumber(weaponId), tonumber(damage), "giveDamage")
    end
end

function var_0_2.onAimSync(playerId, data)
	if modEnabled and modules.NoReload and weaponMonitorReady and data then weaponMonitor:onAim(playerId, tonumber(data.weaponState)) end
end

function var_0_2.onSetPlayerSkillLevel(playerId, skill, level)
	weaponMonitor:setSkill(playerId, skill, level)
end

function var_0_2.onPlayerStreamOut(playerId)
	if observedPlayer and observedPlayer.id==playerId then observedPlayer.vitals=nil end
	cf.monitor:remove(playerId)
	weaponMonitor:interrupt(playerId, "jogador fora de alcance")
	sprintMonitor:interrupt(playerId, "jogador fora de alcance")
end

function var_0_2.onPlayerDeath(playerId)
	if observedPlayer and observedPlayer.id==playerId then observedPlayer.vitals=nil end
	cf.monitor:remove(playerId)
	weaponMonitor:interrupt(playerId, "jogador morreu")
	sprintMonitor:interrupt(playerId, "jogador morreu")
end

function var_0_2.onVehicleSync(playerId, data)
	cf.monitor:remove(playerId)
	weaponMonitor:interrupt(playerId, "jogador no veiculo")
	sprintMonitor:interrupt(playerId, "jogador no veiculo")
end

function var_0_2.onPassengerSync(playerId, data)
	cf.monitor:remove(playerId)
	weaponMonitor:interrupt(playerId, "jogador no veiculo")
	sprintMonitor:interrupt(playerId, "jogador no veiculo")
end

local function recordWeaponShot(playerId, data)
	if modules.NoReload and weaponMonitorReady and spectatorConfirmed and observedPlayer and observedPlayer.detailsLoaded and validBullet(data) then
		weaponMonitor:onShot(playerId, tonumber(data.weaponId))
	end
end

function var_0_2.onBulletSync(playerId, data)
    if modEnabled and cf.monitor.enabled and validBullet(data) and tonumber(data.targetType) == 1 then
        cf.monitor:onHit(playerId, tonumber(data.targetId), tonumber(data.weaponId), nil, "bullet")
    end
	if not modEnabled then return end
	safelyCaptureBullet("sequencia de disparos", recordWeaponShot, playerId, data)
	safelyCaptureBullet("estatistica de tiros", recordShotStats, playerId, data)
	-- Descarta outros IDs antes da validacao, consulta de cor e criacao de registros.
	if not modules.Trajectories or (trackedPlayerId ~= nil and playerId ~= trackedPlayerId) then
		return
	end
	safelyCaptureBullet("disparos de outros jogadores", captureOtherBullet, playerId, data)
end

function explode_argb(arg_8_0)
	local var_8_0 = bit.band(bit.rshift(arg_8_0, 24), 255)
	local var_8_1 = bit.band(bit.rshift(arg_8_0, 16), 255)
	local var_8_2 = bit.band(bit.rshift(arg_8_0, 8), 255)
	local var_8_3 = bit.band(arg_8_0, 255)

	return var_8_1, var_8_2, var_8_3, var_8_0
end

function join_argb(arg_9_0, arg_9_1, arg_9_2, arg_9_3)
	local var_9_0 = arg_9_2
	local var_9_1 = bit.bor(var_9_0, bit.lshift(arg_9_1, 8))
	local var_9_2 = bit.bor(var_9_1, bit.lshift(arg_9_0, 16))

	return (bit.bor(var_9_2, bit.lshift(arg_9_3, 24)))
end

function LoadingINI()
	if not doesDirectoryExist("moonloader/config") then
		createDirectory("moonloader/config")
	end

	if not doesDirectoryExist("moonloader/config/BulletTrack") then
		createDirectory("moonloader/config/BulletTrack")
	end

	if not doesFileExist("moonloader/config/BulletTrack/Settings.ini") then
		var_0_1.save(var_0_5, "BulletTrack/Settings.ini")
	end

	if doesFileExist("moonloader\\config\\BulletTrack\\Settings.ini") then
		MeBulletActive = var_0_3.ImBool(var_0_5.Me.Active)
		MeBulletTime = var_0_3.ImInt(var_0_5.Me.Time)
		MeBulletMaxLines = var_0_3.ImInt(var_0_5.Me.MaxLines)
		MeBulletThickness = var_0_3.ImInt(var_0_5.Me.Thickness)
		MeBulletPolygonActive = var_0_3.ImBool(var_0_5.Me.PolygonActive)
		MeBulletPolygonSize = var_0_3.ImInt(var_0_5.Me.PolygonSize)
		MeBulletPolygonType = var_0_3.ImInt(var_0_5.Me.PolygonType)
		MeBulletPolygonTurn = var_0_3.ImInt(var_0_5.Me.PolygonTurn)
		MeBulletColorClist = var_0_3.ImBool(var_0_5.Me.ColorClist)
		MeBulletTransparencyClist = var_0_3.ImInt(var_0_5.Me.TransparencyClist)
		MeBulletColorPed = var_0_3.ImFloat4(var_0_3.ImColor(explode_argb(var_0_5.Me.ColorPed)):GetFloat4())
		MeBulletColorPedAFK = var_0_3.ImFloat4(var_0_3.ImColor(explode_argb(var_0_5.Me.ColorPedAFK)):GetFloat4())
		MeBulletColorCar = var_0_3.ImFloat4(var_0_3.ImColor(explode_argb(var_0_5.Me.ColorCar)):GetFloat4())
		MeBulletColorObjectStatic = var_0_3.ImFloat4(var_0_3.ImColor(explode_argb(var_0_5.Me.ColorObjectStatic)):GetFloat4())
		MeBulletColorObjectDinamic = var_0_3.ImFloat4(var_0_3.ImColor(explode_argb(var_0_5.Me.ColorObjectDinamic)):GetFloat4())
		OtherBulletActive = var_0_3.ImBool(var_0_5.Other.Active)
		OtherBulletTime = var_0_3.ImInt(var_0_5.Other.Time)
		OtherBulletMaxLines = var_0_3.ImInt(var_0_5.Other.MaxLines)
		OtherBulletThickness = var_0_3.ImInt(var_0_5.Other.Thickness)
		OtherBulletPolygonActive = var_0_3.ImBool(var_0_5.Other.PolygonActive)
		OtherBulletPolygonSize = var_0_3.ImInt(var_0_5.Other.PolygonSize)
		OtherBulletPolygonType = var_0_3.ImInt(var_0_5.Other.PolygonType)
		OtherBulletPolygonTurn = var_0_3.ImInt(var_0_5.Other.PolygonTurn)
		OtherBulletColorClist = var_0_3.ImBool(var_0_5.Other.ColorClist)
		OtherBulletTransparencyClist = var_0_3.ImInt(var_0_5.Other.TransparencyClist)
		OtherBulletColorPed = var_0_3.ImFloat4(var_0_3.ImColor(explode_argb(var_0_5.Other.ColorPed)):GetFloat4())
		OtherBulletColorPedAFK = var_0_3.ImFloat4(var_0_3.ImColor(explode_argb(var_0_5.Other.ColorPedAFK)):GetFloat4())
		OtherBulletColorCar = var_0_3.ImFloat4(var_0_3.ImColor(explode_argb(var_0_5.Other.ColorCar)):GetFloat4())
		OtherBulletColorObjectStatic = var_0_3.ImFloat4(var_0_3.ImColor(explode_argb(var_0_5.Other.ColorObjectStatic)):GetFloat4())
		OtherBulletColorObjectDinamic = var_0_3.ImFloat4(var_0_3.ImColor(explode_argb(var_0_5.Other.ColorObjectDinamic)):GetFloat4())
		MeBulletSync = {
			lastId = 0,
			maxLines = var_0_5.Me.MaxLines
		}

		for iter_10_0 = 1, MeBulletSync.maxLines do
			MeBulletSync[iter_10_0] = {
				tType = 0,
				time = 0,
				color = -1,
				enable = false,
				o = {
					x,
					y,
					z
				},
				t = {
					x,
					y,
					z
				}
			}
		end

		BulletSync = {
			lastId = 0,
			maxLines = var_0_5.Other.MaxLines
		}

		for iter_10_1 = 1, BulletSync.maxLines do
			BulletSync[iter_10_1] = {
				tType = 0,
				time = 0,
				color = -1,
				enable = false,
				o = {
					x,
					y,
					z
				},
				t = {
					x,
					y,
					z
				}
			}
		end
	end
end

function SaveToINI()
	return var_0_1.save(var_0_5, "BulletTrack/Settings.ini")
end

function calcScreenCoors(x, y, z)
	local projection = readBulletProjection()
	local cx, cy, depth = cameraPoint({x = x, y = y, z = z}, projection)
	if not finiteProjection(depth) or depth < BULLET_NEAR_PLANE then
		return -1, -1, -1
	end
	local sx, sy = cx * projection.width / depth, cy * projection.height / depth
	if not finiteProjection(sx) or not finiteProjection(sy) then
		return -1, -1, -1
	end
	return sx, sy, depth
end

function onQuitGame()
	updater:close()
	cf:close("jogo encerrado")
	gradeCF:cancel("jogo encerrado")
	voice:close()
	printShare:releaseTexture()
	obsBridge:close("jogo encerrado")
	thisScript():unload()
end

function onScriptTerminate(script, quitGame)
	if script == thisScript() then
		updater:close()
		cf:close("script encerrado")
		gradeCF:cancel("script encerrado")
		voice:close()
		printShare:releaseTexture()
		obsBridge:close(quitGame and "jogo encerrado" or "script encerrado")
	end
end

function apply_custom_style()
	var_0_3.SwitchContext()

	local var_14_0 = var_0_3.GetStyle()
	local var_14_1 = var_14_0.Colors
	local var_14_2 = var_0_3.Col
	local var_14_3 = var_0_3.ImVec4

	var_14_0.WindowRounding = 0
	var_14_0.WindowPadding = var_0_3.ImVec2(12, 12)
	var_14_0.WindowTitleAlign = var_0_3.ImVec2(0.5, 0.5)
	var_14_0.ChildWindowRounding = 0
	var_14_0.FrameRounding = 0
	var_14_0.ItemSpacing = var_0_3.ImVec2(10, 8)
	var_14_0.ScrollbarSize = 10
	var_14_0.ScrollbarRounding = 3
	var_14_0.GrabMinSize = 10
	var_14_0.GrabRounding = 0
	var_14_0.Alpha = 1
	var_14_0.FramePadding = var_0_3.ImVec2(6, 5)
	var_14_0.ItemInnerSpacing = var_0_3.ImVec2(6, 6)
	var_14_0.TouchExtraPadding = var_0_3.ImVec2(0, 0)
	var_14_0.IndentSpacing = 21
	var_14_0.ColumnsMinSpacing = 6
	var_14_0.ButtonTextAlign = var_0_3.ImVec2(0.5, 0.5)
	var_14_0.DisplayWindowPadding = var_0_3.ImVec2(22, 22)
	var_14_0.DisplaySafeAreaPadding = var_0_3.ImVec2(4, 4)
	var_14_0.AntiAliasedLines = true
	var_14_0.AntiAliasedShapes = true
	var_14_0.CurveTessellationTol = 1.25
	var_14_1[var_14_2.Text] = var_14_3(1, 1, 1, 1)
	var_14_1[var_14_2.TextDisabled] = var_14_3(1, 1, 1, 0.2)
	var_14_1[var_14_2.WindowBg] = var_14_3(0.1, 0.1, 0.1, 1)
	var_14_1[var_14_2.ChildWindowBg] = var_14_3(0, 0, 0, 0)
	var_14_1[var_14_2.PopupBg] = var_14_3(0.2, 0.2, 0.2, 1)
	var_14_1[var_14_2.Border] = var_14_3(0.35, 0.35, 0.35, 1)
	var_14_1[var_14_2.BorderShadow] = var_14_3(1, 1, 1, 0)
	var_14_1[var_14_2.FrameBg] = var_14_3(0.21, 0.56, 0.53, 0.83)
	var_14_1[var_14_2.FrameBgHovered] = var_14_3(0.21, 0.56, 0.53, 0.6)
	var_14_1[var_14_2.FrameBgActive] = var_14_3(0.21, 0.56, 0.53, 0.4)
	var_14_1[var_14_2.TitleBg] = var_14_3(0.21, 0.56, 0.53, 0.9)
	var_14_1[var_14_2.TitleBgCollapsed] = var_14_3(0.21, 0.56, 0.53, 0.9)
	var_14_1[var_14_2.TitleBgActive] = var_14_3(0.21, 0.56, 0.53, 0.9)
	var_14_1[var_14_2.MenuBarBg] = var_14_3(0.39, 0.24, 0.55, 0.39)
	var_14_1[var_14_2.ScrollbarBg] = var_14_3(0.43, 0.43, 0.43, 0.39)
	var_14_1[var_14_2.ScrollbarGrab] = var_14_3(0.21, 0.56, 0.53, 0.83)
	var_14_1[var_14_2.ScrollbarGrabHovered] = var_14_3(0.21, 0.56, 0.53, 0.6)
	var_14_1[var_14_2.ScrollbarGrabActive] = var_14_3(0.21, 0.56, 0.53, 0.4)
	var_14_1[var_14_2.ComboBg] = var_14_3(0.1, 0.1, 0.1, 1)
	var_14_1[var_14_2.CheckMark] = var_14_3(1, 1, 1, 1)
	var_14_1[var_14_2.SliderGrab] = var_14_3(1, 1, 1, 1)
	var_14_1[var_14_2.SliderGrabActive] = var_14_3(1, 1, 1, 0.5)
	var_14_1[var_14_2.Button] = var_14_3(0.21, 0.56, 0.53, 0.83)
	var_14_1[var_14_2.ButtonHovered] = var_14_3(0.21, 0.56, 0.53, 0.6)
	var_14_1[var_14_2.ButtonActive] = var_14_3(0.21, 0.56, 0.53, 0.4)
	var_14_1[var_14_2.Header] = var_14_3(0.21, 0.56, 0.53, 0.83)
	var_14_1[var_14_2.HeaderHovered] = var_14_3(0.21, 0.56, 0.53, 0.6)
	var_14_1[var_14_2.HeaderActive] = var_14_3(0.21, 0.56, 0.53, 0.4)
	var_14_1[var_14_2.ResizeGrip] = var_14_3(0.21, 0.56, 0.53, 0.83)
	var_14_1[var_14_2.ResizeGripHovered] = var_14_3(0.21, 0.56, 0.53, 0.6)
	var_14_1[var_14_2.ResizeGripActive] = var_14_3(0.21, 0.56, 0.53, 0.4)
	var_14_1[var_14_2.CloseButton] = var_14_3(1, 1, 1, 0.5)
	var_14_1[var_14_2.CloseButtonHovered] = var_14_3(1, 1, 1, 0.4)
	var_14_1[var_14_2.CloseButtonActive] = var_14_3(1, 1, 1, 0.3)
	var_14_1[var_14_2.PlotLines] = var_14_3(0.55, 0.55, 0.55, 0.86)
	var_14_1[var_14_2.PlotLinesHovered] = var_14_3(0, 0, 0, 1)
	var_14_1[var_14_2.PlotHistogram] = var_14_3(0.55, 0.55, 0.55, 0.55)
	var_14_1[var_14_2.PlotHistogramHovered] = var_14_3(0.4, 0.23, 0.55, 1)
	var_14_1[var_14_2.TextSelectedBg] = var_14_3(0, 0, 1, 0.35)
	var_14_1[var_14_2.ModalWindowDarkening] = var_14_3(0.25, 0.04, 0.04, 0.35)
end

apply_custom_style()
