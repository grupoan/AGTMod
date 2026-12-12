import test from 'node:test';
import assert from 'node:assert/strict';
import { OnlineService, authenticate, validate, ApiError } from '../src/service.mjs';
import { RedisStore } from '../src/redis.mjs';
import handler from '../api/sync.mjs';

class MemoryStore {
  constructor(){this.rooms=new Map();this.limited=false;}
  room(r){if(!this.rooms.has(r))this.rooms.set(r,{admins:new Map(),messages:new Map(),receipts:{}});return this.rooms.get(r);}
  async rate(){return !this.limited;}
  async presence(r,a){this.room(r).admins.set(a.session,structuredClone(a));}
  async admins(r,since,max){return [...this.room(r).admins.values()].filter(a=>a.lastSeen>since).slice(0,max);}
  async message(r,id){return this.room(r).messages.get(id);}
  async publish(r,m){if(!this.room(r).messages.has(m.id))this.room(r).messages.set(m.id,structuredClone(m));}
  async receipt(r,id,session,item){const receipts=this.room(r).receipts[id]??={};const rank={received:1,downloaded:2,failed:3,playing:4};if((rank[receipts[session]?.status]||0)<=rank[item.status])receipts[session]=item;}
  async receipts(r,id){return this.room(r).receipts[id]||{};}
  async recent(r,since,max){return [...this.room(r).messages.values()].filter(m=>m.createdAt>=since).sort((a,b)=>b.createdAt-a.createdAt).slice(0,max);}
}
const id=n=>n.toString(16).padStart(32,'0');
function input(n,nick=`Admin${n}`){return {schema:1,room:'192.0.2.10:7777',actor:{session:id(n),nick,version:'3.1.4',mode:'admin',voice:true},publish:[],receipts:[],wantAdmins:true};}
const audio={id:id(99),digest:'a'.repeat(64)};
function setup(){const store=new MemoryStore();let now=1_000_000;return {store,service:new OnlineService(store,{now:()=>now}),advance:ms=>now+=ms};}

