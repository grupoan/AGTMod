package.path='mod/?.lua;'..package.path
local jobs={};local token=string.rep('t',64)
AdminGTConnection={Endpoint='https://api.example.com',Token=token}
package.preload.inicfg=function()return{load=function()error('Embedded setup must not read an INI')end}end
package.preload['lib.BulletTrack.curl_job']=function()return{start=function(args,_,_,_,input)local j={args=args,input=input};jobs[#jobs+1]=j;return j end,poll=function(j)return j.done end}end
function decodeJson(s)return s end
local R=require'lib.BulletTrack.r2_prints'
local checks=0;local function check(v,m)checks=checks+1;assert(v,m)end
R.updateRemote('one');check(#jobs==1 and jobs[1].input:find(token,1,true)and not jobs[1].args:find(token,1,true),'API transport keeps bearer out of command arguments')
local waiting=R.start('missing.wav','.txt','voice');check(waiting.phase=='config'and not R.poll(waiting),'Media waits for configuration handshake rather than reading a credential file')
local value={accessKey=string.rep('a',32),secretKey=string.rep('b',64),endpoint='https://'..string.rep('c',32)..'.r2.cloudflarestorage.com',bucket='test-bucket',publicUrl='https://example.r2.dev'}
jobs[1].body={storage=value};jobs[1].exitCode=0;jobs[1].done=true;R.updateRemote('one')
check(R.remote and R.remote.credentials==nil and R.remote.inline:find(value.secretKey,1,true),'Authenticated R2 configuration stays in memory and uses stdin credentials')
local link=assert(R.publicLink(string.rep('d',64),'voice'));check(link=='https://example.r2.dev/voice/'..string.rep('d',64)..'.wav','Incoming audio uses the API public origin')
R.updateRemote('two');check(not R.remote and#jobs==2,'Changing connection clears the old credentials and fetches a new configuration')
R.updateRemote(nil);check(not R.remote and not R.remoteSession,'Disconnect clears the R2 session')
jobs[2].body={storage=value};jobs[2].exitCode=0;jobs[2].done=true;R.updateRemote(nil)
check(not R.remote,'A delayed response cannot restore credentials after disconnect')
value.secretKey='bad\nheader';check(not R.useRemote(value),'Curl config injection is rejected')
return 'r2_api: '..checks..' checks'
