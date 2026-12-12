package.path='mod/?.lua;'..package.path
local ffi=require'ffi';local jobs={};local files={};local checks=0
local function check(v,m)checks=checks+1;assert(v,m)end
local realopen=io.open
function getWorkingDirectory()return'isolated-fixture'end
io.open=function(path,mode)
 local content=files[path];if not content then return end
 return{read=function()return content end,close=function()end}
end
package.preload.inicfg=function()return{load=function()error('Missing INI must never be loaded')end}end
package.preload['lib.BulletTrack.curl_job']=function()return{start=function(args,_,_,_,input)local j={args=args,input=input};jobs[#jobs+1]=j;return j end,poll=function(j)return j.done end}end
function decodeJson(s)return s end
local R=require'lib.BulletTrack.r2_prints'
check(R.onlineConfig().Token=='','Missing configuration does not trigger inicfg or execute a file')
local key,secret=string.rep('a',32),string.rep('b',64)
files['isolated-fixture\\config\\BulletTrack\\R2Credentials.curl']='user = "'..key..':'..secret..'"'
R.updateRemote('one')
check(jobs[1].args:find('/api/connect',1,true)and jobs[1].args:find('--basic',1,true),'Existing admins bootstrap without an AdminOnline.ini or a new ZIP')
check(jobs[1].input:find(secret,1,true)and not jobs[1].args:find(secret,1,true),'Old credential is transmitted only through HTTPS stdin')
local api={Endpoint='https://agtmod-api.vercel.app',Token=string.rep('c',64)}
jobs[1].done=true;jobs[1].exitCode=0;jobs[1].body={connection=api}
R.updateRemote('one')
check(R.clientConnection.Token==api.Token and jobs[2].args:find('/api/storage',1,true),'Bootstrap response immediately continues the authenticated R2 handshake')
check(jobs[2].input:find(api.Token,1,true),'Storage request uses the authenticated client credential')
R.clientConnection=nil;R.remoteJob=nil;R.remoteRetry=0
files['isolated-fixture\\config\\BulletTrack\\ApiConnection.lua']='return {Endpoint="'..api.Endpoint..'",Token="'..api.Token..'"}\n'
files['isolated-fixture\\config\\BulletTrack\\R2Credentials.curl']=nil
check(R.onlineConfig().Token==api.Token,'An automatically saved Lua data literal works after the old credential file is removed')
R.clientConnection=nil
files['isolated-fixture\\config\\BulletTrack\\ApiConnection.lua']='return {Endpoint="'..api.Endpoint..'",Token="'..api.Token..'"};error("must not execute")'
check(R.onlineConfig().Token=='','Edited Lua cache is rejected as data and never executed')
files['isolated-fixture\\config\\BulletTrack\\ApiConnection.lua']='return {Endpoint="'..api.Endpoint..'",Token="'..api.Token..'"}'
R.onlineConfig()
package.preload['lib.BulletTrack.voice_device']=function()return{rate=22050,maxBytes=882000,maxSeconds=20}end
local M=require'lib.BulletTrack.voice_message';local transport
function encodeJson()return'{"publish":[],"receipts":[]}'end
local p=M.newPresence{version='3.2.1',now=function()return 10000 end,wall=function()return 10 end,id=function()return string.rep('d',32)end,
 start=function(_,_,_,_,input)transport=input;return{}end,poll=function()return false end}
p.retryAt=40;p:update({room='192.0.2.1:7777',nick='Admin',mode='admin',voice=true},true)
check(p.job and transport:find(api.Token,1,true),'Presence consumes the same Lua connection without an INI and resumes immediately after bootstrap')
p.job=nil;p.lastStart=nil;p.retryAt=100;R.clientConnection.Token=string.rep('e',64)
p:update({room='192.0.2.1:7777',nick='Admin',mode='admin',voice=true},true)
check(p.token==R.clientConnection.Token and p.retryAt==0,'A refreshed API credential replaces the old bearer without reconnecting the game')
io.open=realopen
return 'api_connection: '..checks..' checks'
