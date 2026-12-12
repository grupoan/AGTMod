local ticks,seconds=1000,1000
local jobs,encoded={},{}
local device={rate=22050,maxBytes=882000,maxSeconds=20,play=function()return{}end,stopPlayback=function()return true end}
package.preload['lib.BulletTrack.voice_device']=function()return device end
package.preload['lib.BulletTrack.r2_prints']=function()return {poll=function()return false end,fileDigest=function()return string.rep('a',64)end,publicLink=function()return'https://example.com/audio.wav'end}end
local curl={start=function(args,path,timeout,keep,input)local j={args=args,out='nonexistent-test-audio.wav',input=input,exitCode=0};jobs[#jobs+1]=j;return j end,poll=function(j)return j.done end}
package.preload['lib.BulletTrack.curl_job']=function()return curl end
package.preload['lib.BulletTrack.obs_codec']=function()return {tick=function()return ticks end,elapsed=function(a,b)return(a-b)%4294967296 end}end
package.path='mod/?.lua;'..package.path
local M=require 'lib.BulletTrack.voice_message'
local checks=0
local function check(value,why)checks=checks+1;assert(value,why)end
local serial=0;local cfg={Endpoint='https://example.vercel.app',Token=string.rep('s',64)};local reads=0
local function make()
 return M.newPresence({version='3.1.4',now=function()return ticks end,wall=function()return seconds end,
  id=function()serial=serial+1;return string.format('%032x',serial)end,readConfig=function()reads=reads+1;return cfg end})
end
local a={room='192.0.2.10:7777',nick='[TOMA]DoDo',mode='admin',voice=true}
function encodeJson(body)encoded[#encoded+1]=body;return '{"publish":{},"receipts":{}}'end
function decodeJson(body)return body end
local function advance(ms)ticks=ticks+ms;seconds=seconds+ms/1000 end
local function response(p,overrides)
 local data={schema=1,serverTime=seconds*1000,admins={},messages={},delivery=false,accepted={publish={},receipts={}}}
 for k,v in pairs(overrides or{})do data[k]=v end
 p.job.body=data;p.job.done=true;p.job.exitCode=0;p:update(a,true)
end
local p=make();p:update(a,true)
check(#jobs==1 and#p.session==32,'First connected tick starts a secure-session heartbeat')
check(not jobs[1].args:find(cfg.Token,1,true)and jobs[1].input:find(cfg.Token,1,true),'Bearer key goes through stdin rather than process arguments')
check(jobs[1].input:find('publish',1,true)and jobs[1].input:find('[]',1,true),'Empty event arrays use JSON arrays')
check(encoded[1].actor.nick==a.nick and not encoded[1].wantAdmins,'Closed panel sends only heartbeat metadata')
response(p);advance(59000);p:update(a,true);check(#jobs==1,'Closed panel does not poll each frame')
advance(1001);p:update(a,true);check(#jobs==2,'Closed panel heartbeat repeats after one minute')
response(p);p:open();advance(2001);p:update(a,true)
check(encoded[#encoded].wantAdmins,'Opening the panel requests the roster')
local rows={{nick='[TOMA]DoDo',version='3.1.4',mode='admin',voice=true,lastSeen=seconds*1000},
 {nick='[TOCV]Ricardo',version='3.1.3',mode='cbf',voice=false,lastSeen=seconds*1000}}
response(p,{admins=rows});check(#p:activeRows()==2,'Panel shows server-confirmed recent mod heartbeats')
advance(120001);check(#p:activeRows()==0,'An offline API cannot keep stale users online forever')
p:reset();p:update(a,true);response(p)
local digest=string.rep('a',64);local messageId=p:published(digest)
advance(2001);p:update(a,true);check(encoded[#encoded].publish[1].id==messageId,'Sent audio has a distinct publication ID')
response(p,{accepted={publish={messageId},receipts={}}});check(#p.publishQueue==0,'Accepted publication leaves retry queue')
local nextId=p:published(digest);check(nextId~=messageId,'Repeated content has independent delivery records')
local incoming={digest=digest,sender='[TOCV]Ricardo'}
p:receipt(incoming,'received');check(p:pendingCount()==1,'Incoming A1 audio awaits matching API metadata')
local remote={id=string.rep('b',32),digest=digest,sender=incoming.sender,senderSession=string.rep('c',32),createdAt=seconds*1000-1000}
p:resolve({remote},seconds*1000);check(p.receipts[remote.id..':received']~=nil,'Matching sender/hash resolves an exact audio ID')
advance(40000);p:receipt(incoming,'playing');check(p.receipts[remote.id..':playing']~=nil,'Late playback keeps original announcement binding')
p:receipt(incoming,'received');check(not p.bindings[digest..':'..incoming.sender:lower()],'A fresh same-content announcement clears old transmission binding')
p.pending={};p:receipt(incoming,'received')
local stale={id=string.rep('d',32),digest=digest,sender=incoming.sender,createdAt=seconds*1000-60000}
p:resolve({stale},seconds*1000);check(p:pendingCount()==1,'A fresh announcement never confirms an old identical send')
local another={id=string.rep('e',32),digest=digest,sender='DifferentAdmin',createdAt=seconds*1000}
p:resolve({another},seconds*1000);check(p:pendingCount()==1,'Matching hash from another sender is not delivery evidence')
p:receipt({digest=digest,sender=a.nick,own=true},'playing');check(p:pendingCount()==1,'Own playback never counts as another recipient')
advance(90001);p:update(a,true);check(p:pendingCount()==0,'Unresolved receipt state is bounded in time')
local oldJob=p.job;p:update(nil,false);check(not p.room and#p.admins==0 and not p.lastSent,'Disconnect or module disable clears presence and audio state')
if oldJob then check(oldJob.discard,'In-flight old-session responses are discarded')end
p=make();p:update(a,true);p.job.done=true;p.job.exitCode=22;p.job.body='bad';p:update(a,true)
local count=#jobs;advance(5000);p:update(a,true);check(#jobs==count,'HTTP failure retries with backoff instead of flooding')
advance(5001);p:update(a,true);check(#jobs==count+1,'Retry resumes after backoff')
cfg={Endpoint='',Token=''};p=make();local before=reads;p:update(a,true)
for i=1,100 do p:update(a,true)end
check(reads==before+1 and not p.job,'Missing configuration makes no request and does not reread the disk each frame')
cfg={Endpoint='http://example.com',Token=string.rep('x',64)};p=make();p:update(a,true);check(not p.job,'Plain HTTP never receives the API credential')

-- Original audio announcements and playback keep working independently of presence.
local hash,sender=M.parse('** Chat dos Admins: [TOCV]Ricardo: [AGT-A1] '..digest..' **')
check(hash==digest and sender=='[TOCV]Ricardo','Existing A1 wire format remains readable')
local events={};local voice=M.new(function()end)
voice.online={receipt=function(_,item,status,code)events[#events+1]={item=item,status=status,code=code}end}
voice:receive('** Chat dos Admins: [TOCV]Ricardo: [AGT-A1] '..digest..' **')
check(events[1].status=='received'and#voice.queue==1,'Receive acknowledgement is produced only for a recognized audio announcement')
voice:update(false,true,false,'unused');check(voice.download~=nil,'Existing download path still starts')
M.readWav=function()return 'valid-wav',1000 end
voice.download.job.done=true;voice:update(false,true,false,'unused')
check(events[2].status=='downloaded'and events[3].status=='playing'and voice.playing~=nil,'Playback confirmation follows validated WAV, digest and successful device start')
device.play=function()return nil end;voice.playing=nil
voice.download={job={done=true,exitCode=0,out='nonexistent-test-audio.wav'},item={digest=digest,sender=sender,expires=os.time()+20}}
voice:update(false,true,false,'unused');check(events[#events].status=='failed'and events[#events].code=='device','Device failure never becomes playback confirmation')
voice.online={receipt=function()error('API is down')end};check(pcall(voice.enqueue,voice,digest,sender,os.time()),'Presence failure cannot interrupt existing audio playback')
-- Render the actual menu with game/window APIs simulated, including a small monitor.
local calls={texts={},columns={}}
local ui={ImBool=function(v)return{v=v}end,ImVec2=function(x,y)return{x=x,y=y}end,ImVec4=function(...)return{...}end,
 Cond={FirstUseEver=1},WindowFlags={NoCollapse=1},SetNextWindowPos=function()end,
 SetNextWindowSize=function(v)calls.width=v.x;calls.height=v.y end,
 Begin=function()return true end,End=function()calls.closed=true end,BeginChild=function()return true end,EndChild=function()end,
 PushTextWrapPos=function()end,PopTextWrapPos=function()end,SameLine=function()end,Separator=function()end,
 GetWindowWidth=function()return calls.width end,SetColumnWidth=function()end,NextColumn=function()end,
 Columns=function(n)calls.columns[#calls.columns+1]=n end,Button=function()return false end,CollapsingHeader=function()return true end}
ui.TextUnformatted=function(s)calls.texts[#calls.texts+1]=s end;ui.TextDisabled=ui.TextUnformatted
ui.TextColored=function(_,s)calls.texts[#calls.texts+1]=s end
function getScreenResolution()return 640,480 end
local panel=M.newPresence({ui=ui,version='3.1.4',now=function()return ticks end});panel.window.v=true
panel.lastSuccess=ticks;panel.serverTime=seconds*1000;panel.admins=rows
for _,r in ipairs(rows)do r.lastSeen=panel.serverTime end
panel.lastSent='test';panel.delivery={recipients={{nick='[TOCV]Ricardo',status='playing'}}};panel:draw()
check(calls.width<=616 and calls.height<=448 and calls.closed,'Clean online window stays within a 640x480 screen')
check(calls.columns[1]==4 and calls.columns[#calls.columns]==1,'Roster renders admin, version, mode and voice columns then restores layout')
local all=table.concat(calls.texts,' ')
check(all:find('3.1.3',1,true)and all:find('CBF',1,true)and all:find('OFF',1,true),'Roster includes different versions, CBF mode and disabled voice')
check(all:find('Reproducao iniciada',1,true)and not all:find(cfg.Token,1,true),'Delivery panel shows actual playback state without exposing credentials')
return 'admin_online: '..checks..' checks'
