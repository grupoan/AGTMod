import { ApiError,authenticate } from '../src/service.mjs';
import { storageConfig } from '../src/storage-config.mjs';
import { RedisStore } from '../src/redis.mjs';
import { createHash } from 'node:crypto';
export default async function handler(req,res){
 res.setHeader('Cache-Control','no-store, private');res.setHeader('X-Content-Type-Options','nosniff');
 try{
  if(req.method!=='POST')throw new ApiError(405,'method_not_allowed');
  authenticate(req.headers.authorization,process.env.AGT_ADMIN_TOKEN);
  const ip=String(req.headers['x-vercel-forwarded-for']||req.headers['x-forwarded-for']||req.socket?.remoteAddress||'unknown').split(',')[0].slice(0,128);
  const store=new RedisStore(process.env.UPSTASH_REDIS_REST_URL||process.env.KV_REST_API_URL,process.env.UPSTASH_REDIS_REST_TOKEN||process.env.KV_REST_API_TOKEN);
  if(!await store.rate('storage:'+createHash('sha256').update(ip).digest('hex'),120,60))throw new ApiError(429,'rate_limited');
  const storage=storageConfig();if(!storage)throw new ApiError(503,'storage_not_configured');
  res.status(200).json({schema:1,storage});
 }catch(e){res.status(e instanceof ApiError?e.status:503).json({error:e instanceof ApiError?e.code:'service_unavailable'});}
}
