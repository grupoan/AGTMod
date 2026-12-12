import test from 'node:test';import assert from 'node:assert/strict';
import {authorizeExistingClient,createConnectHandler} from '../api/connect.mjs';
const env={R2_ACCESS_KEY_ID:'a'.repeat(32),R2_SECRET_ACCESS_KEY:'b'.repeat(64),AGT_ADMIN_TOKEN:'c'.repeat(64),KV_REST_API_TOKEN:'server-only'};
const header='Basic '+Buffer.from(env.R2_ACCESS_KEY_ID+':'+env.R2_SECRET_ACCESS_KEY).toString('base64');
const response=()=>({headers:{},setHeader(k,v){this.headers[k]=v;},status(code){this.code=code;return this;},json(data){this.data=data;}});
test('connection migration requires possession of existing R2 credentials',()=>{
 assert.doesNotThrow(()=>authorizeExistingClient(header,env));
 for(const bad of [undefined,'','Basic invalid','Bearer '+env.AGT_ADMIN_TOKEN,header.slice(0,-2)+'xx'])assert.throws(()=>authorizeExistingClient(bad,env),e=>e.status===401);
 assert.throws(()=>authorizeExistingClient(header,{}),e=>e.status===503);
});
test('bootstrap is POST only, rate limited, private and never returns storage/Redis secrets',async()=>{
 let allowed=true;const handler=createConnectHandler({env,storeFactory:()=>({rate:async()=>allowed})});
 for(const[method,authorization,code]of[['GET',header,405],['POST',undefined,401],['POST',header,200]]){
  const res=response();await handler({method,headers:{authorization}},res);assert.equal(res.code,code);assert.match(res.headers['Cache-Control'],/no-store/);
  assert(!JSON.stringify(res.data).includes(env.KV_REST_API_TOKEN));assert(!JSON.stringify(res.data).includes(env.R2_SECRET_ACCESS_KEY));
  if(code===200){assert.equal(res.data.connection.Token,env.AGT_ADMIN_TOKEN);assert.equal(res.data.connection.Endpoint,'https://agtmod-api.vercel.app');}
 }
 allowed=false;const res=response();await handler({method:'POST',headers:{authorization:header}},res);assert.equal(res.code,429);
});
