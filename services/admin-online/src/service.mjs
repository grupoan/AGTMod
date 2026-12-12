import { createHash, timingSafeEqual } from 'node:crypto';
import { TeamService, validateTeam, TeamInputError } from './team.mjs';

export const ACTIVE_MS = 120_000;
export const RETAIN_SECONDS = 7 * 24 * 3600;
const MAX_ADMINS = 200;
const states = new Set(['received', 'downloaded', 'playing', 'failed']);
const errors = new Set(['download', 'invalid_wav', 'device', 'expired', 'cancelled']);
export class ApiError extends Error {
  constructor(status, code) { super(code); this.status = status; this.code = code; }
}
const assert = (ok, code = 'invalid_request') => { if (!ok) throw new ApiError(400, code); };
const hex = (s, n) => typeof s === 'string' && s.length === n && /^[a-f0-9]+$/.test(s);
const digestKey = s => createHash('sha256').update(s).digest('hex');
export const roomKey = room => digestKey(room.toLowerCase());

export function authenticate(header, secret) {
  if (typeof secret !== 'string' || secret.length < 32) throw new ApiError(503, 'not_configured');
  if (typeof header !== 'string' || header.length > 600 || !header.startsWith('Bearer ')) throw new ApiError(401, 'unauthorized');
  const a = Buffer.from(digestKey(header.slice(7)), 'hex');
  const b = Buffer.from(digestKey(secret), 'hex');
  if (!timingSafeEqual(a, b)) throw new ApiError(401, 'unauthorized');
}

export function validate(input, allowedRooms = '') {
  assert(input && typeof input === 'object' && !Array.isArray(input));
  assert(input.schema === 1);
  assert(typeof input.room === 'string' && input.room.length <= 96 && /^[a-zA-Z0-9.:[\]_-]+:\d{1,5}$/.test(input.room), 'invalid_room');
  const allow = allowedRooms.split(',').map(s => s.trim().toLowerCase()).filter(Boolean);
  if (allow.length && !allow.includes(input.room.toLowerCase())) throw new ApiError(403, 'room_not_allowed');
  const a = input.actor;
  assert(a && typeof a === 'object' && hex(a.session, 32), 'invalid_session');
  assert(typeof a.nick === 'string' && /^[a-zA-Z0-9_[\]().$@=\-]{1,24}$/.test(a.nick), 'invalid_nick');
  assert(typeof a.version === 'string' && a.version.length <= 32 && /^\d+\.\d+\.\d+$/.test(a.version), 'invalid_version');
  assert(['admin', 'cbf'].includes(a.mode) && typeof a.voice === 'boolean', 'invalid_actor');
  assert(typeof input.wantAdmins === 'boolean');
  assert(Array.isArray(input.publish) && input.publish.length <= 2);
  assert(Array.isArray(input.receipts) && input.receipts.length <= 10);
  for (const p of input.publish) assert(p && hex(p.id, 32) && hex(p.digest, 64), 'invalid_audio');
  for (const r of input.receipts) {
    assert(r && hex(r.id, 32) && states.has(r.status), 'invalid_receipt');
    assert(r.error === undefined || errors.has(r.error), 'invalid_audio_error');
  }
  assert(input.lastSent === undefined || hex(input.lastSent, 32), 'invalid_last_audio');
  assert(input.wantStorage===undefined || typeof input.wantStorage==='boolean','invalid_storage_request');
  if(input.team!==undefined){try{validateTeam(input.team,a);}catch(e){if(e instanceof TeamInputError)throw new ApiError(400,e.message);throw e;}}
  return input;
}

