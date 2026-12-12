import { TeamInputError } from './team.mjs';
export function validateMatch(s){
 const fail=()=>{throw new TeamInputError('invalid_shared_match');};
 if(!s||typeof s!=='object'||Array.isArray(s)||Object.keys(s).length>400)fail();
 const out={};const fixed=new Set('teamA teamB scoreA scoreB city match sequence finished endedAt statsRevision summaryPartial'.split(' '));
 for(const[k,v]of Object.entries(s)){
  if(fixed.has(k))out[k]=v;
  else if(/^yellow_[a-f0-9]{2,48}$/.test(k)&&Number.isInteger(v)&&v>=0&&v<=2)out[k]=v;
  else if(/^expelled_[a-f0-9]{2,48}$/.test(k)&&['0','1'].includes(v))out[k]=v;
  else if(/^stat_[abx]_[a-f0-9]{2,48}$/.test(k)&&typeof v==='string'&&/^\d{1,5}(?:,\d{1,5}){4}$/.test(v))out[k]=v;
  else if(/^name_[a-f0-9]{2,48}$/.test(k)&&typeof v==='string'&&/^[a-zA-Z0-9_[\]().$@=\-]{1,24}$/.test(v))out[k]=v;
  else fail();
 }
 if(!['ls','sf','lv'].includes(out.city)||typeof out.match!=='string'||out.match.length>80||!/^[a-zA-Z0-9_-]+$/.test(out.match))fail();
 for(const k of ['teamA','teamB'])if(typeof out[k]!=='string'||!out[k].trim()||out[k].length>20||/[\/\x00-\x1f]/.test(out[k]))fail();
 if(out.teamA.toLowerCase()===out.teamB.toLowerCase())fail();
 for(const k of ['scoreA','scoreB'])if(!Number.isInteger(out[k])||out[k]<0||out[k]>99)fail();
 if(!['0','1'].includes(out.finished)||!Number.isInteger(out.sequence)||out.sequence<0||out.sequence>999999999)fail();
 if(out.endedAt!==undefined&&(typeof out.endedAt!=='string'||out.endedAt.length>32||/[\x00-\x1f]/.test(out.endedAt)))fail();
 if((out.statsRevision!==undefined&&out.statsRevision!=='1')||(out.summaryPartial!==undefined&&!['0','1'].includes(out.summaryPartial)))fail();
 if(Buffer.byteLength(JSON.stringify(out))>16384)fail();return out;
}
export const CBF_MUTATE=`
local op=ARGV[1];local who=cjson.decode(ARGV[2]);local data=cjson.decode(ARGV[3]);local raw=redis.call('GET',KEYS[1]);local cur=raw and cjson.decode(raw)or nil
local jraw=redis.call('GET',KEYS[2]);local journal=jraw and cjson.decode(jraw)or nil
local function fail(code)return cjson.encode({ok=false,code=code})end
if op=='cbf_commit'then
 if journal then return journal.reverted and fail('cbf_reverted')or cjson.encode({ok=true,revision=journal.revision})end
 if(cur and cur.revision or 0)~=data.revision then return fail('cbf_conflict')end
 if data.kind=='TIMES'then if cur and cur.state.finished~='1'then return fail('cbf_game_active')end
 elseif not cur or cur.state.match~=data.state.match or cur.state.finished=='1'then return fail('cbf_game_changed')end
 local revision=(cur and cur.revision or 0)+1;local events=cur and cur.events or{}
 events[#events+1]={id=data.requestId,kind=data.kind,author=who.nick,at=who.now,status='pending',detail=data.detail or''};while#events>40 do table.remove(events,1)end
 local next={id=data.city,revision=revision,state=data.state,events=events,author=who.nick,updatedAt=who.now,lastRequestId=data.requestId}
 local j={owner=who.owner,before=raw and cjson.decode(raw)or nil,revision=revision,requestId=data.requestId}
 redis.call('SET',KEYS[1],cjson.encode(next),'EX',604800);redis.call('SET',KEYS[2],cjson.encode(j),'EX',604800)
 return cjson.encode({ok=true,revision=revision})
end
if not journal or journal.owner~=who.owner then return fail('not_owner')end
if op=='cbf_revert'then
 if journal.reverted then return cjson.encode({ok=true})end
 if not cur or cur.revision~=journal.revision or cur.lastRequestId~=journal.requestId then return fail('cbf_uncertain')end
 if journal.before then journal.before.revision=cur.revision+1;redis.call('SET',KEYS[1],cjson.encode(journal.before),'EX',604800)else redis.call('DEL',KEYS[1])end
 journal.reverted=true;redis.call('SET',KEYS[2],cjson.encode(journal),'EX',604800);return cjson.encode({ok=true})
end
if cur then for _,event in ipairs(cur.events or{})do if event.id==journal.requestId then event.status='sent'end end;redis.call('SET',KEYS[1],cjson.encode(cur),'EX',604800)end
return cjson.encode({ok=true})`;
