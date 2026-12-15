import test from 'node:test';import assert from 'node:assert/strict';
import {storageConfig} from '../src/storage-config.mjs';
import {createStorageHandler} from '../api/storage.mjs';
const base='https://objectstorage.ca-montreal-1.oraclecloud.com/p/';
const suffix='/n/testspace/b/testbucket/o/admingt';
const env={STORAGE_PROVIDER:'oci',OCI_UPLOAD_URL:base+'write_token'+suffix,OCI_PUBLIC_URL:'https://objectstorage.ca-montreal-1.oraclecloud.com'+suffix,
 R2_ACCESS_KEY_ID:'a'.repeat(32),R2_SECRET_ACCESS_KEY:'b'.repeat(64),R2_ENDPOINT:'https://'+'c'.repeat(32)+'.r2.cloudflarestorage.com',R2_BUCKET:'test-bucket',R2_PUBLIC_URL:'https://example.r2.dev',AGT_ADMIN_TOKEN:'t'.repeat(64)};
test('Oracle storage uses distinct capabilities on the same prefix and preserves old reads',()=>{
 const cfg=storageConfig(env);assert.equal(cfg.provider,'oci');assert.deepEqual(cfg.fallbackPublicUrls,[env.R2_PUBLIC_URL]);
 for(const bad of ['',env.OCI_UPLOAD_URL,'http://localhost/a',env.OCI_PUBLIC_URL+'/../documents',env.OCI_PUBLIC_URL+'?x=1',env.OCI_PUBLIC_URL.replace('/admingt','/documents'),env.OCI_PUBLIC_URL.replace('testspace','other')])assert.equal(storageConfig({...env,OCI_PUBLIC_URL:bad}),null);
 assert.equal(storageConfig({...env,STORAGE_PROVIDER:'unknown'}),null);
 assert.equal(storageConfig(env,{legacy:true}).bucket,'test-bucket');
 assert.equal(storageConfig({...env,OCI_UPLOAD_URL:''}),null,'Missing OCI config must not silently resume R2 uploads');
});
const response=()=>({headers:{},setHeader(k,v){this.headers[k]=v;},status(code){this.code=code;return this;},json(data){this.data=data;}});
test('storage endpoint authenticates, rate limits and negotiates older clients',async()=>{
 let allowed=true;const handler=createStorageHandler({env,storeFactory:()=>({rate:async()=>allowed})});
 for(const [method,token,protocol,code]of [['GET',env.AGT_ADMIN_TOKEN,'2',405],['POST','bad','2',401],['POST',env.AGT_ADMIN_TOKEN,'2',200],['POST',env.AGT_ADMIN_TOKEN,undefined,200]]){
  const res=response();await handler({method,headers:{authorization:'Bearer '+token,'x-agt-storage-protocol':protocol}},res);assert.equal(res.code,code);assert.match(res.headers['Cache-Control'],/no-store/);
  if(code===200&&protocol==='2'){assert.equal(res.data.storage.provider,'oci');assert(!JSON.stringify(res.data).includes(env.R2_SECRET_ACCESS_KEY));}
  if(code!==200)assert(!JSON.stringify(res.data).includes('write_token'));
  if(code===200&&!protocol){assert.equal(res.data.storage.endpoint,env.R2_ENDPOINT);assert(!JSON.stringify(res.data).includes('write_token'));}
 }
 allowed=false;const res=response();await handler({method:'POST',headers:{authorization:'Bearer '+env.AGT_ADMIN_TOKEN}},res);assert.equal(res.code,429);
});