test('presence expires, is isolated per server and never invents offline users',async()=>{
 const {service,advance}=setup();await service.sync(input(1));let result=await service.sync(input(2));assert.equal(result.admins.length,2);
 const other=input(3);other.room='192.0.2.11:7777';result=await service.sync(other);assert.equal(result.admins.length,1);
 advance(120_001);result=await service.sync(input(2));assert.deepEqual(result.admins.map(a=>a.nick),['Admin2']);
});
test('duplicate nick sessions collapse to latest without trusting arbitrary fields',async()=>{
 const {service,store,advance}=setup();const a=input(1,'[TOMA]DoDo');a.actor.token='must-not-retain';await service.sync(a);advance(1);
 const b=input(2,'[TOMA]DoDo');b.actor.version='3.1.3';b.actor.mode='cbf';const r=await service.sync(b);
 assert.equal(r.admins.length,1);assert.equal(r.admins[0].version,'3.1.3');assert.equal(r.admins[0].mode,'cbf');
 assert.equal([...store.rooms.values()][0].admins.get(id(1)).token,undefined);
});
test('snapshots voice-enabled recipients and preserves unique repeated-content sends',async()=>{
 const {service}=setup();await service.sync(input(2));const muted=input(3);muted.actor.voice=false;await service.sync(muted);
 const a=input(1);a.publish=[audio];a.lastSent=audio.id;let r=await service.sync(a);assert.deepEqual(r.delivery.recipients,[{nick:'Admin2',status:'pending'}]);
 a.publish=[];a.publish=[{...audio,id:id(100)}];a.lastSent=id(100);r=await service.sync(a);assert.equal(r.delivery.id,id(100));assert.equal(r.messages.length,2);
});
test('delivery progresses monotonically, is idempotent, and sender playback does not count',async()=>{
 const {service,advance}=setup();await service.sync(input(2));const a=input(1);a.publish=[audio];a.lastSent=audio.id;await service.sync(a);
 const b=input(2);b.receipts=[{id:audio.id,status:'playing'}];await service.sync(b);advance(5);
 b.receipts=[{id:audio.id,status:'received'},{id:audio.id,status:'failed',error:'device'}];await service.sync(b);
 a.receipts=[{id:audio.id,status:'playing'}];const r=await service.sync(a);
 assert.equal(r.delivery.recipients.length,1);assert.equal(r.delivery.recipients[0].status,'playing');
});
test('delivery lists are readable only by original sender session',async()=>{
 const {service}=setup();const a=input(1);a.publish=[audio];await service.sync(a);
 const b=input(2);b.lastSent=audio.id;assert.equal((await service.sync(b)).delivery,null);
});
test('reconnected nicknames do not inflate expected or confirmed recipient counts',async()=>{
 const {service,advance}=setup();await service.sync(input(2,'Ricardo'));advance(1);await service.sync(input(3,'Ricardo'));
 await service.sync(input(4,'DoDo'));const a=input(1,'DoDo');a.publish=[audio];a.lastSent=audio.id;
 assert.equal((await service.sync(a)).delivery.recipients.length,1);
 const r=input(2,'Ricardo');r.receipts=[{id:audio.id,status:'playing'}];await service.sync(r);
 const other=input(3,'Ricardo');other.receipts=[{id:audio.id,status:'received'}];await service.sync(other);
 const result=await service.sync(a);assert.equal(result.delivery.recipients.length,1);assert.equal(result.delivery.recipients[0].status,'playing');
});
test('cross-room receipts cannot modify delivery and unknown IDs terminate safely',async()=>{
 const {service}=setup();const a=input(1);a.publish=[audio];a.lastSent=audio.id;await service.sync(a);
 const b=input(2);b.room='192.0.2.11:7777';b.receipts=[{id:audio.id,status:'playing'}];const response=await service.sync(b);
 assert.equal(response.accepted.receipts.length,1);assert.deepEqual((await service.sync(a)).delivery.recipients,[]);
});
test('publication replay preserves timestamp and rejects identity conflicts',async()=>{
 const {service,advance}=setup();const a=input(1);a.publish=[audio];a.lastSent=audio.id;const first=await service.sync(a);advance(10_000);
 assert.equal((await service.sync(a)).delivery.createdAt,first.delivery.createdAt);
 const b=input(2);b.publish=[audio];await assert.rejects(service.sync(b),e=>e.status===409);
});
test('closed panel omits roster while heartbeats and delivery continue',async()=>{
 const {service}=setup();const a=input(1);a.wantAdmins=false;a.publish=[audio];a.lastSent=audio.id;
 const r=await service.sync(a);assert.deepEqual(r.admins,[]);assert.equal(r.delivery.id,audio.id);
});
test('enforces room allowlist, body fields, array bounds, nickname and receipt enums',()=>{
 for(const mutate of [a=>a.actor.nick='{FF0000}bad',a=>a.actor.session='not-random',a=>a.actor.version='x',a=>a.actor.mode='god',a=>a.actor.voice='true',a=>a.room='http://localhost',a=>a.publish=Array(3).fill(audio),a=>a.receipts=[{id:audio.id,status:'heard'}],a=>a.lastSent='oops']){
  const a=input(1);mutate(a);assert.throws(()=>validate(a),ApiError);
 }
 assert.throws(()=>validate(input(1),'192.0.2.22:7777'),e=>e.status===403);
});
test('authorization fails closed and applies request throttling',async()=>{
 assert.throws(()=>authenticate('Bearer '+'x'.repeat(32),''),e=>e.status===503);
 assert.throws(()=>authenticate('Bearer '+'y'.repeat(32),'x'.repeat(32)),e=>e.status===401);
 assert.doesNotThrow(()=>authenticate('Bearer '+'x'.repeat(32),'x'.repeat(32)));
 const {store,service}=setup();store.limited=true;await assert.rejects(service.sync(input(1)),e=>e.status===429);
});
test('Redis adapter uses HTTPS, bounded expirations, atomic statuses and authenticated pipelines',async()=>{
 const batches=[];const fetcher=async(url,options)=>{batches.push({url,options,body:JSON.parse(options.body)});return {ok:true,json:async()=>JSON.parse(options.body).map(()=>({result:1}))};};
 const store=new RedisStore('https://test.upstash.io','private-token',fetcher);
 await store.presence('room',{session:id(1),lastSeen:123},0);await store.receipt('room',audio.id,id(1),{nick:'Admin1',status:'playing'});
 assert.equal(batches[0].url,'https://test.upstash.io/pipeline');assert.equal(batches[0].options.headers.Authorization,'Bearer private-token');
 assert(batches[0].body.some(c=>c[0]==='SET'&&c.includes('EX')&&c.includes(180)));
 assert.equal(batches[1].body[0][0],'EVAL');assert.match(batches[1].body[0][1],/playing=4/);
 assert.throws(()=>new RedisStore('http://localhost','x'));
 const broken=new RedisStore('https://test.upstash.io','x',async()=>({ok:true,json:async()=>[{error:'bad'}]}));await assert.rejects(broken.command('GET','x'));
});

function response(){return {headers:{},setHeader(k,v){this.headers[k]=v;},status(n){this.code=n;return this;},json(v){this.data=v;}};}
test('HTTP endpoint rejects invalid methods/auth/body before touching the database',async()=>{
 const previous=process.env.AGT_ADMIN_TOKEN;process.env.AGT_ADMIN_TOKEN='s'.repeat(32);
 try{
  for(const [req,code] of [
   [{method:'GET',headers:{}},405],
   [{method:'POST',headers:{}},401],
   [{method:'POST',headers:{authorization:'Bearer '+'s'.repeat(32),'content-type':'text/plain'}},415],
   [{method:'POST',headers:{authorization:'Bearer '+'s'.repeat(32),'content-type':'application/json'},body:'{bad'},400],
   [{method:'POST',headers:{authorization:'Bearer '+'s'.repeat(32),'content-type':'application/json'},body:'x'.repeat(16385)},413],
  ]){const res=response();await handler(req,res);assert.equal(res.code,code);assert.equal(res.headers['Cache-Control'],'no-store');assert(!JSON.stringify(res.data).includes('ssss'));}
 }finally{if(previous===undefined)delete process.env.AGT_ADMIN_TOKEN;else process.env.AGT_ADMIN_TOKEN=previous;}
});
