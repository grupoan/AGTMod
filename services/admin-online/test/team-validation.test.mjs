import test from'node:test';import assert from'node:assert/strict';
import{validateTeam,validateSnapshot,sameClan,clanOf,TeamInputError}from'../src/team.mjs';
import{validateMatch}from'../src/cbf.mjs';import{storageConfig}from'../src/storage-config.mjs';
const actor={ownerKey:'a'.repeat(64),clan:'TOMA'};
const action=(op,data={})=>({schema:1,wantBoard:true,wantProfiles:false,actions:[{op,requestId:'b'.repeat(32),...data}]});
test('team requests require individual ownership key and bounded actions',()=>{
 assert.throws(()=>validateTeam(action('notice_read',{id:'c'.repeat(32)}),{}),TeamInputError);
 assert.throws(()=>validateTeam({...action('notice_read'),actions:Array(3).fill({})},actor),TeamInputError);
 assert.throws(()=>validateTeam(action('send_server_command',{command:'/spawn 10'}),actor),TeamInputError);
 assert.doesNotThrow(()=>validateTeam(action('notice_post',{title:'Aviso',body:'Revisão da equipe.'}),actor));
});
test('clan checks cover bracket/underscore/dotted variants without matching another clan',()=>{
 for(const nick of ['[TOMA]China','TOMA_china','TOMA].China','[TOMA_China','TOMA]China','T.O.M.A]China','TOMA.China'])assert(sameClan(nick,'TOMA'),nick);
 for(const nick of ['TOMATE_China','[TOCV]TOMA_China','China_TOMA'])assert(!sameClan(nick,'TOMA'),nick);
 assert.equal(clanOf('[T.O.M.A]DoDo'),'TOMA');assert.equal(clanOf('[TOCV]Ricardo'),'TOCV');
});
test('cloud profiles allow only public preferences, never credentials or private extension flags',()=>{
 const snapshot={schema:1,modules:{Hud:true},keys:{tapa:'49,97'},hud:{Scale:100,Mode:'admin'},agenda:{compactX:80}};
 assert.deepEqual(validateSnapshot(snapshot),snapshot);
 for(const bad of [
  {...snapshot,Token:'credential'}, {...snapshot,ownerKey:'a'.repeat(64)},
  {...snapshot,modules:{AutoOlhar:true}}, {...snapshot,keys:{auto_arm:'107,0'}},
  {...snapshot,keys:{tapa:'27,0'}}, {...snapshot,keys:{tapa:'49,49'}},
  {...snapshot,hud:{X:101}}, {...snapshot,agenda:{compactX:-1}},
 ])assert.throws(()=>validateSnapshot(bad),TeamInputError);
});
test('shared CBF rejects local command queues and malformed cards/stadiums',()=>{
 const state={city:'ls',teamA:'TOMA',teamB:'TOCV',match:'123-abc',sequence:1,scoreA:0,scoreB:0,finished:'0',statsRevision:'1',summaryPartial:'0'};
 assert.deepEqual(validateMatch(state),state);
 for(const s of [{...state,expulsion1:'/spawn 10'},{...state,scoreA:100},{...state,city:'XX'},{...state,teamA:'bad\ncommand'},{...state,statsRevision:{}},{...state,yellow_ab:3}])assert.throws(()=>validateMatch(s),TeamInputError);
 assert.doesNotThrow(()=>validateTeam(action('cbf_commit',{city:'ls',kind:'TIMES',revision:0,state}),actor));
});
test('R2 environment stays server-only until authenticated endpoint and enforces safe origins',()=>{
 const env={R2_ACCESS_KEY_ID:'a'.repeat(32),R2_SECRET_ACCESS_KEY:'b'.repeat(64),R2_ENDPOINT:'https://'+'c'.repeat(32)+'.r2.cloudflarestorage.com',R2_BUCKET:'test-bucket',R2_PUBLIC_URL:'https://test.r2.dev'};
 assert.equal(storageConfig(env).bucket,'test-bucket');
 assert.equal(storageConfig({...env,R2_SECRET_ACCESS_KEY:''}),null);
 assert.equal(storageConfig({...env,R2_ENDPOINT:'http://localhost'}),null);
 assert.equal(storageConfig({...env,R2_PUBLIC_URL:'https://evil.example/path'}),null);
});
