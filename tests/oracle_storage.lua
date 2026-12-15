package.path='mod/?.lua;'..package.path
local jobs={};local failStart=false
package.preload['lib.BulletTrack.curl_job']=function()return{
 start=function(args,out,timeout,binary,input)if failStart then return nil,'fixture failure'end;local j={args=args,out=out,timeout=timeout,binary=binary,input=input};jobs[#jobs+1]=j;return j end,
 poll=function(j)return j.done end}end
local R=require'lib.BulletTrack.r2_prints'
local checks=0;local function check(v,m)checks=checks+1;assert(v,m)end
local legacy='https://pub-7fcc46ca4fed4786aab3139dbb3c67b7.r2.dev'
local suffix='/n/testspace/b/admingt-media/o/admingt'
local host='https://objectstorage.ca-montreal-1.oraclecloud.com'
local value={provider='oci',uploadUrl=host..'/p/write_token'..suffix,publicUrl=host..suffix,fallbackPublicUrls={legacy}}
check(R.useRemote(value),'Oracle config is accepted without an S3 access key or credential file')
check(not R.remote.inline and not R.remote.credentials,'Oracle does not expose a signing key')
local digest=string.rep('d',64)
check(R.publicLink(digest)==host..suffix..'/prints/'..digest..'.png','Print URLs are permanent public Oracle URLs')
local urls=assert(R.publicLinks(digest,'voice'))
check(#urls==2 and urls[2]==legacy..'/voice/'..digest..'.wav','Old R2 audio remains readable')
for _,bad in ipairs{'http://localhost',value.uploadUrl..'\nheader = "evil"',value.publicUrl..'/../documents',value.uploadUrl:gsub('admingt$','documents')}do
 local cfg={provider='oci',uploadUrl=bad,publicUrl=value.publicUrl};check(not R.useRemote(cfg),'Unsafe upload URLs are rejected')
end
check(not R.useRemote({provider='oci',uploadUrl=value.uploadUrl,publicUrl=value.publicUrl:gsub('testspace','other')}),'Read and write must target the same resource')
check(not R.useRemote({provider='unknown'}),'Unknown providers are rejected')
check(R.isPublicLink(R.publicLink(digest)),'Forum accepts Oracle print links')
check(R.isPublicLink(legacy..'/prints/'..digest..'.png'),'Forum still accepts old R2 print links')
check(not R.isPublicLink(host..'/p/write_token'..suffix..'/prints/'..digest..'.png'),'Forum must never accept the current upload capability')
for _,link in ipairs{'https://evil.example/prints/'..digest..'.png',value.publicUrl..'/prints/../x.png',value.publicUrl..'/prints/'..digest..'.png?x=1'}do check(not R.isPublicLink(link),'Malformed forum links are rejected')end
local job=assert(R.startDownload(digest,'fixture.png',nil,1000,20));check(#jobs==1 and job.out=='fixture.png','Download starts with Oracle')
jobs[1].done=true;jobs[1].exitCode=22;check(not R.pollDownload(job)and#jobs==2 and jobs[2].args:find(legacy,1,true),'Missing Oracle objects fall back to R2')
jobs[2].done=true;jobs[2].exitCode=0;check(R.pollDownload(job)and job.exitCode==0,'Fallback completes on the same download wrapper')
local cancelled=assert(R.startDownload(digest,'cancel.png',nil,1000,20));local count=#jobs;jobs[count].done=true;jobs[count].exitCode=22
check(R.pollDownload(cancelled,true)and#jobs==count,'Discarded downloads never retry')
local path=(os.getenv('TEMP')or'.')..'/agt-oracle-'..tostring(os.time())..'.png'
local f=assert(io.open(path,'wb'));f:write('\137PNG\r\n\26\nfixture');f:close()
local upload,err=R.start(path,'fixture.response');os.remove(path);check(upload,err)
local transfer=upload.transfer
check(not transfer.args:find('aws%-sigv4')and not transfer.args:find('write_token',1,true)and transfer.input:find('write_token',1,true),'Oracle write capability stays in curl stdin')
transfer.done=true;transfer.exitCode=0;transfer.body='HTTP/1.1 200 OK\r\n';check(not R.poll(upload)and upload.phase=='head','Upload is verified by a separate public HEAD')
upload.transfer.done=true;upload.transfer.exitCode=0;upload.transfer.body='HTTP/1.1 200 OK\r\nContent-Type: image/png\r\n'
check(R.poll(upload)and upload.link and not upload.link:find('write_token',1,true),'Only the public read URL is shared')
return 'oracle_storage: '..checks..' checks'
