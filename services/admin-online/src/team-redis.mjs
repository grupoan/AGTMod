import { CBF_MUTATE } from './cbf.mjs';
export const MUTATE=`
local raw=redis.call('GET',KEYS[1]);local cur=raw and cjson.decode(raw) or nil
local op=ARGV[1];local who=cjson.decode(ARGV[2]);local data=cjson.decode(ARGV[3]);local now=who.now
local function fail(code,owner)return cjson.encode({ok=false,code=code,owner=owner})end
if op=='claim_acquire' then
 if cur and cur.status=='claimed' and cur.leaseUntil>now and cur.owner~=who.owner then return fail('claim_taken',cur.author)end
 if cur and cur.status=='closed' and data.reportedAt<=cur.closedAt then return fail('report_finished')end
 local previous=redis.call('GET',KEYS[2]);if previous and previous~=KEYS[1] then local p=redis.call('GET',previous);if p then local old=cjson.decode(p);if old.owner==who.owner then old.status='released';old.leaseUntil=0;redis.call('SET',previous,cjson.encode(old),'EX',604800)end end end
 data.owner=who.owner;data.author=who.nick;data.createdAt=now;data.status='claimed';data.leaseUntil=now+120000
 redis.call('SET',KEYS[2],KEYS[1],'EX',180)
elseif op=='claim_release' or op=='claim_finish' then
 if not cur or cur.owner~=who.owner then return fail('not_owner')end
 cur.status=op=='claim_finish' and 'closed' or 'released';cur.leaseUntil=0;cur.closedAt=now;cur.result=data.result or '';data=cur
 if redis.call('GET',KEYS[2])==KEYS[1]then redis.call('DEL',KEYS[2])end
elseif op=='help_accept' then
 if not cur then return fail('not_found')end
 if cur.owner==who.owner then return fail('own_request')end
 if cur.status=='closed' then return fail('already_closed')end
 if cur.helperOwner and cur.helperOwner~=who.owner then return fail('help_taken',cur.helper)end
 cur.helperOwner=who.owner;cur.helper=who.nick;cur.status='accepted';data=cur
elseif op=='help_close' or op=='notice_close' then
 if not cur then return fail('not_found')end
 if cur.owner~=who.owner and(op~='help_close' or cur.helperOwner~=who.owner)then return fail('not_owner')end
 cur.status='closed';data=cur
elseif op=='profile_save' then
 if cur and cur.lastRequestId==data.lastRequestId then return cjson.encode({ok=true,revision=cur.revision})end
 if (cur and cur.revision or 0)~=data.revision then return fail('profile_conflict')end
 data.revision=data.revision+1;data.updatedAt=now;data.createdAt=now
elseif op=='profile_delete' then redis.call('DEL',KEYS[1]);return cjson.encode({ok=true})
else return fail('invalid_operation')end
local ttl=tonumber(ARGV[4]);if ttl>0 then redis.call('SET',KEYS[1],cjson.encode(data),'EX',ttl)else redis.call('SET',KEYS[1],cjson.encode(data))end
return cjson.encode({ok=true,revision=data.revision})`;
const RENEW=`local key=redis.call('GET',KEYS[1]);if not key then return 0 end;local raw=redis.call('GET',key);if not raw then redis.call('DEL',KEYS[1]);return 0 end;local c=cjson.decode(raw);if c.owner~=ARGV[1] or c.status~='claimed' or c.leaseUntil<=tonumber(ARGV[3])then redis.call('DEL',KEYS[1]);return 0 end;c.leaseUntil=tonumber(ARGV[3])+120000;c.author=ARGV[2];redis.call('SET',key,cjson.encode(c),'EX',604800);redis.call('EXPIRE',KEYS[1],180);return 1`;
export const teamRedis={
 async teamCbf(room,a,who){const id=a.op==='cbf_commit'?a.requestId:a.commitId;const r=JSON.parse(await this.command('EVAL',CBF_MUTATE,2,this.key(room,'team:match:'+a.city),this.key(room,'cbf-journal:'+id),a.op,JSON.stringify(who),JSON.stringify(a)));if(r.ok)await this.commands([['ZADD',this.key(room,'team-index:match'),who.now,a.city],['EXPIRE',this.key(room,'team-index:match'),604800]]);return r;},
 async teamGet(room,kind,id){const raw=await this.command('GET',this.key(room,`team:${kind}:${id}`));return raw?JSON.parse(raw):null;},
 async teamPut(room,kind,id,value,ttl=604800,nx=false,index=true){
  const key=this.key(room,`team:${kind}:${id}`);const set=['SET',key,JSON.stringify(value)];if(ttl)set.push('EX',ttl);if(nx)set.push('NX');
  const commands=[set];if(index){const idx=this.key(room,`team-index:${kind}`);commands.push(['ZADD',idx,value.createdAt||value.updatedAt||Date.now(),id],['ZREMRANGEBYRANK',idx,0,-101]);if(ttl)commands.push(['EXPIRE',idx,ttl]);}await this.commands(commands);
 },
 async teamList(room,kind,max){const ids=await this.command('ZREVRANGE',this.key(room,`team-index:${kind}`),0,max-1);if(!ids?.length)return[];return(await this.command('MGET',...ids.map(id=>this.key(room,`team:${kind}:${id}`)))).filter(Boolean).map(JSON.parse);},
 async teamRead(room,id,owner,nick,now){await this.commands([['HSET',this.key(room,`team-reads:${id}`),owner,JSON.stringify({nick,at:now})],['EXPIRE',this.key(room,`team-reads:${id}`),604800]]);},
 async teamReads(room,id){const data=await this.command('HGETALL',this.key(room,`team-reads:${id}`));const out={};for(let i=0;i<(data?.length||0);i+=2)out[data[i]]=JSON.parse(data[i+1]);return out;},
 async teamRenew(room,owner,nick,now){return this.command('EVAL',RENEW,1,this.key(room,`team-owner:${owner}`),owner,nick,now);},
 async teamMutate(room,kind,id,op,who,data){
  const result=JSON.parse(await this.command('EVAL',MUTATE,2,this.key(room,`team:${kind}:${id}`),this.key(room,`team-owner:${who.owner}`),op,JSON.stringify(who),JSON.stringify(data),kind.startsWith('profile:')?0:kind==='help'?86400:604800));
  if(result.ok){const index=this.key(room,`team-index:${kind}`);if(op==='profile_delete')await this.command('ZREM',index,id);else await this.commands([['ZADD',index,who.now,id],['ZREMRANGEBYRANK',index,0,-101],...(kind.startsWith('profile:')?[]:[['EXPIRE',index,604800]])]);}return result;
 }
};
