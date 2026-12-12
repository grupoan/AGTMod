import { RETAIN_SECONDS } from './service.mjs';
import { teamRedis } from './team-redis.mjs';

const RATE = `local n=redis.call('INCR',KEYS[1]);if n==1 then redis.call('EXPIRE',KEYS[1],ARGV[1])end;return n`;
const RECEIPT = `local ranks={received=1,downloaded=2,failed=3,playing=4};local old=redis.call('HGET',KEYS[1],ARGV[1]);local new=cjson.decode(ARGV[2]);if old and (ranks[cjson.decode(old).status]or 0)>(ranks[new.status]or 0)then return 0 end;redis.call('HSET',KEYS[1],ARGV[1],ARGV[2]);redis.call('EXPIRE',KEYS[1],ARGV[3]);return 1`;
export class RedisStore {
  constructor(url, token, fetcher = fetch) {
    if (!url || !token || !/^https:\/\/[^/\s]+\.upstash\.io\/?$/.test(url)) throw new Error('Redis is not configured');
    this.url = url.replace(/\/$/,''); this.token = token; this.fetch = fetcher;
  }
  key(room, suffix) { return `agt:online:v1:${room}:${suffix}`; }
  async commands(commands) {
    const response = await this.fetch(`${this.url}/pipeline`, { method:'POST', headers:{ Authorization:`Bearer ${this.token}`, 'Content-Type':'application/json' }, body:JSON.stringify(commands), signal:AbortSignal.timeout(6000) });
    if (!response.ok) throw new Error('Redis unavailable');
    const data = await response.json();
    if (!Array.isArray(data) || data.length !== commands.length || data.some(d => !d || d.error)) throw new Error('Redis operation failed');
    return data.map(d => d.result);
  }
  async command(...args) { return (await this.commands([args]))[0]; }
  async rate(key, max, seconds) { return await this.command('EVAL',RATE,1,`agt:online:rate:${key}`,seconds) <= max; }
  async presence(room, actor, oldest) {
    const index = this.key(room,'admins');
    await this.commands([
      ['ZREMRANGEBYSCORE',index,'-inf',oldest], ['ZADD',index,actor.lastSeen,actor.session], ['EXPIRE',index,180],
      ['SET',this.key(room,`admin:${actor.session}`),JSON.stringify(actor),'EX',180],
    ]);
  }
  async admins(room, oldest, max) {
    const ids = await this.command('ZRANGEBYSCORE',this.key(room,'admins'),oldest,'+inf','LIMIT',0,max);
    if (!ids?.length) return [];
    return (await this.command('MGET',...ids.map(id => this.key(room,`admin:${id}`)))).filter(Boolean).map(JSON.parse);
  }
  async message(room,id) { const value = await this.command('GET',this.key(room,`audio:${id}`)); return value ? JSON.parse(value) : null; }
  async publish(room,message) {
    const index = this.key(room,'audios');
    await this.commands([
      ['SET',this.key(room,`audio:${message.id}`),JSON.stringify(message),'EX',RETAIN_SECONDS,'NX'],
      ['ZADD',index,'NX',message.createdAt,message.id],['ZREMRANGEBYSCORE',index,'-inf',message.createdAt-RETAIN_SECONDS*1000],['EXPIRE',index,RETAIN_SECONDS],
    ]);
  }
  async receipt(room,id,session,receipt,ttl=RETAIN_SECONDS) { await this.command('EVAL',RECEIPT,1,this.key(room,`receipts:${id}`),session,JSON.stringify(receipt),ttl); }
  async receipts(room,id) {
    const pairs = await this.command('HGETALL',this.key(room,`receipts:${id}`)); const result = {};
    if (Array.isArray(pairs)) for (let i=0;i<pairs.length;i+=2) result[pairs[i]]=JSON.parse(pairs[i+1]);
    return result;
  }
  async recent(room,oldest,max) {
    const ids = await this.command('ZREVRANGEBYSCORE',this.key(room,'audios'),'+inf',oldest,'LIMIT',0,max);
    if (!ids?.length) return [];
    return (await this.command('MGET',...ids.map(id => this.key(room,`audio:${id}`)))).filter(Boolean).map(JSON.parse);
  }
}
Object.assign(RedisStore.prototype,teamRedis);