export class OnlineService {
  constructor(store, { now = Date.now, allowedRooms = '' } = {}) {
    this.store = store; this.now = now; this.allowedRooms = allowedRooms;
  }
  async sync(raw, ip = 'unknown') {
    const input = validate(raw, this.allowedRooms);
    const now = this.now(); const room = roomKey(input.room);
    // Hash the transport address; never retain a plaintext client IP or accept it from JSON.
    if (!await this.store.rate(`ip:${digestKey(ip)}`, 600, 60) || !await this.store.rate(`session:${room}:${input.actor.session}`, 120, 60)) throw new ApiError(429, 'rate_limited');
    const { session, nick, version, mode, voice } = input.actor;
    const actor = { session, nick, version, mode, voice, lastSeen: now };
    await this.store.presence(room, actor, now - ACTIVE_MS);
    const online = await this.store.admins(room, now - ACTIVE_MS, MAX_ADMINS);
    const byNick = new Map();
    for (const a of online.sort((a,b) => b.lastSeen-a.lastSeen)) if (!byNick.has(a.nick.toLowerCase())) byNick.set(a.nick.toLowerCase(), a);
    const accepted = { publish: [], receipts: [] };
    for (const p of input.publish) {
      const existing = await this.store.message(room, p.id);
      if (existing && (existing.senderSession !== actor.session || existing.digest !== p.digest)) throw new ApiError(409, 'audio_id_conflict');
      if (!existing) {
        const expected = [...byNick.values()].filter(a => a.voice && a.nick.toLowerCase() !== actor.nick.toLowerCase()).map(a => ({ session: a.session, nick: a.nick }));
        await this.store.publish(room, { id: p.id, digest: p.digest, sender: actor.nick, senderSession: actor.session, createdAt: now, expected });
      }
      accepted.publish.push(p.id);
    }
    for (const r of input.receipts) {
      const message = await this.store.message(room, r.id);
      if (message && message.sender.toLowerCase() !== actor.nick.toLowerCase()) {
        const ttl = Math.max(1, Math.ceil((message.createdAt + RETAIN_SECONDS*1000 - now)/1000));
        await this.store.receipt(room, r.id, actor.session, { nick: actor.nick, status: r.status, at: now, ...(r.error ? { error: r.error } : {}) }, ttl);
      }
      // Unknown/expired IDs have no effect and do not cause an endless client retry.
      accepted.receipts.push(`${r.id}:${r.status}`);
    }
    const recent = await this.store.recent(room, now - 90_000, 8);
    const messages = recent.map(({ id, digest, sender, senderSession, createdAt }) => ({ id, digest, sender, senderSession, createdAt }));
    let delivery = null;
    if (input.lastSent) {
      const message = await this.store.message(room, input.lastSent);
      if (message?.senderSession === actor.session) {
        const receipts = await this.store.receipts(room, message.id);
        const recipients = new Map(message.expected.map(a => [a.nick.toLowerCase(), { nick: a.nick, status: 'pending' }]));
        const rank = { pending:0, received:1, downloaded:2, failed:3, playing:4 };
        for (const r of Object.values(receipts)) {
          const key = r.nick.toLowerCase();
          if (key !== message.sender.toLowerCase() && (rank[r.status] || 0) >= (rank[recipients.get(key)?.status] || 0)) recipients.set(key, { nick:r.nick, status:r.status, at:r.at, ...(r.error ? { error:r.error } : {}) });
        }
        delivery = { id: message.id, createdAt: message.createdAt, recipients: [...recipients.values()].sort((a,b) => a.nick.localeCompare(b.nick)).slice(0,MAX_ADMINS) };
      }
    }
    // Nick/session/version are client-reported observations, not proof of a server admin role.
    const admins = input.wantAdmins ? [...byNick.values()].sort((a,b) => a.nick.localeCompare(b.nick)).map(a => ({ nick:a.nick, version:a.version, mode:a.mode, voice:a.voice, lastSeen:a.lastSeen })) : [];
    const team=input.team?await new TeamService(this.store).sync(input.team,{room,actor:{...actor,ownerKey:input.actor.ownerKey,clan:input.actor.clan},now}):undefined;
    return { schema:1, serverTime:now, activeForSeconds:ACTIVE_MS/1000, admins, messages, delivery, accepted, ...(team?{team}:{}) };
  }
}
