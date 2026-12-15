import { storageConfig } from '../src/storage-config.mjs';
export default function handler(req,res) {
  res.setHeader('Cache-Control','no-store');
  const configured=Boolean(process.env.AGT_ADMIN_TOKEN?.length>=32 && (process.env.UPSTASH_REDIS_REST_URL || process.env.KV_REST_API_URL) && (process.env.UPSTASH_REDIS_REST_TOKEN || process.env.KV_REST_API_TOKEN));
  const storage=storageConfig();
  res.status(configured ? 200 : 503).json({service:'admingt-online',schema:1,teamSchema:1,storageConfigured:!!storage,storageProvider:storage?.provider||(storage?'r2':null),configured});
}
