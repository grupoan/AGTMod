import { ApiError, authenticate, OnlineService } from '../src/service.mjs';
import { RedisStore } from '../src/redis.mjs';

export default async function handler(req, res) {
  res.setHeader('Cache-Control','no-store'); res.setHeader('X-Content-Type-Options','nosniff');
  try {
    if (req.method !== 'POST') { res.setHeader('Allow','POST'); throw new ApiError(405,'method_not_allowed'); }
    authenticate(req.headers.authorization,process.env.AGT_ADMIN_TOKEN);
    if (!String(req.headers['content-type'] || '').toLowerCase().startsWith('application/json')) throw new ApiError(415,'json_required');
    if (Number(req.headers['content-length'] || 0)>32768) throw new ApiError(413,'body_too_large');
    let raw=req.body;
    if (raw === undefined) {
      let size=0; const parts=[];
      for await (const part of req) { size+=Buffer.byteLength(part);if(size>32768)throw new ApiError(413,'body_too_large');parts.push(Buffer.from(part)); }
      raw=Buffer.concat(parts).toString('utf8');
    }
    if (Buffer.isBuffer(raw)) raw=raw.toString('utf8');
    if (typeof raw==='string') { if(Buffer.byteLength(raw)>32768)throw new ApiError(413,'body_too_large');try{raw=JSON.parse(raw);}catch{throw new ApiError(400,'invalid_json');} }
    if (Buffer.byteLength(JSON.stringify(raw) || '')>32768) throw new ApiError(413,'body_too_large');
    const store=new RedisStore(process.env.UPSTASH_REDIS_REST_URL || process.env.KV_REST_API_URL,process.env.UPSTASH_REDIS_REST_TOKEN || process.env.KV_REST_API_TOKEN);
    const service=new OnlineService(store,{allowedRooms:process.env.AGT_ALLOWED_ROOMS || ''});
    const ip=String(req.headers['x-vercel-forwarded-for'] || req.headers['x-forwarded-for'] || req.socket?.remoteAddress || 'unknown').split(',')[0].trim().slice(0,128);
    const data=await service.sync(raw,ip);
    res.status(200).json(data);
  } catch (error) {
    const known=error instanceof ApiError;
    if(!known)console.error('AdminGT online: storage/request operation failed.');
    if(known && error.status===429)res.setHeader('Retry-After','60');
    res.status(known ? error.status : 503).json({error:known ? error.code : 'service_unavailable'});
  }
}
