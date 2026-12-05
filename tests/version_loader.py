"""Transactional loader/update tests; no access to the installed game."""
from pathlib import Path
import sys,json,hashlib,copy
if len(sys.argv)>1:sys.path.insert(0,sys.argv[1])
from lupa.luajit21 import LuaRuntime
ROOT=Path(__file__).resolve().parent.parent
lua=LuaRuntime(encoding=None)
g=lua.globals();g.root=(ROOT/'mod').as_posix().encode()
def unpack(v):
    if hasattr(v,'items'):
        items=list(v.items())
        if items and all(isinstance(k,int)for k,_ in items):return [unpack(v[i])for i in range(1,len(items)+1)]
        return {k.decode()if isinstance(k,bytes)else k:unpack(val)for k,val in items}
    return v.decode()if isinstance(v,bytes)else v
def table(v):
    if isinstance(v,dict):return lua.table_from({k.encode():table(x)for k,x in v.items()})
    if isinstance(v,list):return lua.table_from([table(x)for x in v])
    return v.encode()if isinstance(v,str)else v
g.jsonEncode=lambda v:json.dumps(unpack(v),sort_keys=True,separators=(',',':')).encode()
g.jsonDecode=lambda v:table(json.loads(v))
g.shaBytes=lambda v:hashlib.sha256(v).hexdigest().encode()
g.realManifest=table(json.loads((ROOT/'dist/v3.0.0/update-lua.json').read_text()))
g.legacyManifest=table(json.loads((ROOT/'dist/v3.0.0/update-normal.json').read_text()))
g.legacyPolicy=(ROOT/'tests/fixtures/update-policy-2.x.lua').read_bytes()
lua.execute(rb'''
package.path=root..'/?.lua;'..package.path
local Loader=require 'lib.BulletTrack.update_installer'
local Policy=require 'lib.BulletTrack.update_policy'
local sourceDefaults=require 'lib.BulletTrack.github_source'
local Source=setmetatable({version='3.0.0',number=62},{__index=sourceDefaults})
package.loaded['lib.BulletTrack.github_source']=Source
local Update=require 'lib.BulletTrack.mod_update'
checks=0;function check(v,m)checks=checks+1;assert(v,m)end
local function clone(v)return jsonDecode(jsonEncode(v))end
local fs={};local failWrite,failMove,redirect
local IO={read=function(p,max)local b=fs[p];if b and #b<=(max or 2097152)then return b end end,
 mkdir=function()return true end,atomic=function(p,b)if failWrite==p then return nil end;fs[p]=b;return true end,
 sha=function(p)return fs[p]and shaBytes(fs[p])end,safe=function(p)return p~=redirect end,
 move=function(a,b)if failMove then return false end;local moved={};for p,v in pairs(fs)do if p:sub(1,#a+1)==a..'/'then moved[b..p:sub(#a+1)]=v end end
 for p,v in pairs(moved)do fs[p]=v end;return true end}
local function manifest(v,n)
 local data=clone(realManifest);data.version=v;data.version_number=n
 local bodies={}
 for _,f in ipairs(data.files)do
  local text=f.path=='core.lua'and('script_version("'..v..'")\nreturn true')or'return {}'
  f.size=#text;f.sha256=shaBytes(text);f.url=Source.releasePrefix..'v'..v..'/lua__'..f.path:gsub('/','__');bodies[f.path]=text
 end
 return data,bodies
end
local function put(folder,data,bodies)
 for _,f in ipairs(data.files)do fs[folder..'/'..f.path]=bodies[f.path]end
 fs[folder..'/release.json']=jsonEncode(data)
end
local old,bodies=manifest('3.0.0',62);local nextVersion,nextBodies=manifest('3.0.1',63)
local store=Loader.new('GAME',{io=IO,decode=jsonDecode,encode=jsonEncode})
for p,b in pairs(bodies)do if p~='core.lua'then fs['GAME/'..p]=b end end
local seed={manifest=old,core=bodies['core.lua']}
check(store:select(seed)=='3.0.0','first transition seeds verified version and INI')
check(store:state().ActiveVersion=='3.0.0','INI selects initial version')
check(store:healthy(),'initial version healthy')
check(Policy.validate(nextVersion,Source),'new schema accepts complete newer version')
check(not Policy.validate(old,Source),'same version not offered as update')
local legacy=assert(loadstring(legacyPolicy))()
check(legacy.validate(legacyManifest,{version='2.5.10',number=61,releasePrefix=Source.releasePrefix}),'2.x policy accepts transition manifest')
local bad=clone(nextVersion);bad.files[1].path='../config/R2Credentials.curl'
check(not Policy.validate(bad,Source)and not store:manifest(bad),'traversal and credential destinations rejected')
bad=clone(nextVersion);bad.files[1].url='https://evil.example/code.lua';check(not store:manifest(bad),'foreign asset origin rejected')
bad=clone(nextVersion);bad.files[2]=bad.files[1];check(not store:manifest(bad),'duplicate/missing modules rejected')
bad=clone(nextVersion);bad.loader_protocol=2;check(not store:manifest(bad),'unsupported loader upgrade rejected')
put('STAGE',nextVersion,nextBodies)
local saved=fs[store:statePath()];fs['STAGE/core.lua']='broken'
check(not pcall(store.activate,store,nextVersion,'STAGE','3.0.0')and fs[store:statePath()]==saved,'partial download cannot select new version')
put('STAGE',nextVersion,nextBodies);redirect='STAGE/core.lua'
check(not pcall(store.activate,store,nextVersion,'STAGE','3.0.0'),'redirected path rejected');redirect=nil
failWrite=store:statePath()
check(not pcall(store.activate,store,nextVersion,'STAGE','3.0.0')and fs[store:statePath()]==saved,'INI write failure preserves active version')
failWrite=nil;check(store:activate(nextVersion,'STAGE','3.0.0'),'retry can reuse fully verified version folder')
check(store:state().ActiveVersion=='3.0.1'and store:state().PreviousVersion=='3.0.0','INI selects new and previous versions atomically')
check(store.running=='3.0.0','download does not mix or unload running code')
local boot=Loader.new('GAME',{io=IO,decode=jsonDecode,encode=jsonEncode})
check(boot:select(seed)=='3.0.1'and boot:state().AttemptingVersion=='3.0.1','next reload selects new code and journals attempt')
local crash=Loader.new('GAME',{io=IO,decode=jsonDecode,encode=jsonEncode})
check(crash:select(seed)=='3.0.0'and crash:state().FailedVersion=='3.0.1','interrupted startup rolls back on next launch')
crash:activate(nextVersion,'STAGE','3.0.0');boot:select(seed)
check(boot:failed()and boot:state().ActiveVersion=='3.0.0','caught startup error immediately selects previous version')
crash.running='3.0.0';crash:activate(nextVersion,'STAGE','3.0.0');boot:select(seed)
check(boot:healthy()and boot:state().PendingVersion=='','healthy startup clears pending state')
check(not boot:failed(),'failure after successful startup does not silently downgrade')
fs[boot:folder('3.0.1')..'/core.lua']='changed'
check(boot:select(seed)=='3.0.0','corrupt active file falls back to verified previous version')
check(not pcall(store.folder,store,'../outside'),'INI version cannot choose arbitrary folder')
fs[store:statePath()]='[Loader]\nActiveVersion=../../bad\n'
check(not store:state(),'malformed INI rejected')
local oldLoad=loadfile
loadfile=function(path)
 if path=='GAME/lib/BulletTrack/autoolhar_private.lua'then return function()return{private=true}end end
 if fs[path]then return assert(loadstring(fs[path],'@'..path))end
end
store:bind('3.0.0')
package.loaded['lib.BulletTrack.cf_monitor']=nil
check(type(require('lib.BulletTrack.cf_monitor'))=='table','public module loads from selected version folder')
check(require('lib.BulletTrack.autoolhar_private').private,'private extension loads only from shared root')
local missing=fs[store:folder('3.0.0')..'/lib/BulletTrack/grade_cf.lua'];fs[store:folder('3.0.0')..'/lib/BulletTrack/grade_cf.lua']=nil
check(not pcall(require,'lib.BulletTrack.grade_cf'),'missing version module cannot silently use another version')
fs[store:folder('3.0.0')..'/lib/BulletTrack/grade_cf.lua']=missing
loadfile=oldLoad;table.remove(package.loaders,1)
store:save{ActiveVersion='3.0.0'};store.running='3.0.0'
local now=100;local requested={};local reloads=0
local function request(url,path,limit)local job={url=url,out=path,limit=limit,started=now};requested[#requested+1]=job;return job end
local updater=Update.new{store=store,now=function()return now end,request=request,reload=function()reloads=reloads+1 end}
updater:setEnabled(true);updater:check(true)
check(updater.phase=='manifest','manual check starts native download adapter')
local function complete(body)local job=requested[#requested];fs[job.out]=body;job.done=true;updater:poll()end
put(store:folder('3.0.1'),nextVersion,nextBodies)
complete(jsonEncode(nextVersion));check(updater.phase=='file'and updater:statusText():find('1/26'),'download shows file progress')
for _,f in ipairs(nextVersion.files)do complete(nextBodies[f.path])end
check(updater.phase=='ready'and reloads==0,'full download selects INI and awaits reload request')
check(store:state().ActiveVersion=='3.0.1','download completion selects new version')
local canReload=false;updater.canReload=function()return canReload end;updater:install();updater:poll()
check(reloads==0,'active operation defers requested reload')
canReload=true;updater:poll();updater:poll();check(reloads==1,'safe reload executes once')
local timeout=Update.new{store=store,now=function()return now end,request=request};timeout:setEnabled(true);timeout:check(true);now=146;timeout:poll()
check(timeout.phase=='idle'and timeout:takeNotice():find('Tempo esgotado'),'stalled request times out and reports retry')
local callback
function downloadUrlToFile(url,path,fn)callback=fn;return 1 end
local native=Update.new{store=store,now=function()return now end};native:setEnabled(true);native:check(true)
callback(1,5,200000,200000);check(native.job.error and callback(1,5,1,1)==false,'native callback rejects oversized response')
native:poll();check(native.phase=='idle','native size violation returns to idle')
store:save{ActiveVersion='3.0.0',FailedVersion='3.0.1'}
local rejected=Update.new{store=store,now=function()return now end,request=request};rejected:setEnabled(true);rejected:check(false)
local j=requested[#requested];fs[j.out]=jsonEncode(nextVersion);j.done=true;rejected:poll()
check(rejected.phase=='idle'and rejected:statusText():find('falhou ao iniciar'),'failed release is not retried automatically forever')
local boxes,texts={},{};local sw,sh=1280,720
function getScreenResolution()return sw,sh end
function isPauseMenuActive()return paused end
function renderCreateFont()return 123 end
function renderGetFontDrawTextLength(_,text)return #text*6 end
function renderFontDrawText(_,text,x,y)texts[#texts+1]=text end
function renderDrawBox(x,y,w,h,color)assert(x>=0 and y>=0 and w>=0 and x+w<=sw and y+h<=sh,'overlay bounds');boxes[#boxes+1]={x,y,w,h}end
function renderReleaseFont(font)check(font==123,'overlay font released on unload')end
function getGameTimer()return 700 end
updater.phase='file';updater.index=1;updater.completedBytes=0;updater.totalBytes=200;updater.manifest.files[1].size=100;updater.job={received=50}
check(updater:progress()==0.25,'progress includes current-file bytes and verified bytes')
for _,resolution in ipairs{{640,480},{1280,720},{1920,1080},{3840,2160}}do
 sw,sh=resolution[1],resolution[2];updater:draw()
 check(#boxes>0,'progress overlay draws at supported resolution');boxes={}
end
paused=true;local count=#texts;updater:draw();check(#texts==count,'pause menu hides overlay');paused=false
updater.phase='manifest';check(updater:progress()==nil,'unknown manifest size uses indeterminate bar');updater:draw()
updater.phase='ready';updater.overlayUntil=now+20;check(updater:progress()==1,'ready bar reaches 100 percent');updater:draw()
updater.phase='idle';updater.overlayUntil=now-1;count=#texts;updater:draw();check(#texts==count,'completed overlay expires instead of remaining on screen')
updater:close();check(updater.font==nil,'overlay handle cleared')
''')
print(json.dumps({'status':'passed','loader_update_checks':int(g.checks),'filesystem_and_downloads':'simulated','real_legacy_manifest':'validated'}))
