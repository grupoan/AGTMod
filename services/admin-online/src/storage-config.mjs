// Public object URLs and prefix-scoped write capabilities stay separate.
export function oracleMediaBase(value){
 return typeof value==='string' && value.length<=2048 && /^https:\/\/objectstorage\.[a-z][a-z0-9-]+\.oraclecloud\.com(?:\/p\/[A-Za-z0-9_-]+)?\/n\/[A-Za-z0-9_-]+\/b\/[A-Za-z0-9_-]+\/o\/admingt$/.test(value);
}
export function storageConfig(env=process.env,{legacy=false}={}){
 if(env.STORAGE_PROVIDER==='oci'&&!legacy){
  const {OCI_UPLOAD_URL:uploadUrl,OCI_PUBLIC_URL:publicUrl}=env;
  if(!oracleMediaBase(uploadUrl)||!uploadUrl.includes('/p/')||!oracleMediaBase(publicUrl)||publicUrl.includes('/p/'))return null;
  const resource=url=>url.slice(url.indexOf('/n/'));
  if(new URL(uploadUrl).origin!==new URL(publicUrl).origin||resource(uploadUrl)!==resource(publicUrl))return null;
  const fallbackPublicUrls=/^https:\/\/[a-zA-Z0-9.-]+$/.test(env.R2_PUBLIC_URL||'')?[env.R2_PUBLIC_URL]:[];
  return {provider:'oci',uploadUrl,publicUrl,fallbackPublicUrls};
 }
 if(env.STORAGE_PROVIDER&&!['oci','r2'].includes(env.STORAGE_PROVIDER))return null;
 const {R2_ACCESS_KEY_ID:accessKey,R2_SECRET_ACCESS_KEY:secretKey,R2_ENDPOINT:endpoint,R2_BUCKET:bucket,R2_PUBLIC_URL:publicUrl}=env;
 if(!accessKey||!secretKey||!endpoint||!bucket||!publicUrl)return null;
 if(!/^[a-zA-Z0-9_-]{16,128}$/.test(accessKey)||!/^[a-zA-Z0-9_-]{32,256}$/.test(secretKey))return null;
 if(!/^https:\/\/[a-f0-9]{32}(?:\.(?:eu|us|fedramp))?\.r2\.cloudflarestorage\.com$/.test(endpoint)||!/^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$/.test(bucket)||!/^https:\/\/[a-zA-Z0-9.-]+$/.test(publicUrl))return null;
 return {accessKey,secretKey,endpoint,bucket,publicUrl};
}
