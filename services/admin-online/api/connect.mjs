import { createHash,timingSafeEqual } from 'node:crypto';
import { ApiError } from '../src/service.mjs';
import { RedisStore } from '../src/redis.mjs';

export function authorizeExistingClient(header,env){
 const key=env.R2_ACCESS_KEY_ID,secret=env.R2_SECRET_ACCESS_KEY;
 if(!key||!secret||!env.AGT_ADMIN_TOKEN||env.AGT_ADMIN_TOKEN.length<32)throw new ApiError(503,'not_configured');
 const expected='Basic '+Buffer.from(key+':'+secret).toString('base64');
 const digest=s=>createHash('sha256').update(s).digest();
 if(typeof header!=='string'||header.length>1024||!timingSafeEqual(digest(header),digest(expected)))throw new ApiError(401,'unauthorized');
}

export function createConnectHandler({env=process.env,storeFactory=()=>new RedisStore(env.UPSTASH_REDIS_REST_URL||env.KV_REST_API_URL,env.UPSTASH_REDIS_REST_TOKEN||env.KV_REST_API_TOKEN)}={}){
 return async function handler(req,res){
  res.setHeader('Cache-Control','no-store, private');res.setHeader('X-Content-Type-Options','nosniff');
  try{
   if(req.method!=='POST')throw new ApiError(405,'method_not_allowed');
   const ip=String(req.headers['x-vercel-forwarded-for']||req.headers['x-forwarded-for']||req.socket?.remoteAddress||'unknown').split(',')[0].slice(0,128);
   if(!await storeFactory().rate('connect:'+createHash('sha256').update(ip).digest('hex'),30,60))throw new ApiError(429,'rate_limited');
   authorizeExistingClient(req.headers.authorization,env);
   const endpoint=env.AGT_PUBLIC_ORIGIN||'https://agtmod-api.vercel.app';
   if(!/^https:\/\/[a-zA-Z0-9.-]+\/?$/.test(endpoint))throw new ApiError(503,'not_configured');
   res.status(200).json({schema:1,connection:{Endpoint:endpoint,Token:env.AGT_ADMIN_TOKEN}});
  }catch(e){res.status(e instanceof ApiError?e.status:503).json({error:e instanceof ApiError?e.code:'service_unavailable'});}
 };
}
export default createConnectHandler();
