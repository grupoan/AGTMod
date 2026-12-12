export function storageConfig(env=process.env){
 const {R2_ACCESS_KEY_ID:accessKey,R2_SECRET_ACCESS_KEY:secretKey,R2_ENDPOINT:endpoint,R2_BUCKET:bucket,R2_PUBLIC_URL:publicUrl}=env;
 if(!accessKey||!secretKey||!endpoint||!bucket||!publicUrl)return null;
 if(!/^[a-zA-Z0-9_-]{16,128}$/.test(accessKey)||!/^[a-zA-Z0-9_-]{32,256}$/.test(secretKey))return null;
 if(!/^https:\/\/[a-f0-9]{32}(?:\.(?:eu|us|fedramp))?\.r2\.cloudflarestorage\.com$/.test(endpoint)||!/^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$/.test(bucket)||!/^https:\/\/[a-zA-Z0-9.-]+$/.test(publicUrl))return null;
 return {accessKey,secretKey,endpoint,bucket,publicUrl};
}
