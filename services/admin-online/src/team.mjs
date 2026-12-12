import { createHash } from 'node:crypto';
import { validateMatch } from './cbf.mjs';
export const hash = s => createHash('sha256').update(s).digest('hex');
export const TEAM_TTL = 7*86400;
export class TeamInputError extends Error {}
const requireValue = (ok, code='invalid_team_request') => { if(!ok)throw new TeamInputError(code); };
const hex = (v,n) => typeof v==='string' && v.length===n && /^[a-f0-9]+$/.test(v);
const nick = v => typeof v==='string' && /^[a-zA-Z0-9_[\]().$@=\-]{1,24}$/.test(v);
const text = (v,max) => typeof v==='string' && v.trim().length>0 && v.length<=max && !/[\x00-\x08\x0b-\x1f\x7f]/.test(v);
const publicModules = new Set('Hud Trajectories NoReload Sprint Wallshots Obs GeoIP EventPrints ForumEvents AgendaCF ModUpdates PrintShare Voice OnlineAdmins RptReread AdminMentions AdminKeys GradeCF'.split(' '));
const publicKeys = new Set('toggle tapa slaprt notice antirt slap testert ad countdown vida olhar olharoff report event ip media cursor hudcursor cbf_warning cbf_here cbf_middle cbf_pi_a cbf_pi_b cbf_yellow cbf_red cbf_goal_a cbf_goal_b cbf_teams'.split(' '));
export function clanOf(nickname){
 const raw=nickname.toUpperCase().replace(/^\[/,'');
 const dotted=raw.match(/^((?:[A-Z0-9]\.)+[A-Z0-9])(?:\]|_|\[|-)/);
 if(dotted)return dotted[1].replaceAll('.','');
 return raw.match(/^([A-Z0-9]+)[^A-Z0-9]/)?.[1] || '';
}
export function sameClan(nickname,clan){
 if(!clan)return false;
 return new RegExp('^\\[?'+[...clan].join('\\.?')+'(?:[^A-Z0-9]|$)','i').test(nickname);
}
export function validateSnapshot(value){
 requireValue(value && value.schema===1 && !Array.isArray(value),'invalid_profile');
 requireValue(Object.keys(value).every(k=>['schema','modules','keys','hud','agenda'].includes(k)),'profile_field_not_allowed');
 const output={schema:1,modules:{},keys:{},hud:{},agenda:{}};
 for(const name of ['modules','keys','hud','agenda'])requireValue(value[name] && typeof value[name]==='object' && !Array.isArray(value[name]),'invalid_profile');
 for(const [key,v] of Object.entries(value.modules)){requireValue(publicModules.has(key)&&typeof v==='boolean','profile_module_not_allowed');output.modules[key]=v;}
 for(const [key,v] of Object.entries(value.keys)){
  requireValue(publicKeys.has(key)&&typeof v==='string'&&/^\d{1,4},\d{1,4}$/.test(v),'profile_key_not_allowed');
  const pair=v.split(',').map(Number);requireValue(pair.every(n=>n===0||n===4109||(n>=9&&n<=254&&![16,17,18,27,91,92,160,161,162,163,164,165].includes(n))) && (!pair[0]||pair[0]!==pair[1]),'invalid_profile_key');output.keys[key]=v;
 }
 for(const [key,v]of Object.entries(value.hud)){
  requireValue(['Scale','X','Y','Discreet','Mode'].includes(key),'profile_hud_not_allowed');
  requireValue(key==='Discreet'?typeof v==='boolean':key==='Mode'?['admin','cbf'].includes(v):typeof v==='number'&&Number.isFinite(v)&&v>=(key==='Scale'?70:0)&&v<=(key==='Scale'?150:100),'invalid_profile_hud');output.hud[key]=v;
 }
 for(const [key,v]of Object.entries(value.agenda)){requireValue(['compactX','compactY','expandedX','expandedY'].includes(key)&&typeof v==='number'&&Number.isFinite(v)&&v>=0&&v<=100,'invalid_profile_agenda');output.agenda[key]=v;}
 requireValue(Buffer.byteLength(JSON.stringify(output))<=8192,'profile_too_large');return output;
}
export function validateTeam(input,actor){
 requireValue(input && input.schema===1 && Array.isArray(input.actions)&&input.actions.length<=2 && typeof input.wantBoard==='boolean'&&typeof input.wantProfiles==='boolean');
 requireValue(hex(actor.ownerKey,64),'individual_key_required');
 if(actor.clan!==undefined)requireValue(typeof actor.clan==='string'&&/^[A-Z0-9]{0,12}$/.test(actor.clan),'invalid_clan');
 const ops=new Set('notice_post notice_read notice_close help_post help_accept help_close claim_acquire claim_release claim_finish profile_save profile_load profile_delete cbf_commit cbf_ack cbf_revert'.split(' '));
 for(const a of input.actions){
  requireValue(a && ops.has(a.op)&&hex(a.requestId,32));
  if(['notice_post'].includes(a.op))requireValue(text(a.title,60)&&text(a.body,320));
  if(['help_post','claim_acquire'].includes(a.op))requireValue(nick(a.nickname)&&Number.isInteger(a.targetId)&&a.targetId>=0&&a.targetId<=65534&&text(a.reason,180));
  if(a.op==='claim_acquire')requireValue(Number.isSafeInteger(a.reportedAt)&&a.reportedAt>=0);
  if(['notice_read','notice_close','help_accept','help_close'].includes(a.op))requireValue(hex(a.id,32));
  if(['claim_release','claim_finish'].includes(a.op))requireValue(nick(a.nickname));
  if(a.op==='claim_finish')requireValue(text(a.result,120));
  if(a.op.startsWith('profile_'))requireValue(text(a.name,32)&&!/[\/\\]/.test(a.name));
  if(a.op==='profile_save'){requireValue(Number.isInteger(a.revision)&&a.revision>=0&&a.revision<=100000);validateSnapshot(a.snapshot);}
  if(a.detail!==undefined)requireValue(typeof a.detail==='string'&&a.detail.length<=180&&!/[\x00-\x1f]/.test(a.detail));
  if(a.op.startsWith('cbf_')){requireValue(['ls','sf','lv'].includes(a.city));if(a.op==='cbf_commit'){requireValue(Number.isInteger(a.revision)&&a.revision>=0&&a.revision<=1000000&&['TIMES','GOL','ADVERTENCIA','CARTAO_AMARELO','CARTAO_VERMELHO','CORRECAO_PLACAR','ENCERRAMENTO'].includes(a.kind));requireValue(validateMatch(a.state).city===a.city);}else requireValue(hex(a.commitId,32));}
 }
}
export class TeamService{
 constructor(store){this.store=store;}
 async sync(input,{room,actor,now}){
  const owner=hash(actor.ownerKey);const clan=actor.clan||clanOf(actor.nick);const s=this.store;
  const result=[];
  const pointer=await s.teamRenew(room,owner,actor.nick,now);
  for(const a of input.actions){
   const cacheKind='result:'+owner;const cached=await s.teamGet(room,cacheKind,a.requestId);
   if(cached){result.push(cached);continue;}
   let r={requestId:a.requestId,ok:true};
   const owned={owner,nick:actor.nick,now};
   if(a.op==='notice_post'){
    await s.teamPut(room,'notice',a.requestId,{id:a.requestId,title:a.title.trim(),body:a.body.trim(),author:actor.nick,owner,createdAt:now,status:'open'},TEAM_TTL,true);
   }else if(a.op==='notice_read'){
    if(await s.teamGet(room,'notice',a.id))await s.teamRead(room,a.id,owner,actor.nick,now);
   }else if(a.op==='notice_close'){
    r={...r,...await s.teamMutate(room,'notice',a.id,'notice_close',owned,{})};
   }else if(a.op==='help_post'){
    if(sameClan(a.nickname,clan))r={...r,ok:false,code:'own_clan'};
    else await s.teamPut(room,'help',a.requestId,{id:a.requestId,nickname:a.nickname,targetId:a.targetId,reason:a.reason.trim(),author:actor.nick,owner,createdAt:now,status:'open'},86400,true);
   }else if(a.op==='help_accept'||a.op==='help_close'){
    const item=await s.teamGet(room,'help',a.id);
    if(item && sameClan(item.nickname,clan))r={...r,ok:false,code:'own_clan'};
    else r={...r,...await s.teamMutate(room,'help',a.id,a.op,owned,{})};
   }else if(a.op.startsWith('claim_')){
    if(sameClan(a.nickname,clan))r={...r,ok:false,code:'own_clan'};
    else if(a.op==='claim_acquire' && a.reportedAt>now+5000)r={...r,ok:false,code:'invalid_report_time'};
    else r={...r,...await s.teamMutate(room,'claim',hash(a.nickname.toLowerCase()),a.op,owned,{id:hash(a.nickname.toLowerCase()),nickname:a.nickname,targetId:a.targetId,reason:a.reason,reportedAt:a.reportedAt,result:a.result})};
   }else if(a.op.startsWith('cbf_')){
    r={...r,...(a.op==='cbf_commit'&&actor.mode!=='cbf'?{ok:false,code:'cbf_mode_required'}:await s.teamCbf(room,a,owned))};
   }else{
    const kind='profile:'+owner;const id=hash(a.name.trim().normalize('NFC').toLowerCase());
    if(a.op==='profile_load'){
     const profile=await s.teamGet(room,kind,id);r=profile?{...r,profile:{name:profile.name,revision:profile.revision,snapshot:profile.snapshot}}:{...r,ok:false,code:'profile_not_found'};
    }else if(a.op==='profile_save'){
     const current=await s.teamGet(room,kind,id);
     if(!current&&(await s.teamList(room,kind,21)).length>=20)r={...r,ok:false,code:'profile_limit'};
     else r={...r,...await s.teamMutate(room,kind,id,a.op,owned,{id,name:a.name.trim(),snapshot:validateSnapshot(a.snapshot),revision:a.revision,lastRequestId:a.requestId})};
    }else r={...r,...await s.teamMutate(room,kind,id,'profile_delete',owned,{})};
   }
   await s.teamPut(room,cacheKind,a.requestId,r,300,false,false);result.push(r);
  }
  let board={notices:[],claims:[],help:[]};
  if(input.wantBoard){
   const [notices,claims,help]=await Promise.all([s.teamList(room,'notice',20),s.teamList(room,'claim',80),s.teamList(room,'help',30)]);
   board.notices=await Promise.all(notices.filter(n=>n.status==='open').slice(0,12).map(async n=>{const reads=await s.teamReads(room,n.id);return{id:n.id,title:n.title,body:n.body,author:n.author,createdAt:n.createdAt,mine:n.owner===owner,read:!!reads[owner],readCount:Object.keys(reads).length};}));
   board.claims=claims.filter(c=>!sameClan(c.nickname,clan)&&((c.status==='claimed'&&c.leaseUntil>now)||c.status==='closed')).map(c=>({nickname:c.nickname,targetId:c.targetId,owner:c.author,mine:c.owner===owner,status:c.status,leaseUntil:c.leaseUntil,closedAt:c.closedAt||0,result:c.result||''}));
   board.help=help.filter(h=>h.status!=='closed'&&!sameClan(h.nickname,clan)).slice(0,20).map(h=>({id:h.id,nickname:h.nickname,targetId:h.targetId,reason:h.reason,author:h.author,helper:h.helper||'',mine:h.owner===owner,helping:h.helperOwner===owner,status:h.status}));
  }
  const profiles=input.wantProfiles?(await s.teamList(room,'profile:'+owner,20)).map(p=>({name:p.name,revision:p.revision,updatedAt:p.updatedAt})):[];
  const matches=input.wantBoard?(await s.teamList(room,'match',3)).map(m=>({city:m.id,revision:m.revision,state:m.state,events:m.events,author:m.author})):[];
  return{schema:1,results:result,...board,profiles,matches};
 }
}
