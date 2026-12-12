// GitHub Contents API wrapper. PAT хранится в kv (секретов-команд у платформы нет).
import { kv, fetch } from 'sdk';

const OWNER = 'invinby';
const REPO = 'visor-c2';
const BRANCH = 'main';
const PAT_KEY = 'secret:GITHUB_PAT';
const PAT_DEFAULT = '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';

const API = `https://api.github.com/repos/${OWNER}/${REPO}/contents`;

async function token() {
  let pat = await kv.get(PAT_KEY);
  if (!pat) { pat = PAT_DEFAULT; await kv.set(PAT_KEY, pat); }
  return pat;
}

function headers(pat) {
  return {
    Authorization: `Bearer ${pat}`,
    Accept: 'application/vnd.github+json',
    'X-GitHub-Api-Version': '2022-11-28',
    'User-Agent': 'visorinbot',
  };
}

const B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

export function b64encode(bytes) {
  let out = '';
  for (let i = 0; i < bytes.length; i += 3) {
    const b0 = bytes[i], b1 = bytes[i + 1], b2 = bytes[i + 2];
    out += B64[b0 >> 2];
    out += B64[((b0 & 3) << 4) | ((b1 ?? 0) >> 4)];
    out += i + 1 < bytes.length ? B64[((b1 & 15) << 2) | ((b2 ?? 0) >> 6)] : '=';
    out += i + 2 < bytes.length ? B64[b2 & 63] : '=';
  }
  return out;
}

export function b64decode(text) {
  const clean = text.replace(/[^A-Za-z0-9+/]/g, '');
  const bytes = [];
  for (let i = 0; i < clean.length; i += 4) {
    const n = (B64.indexOf(clean[i]) << 18) | (B64.indexOf(clean[i + 1]) << 12)
      | ((B64.indexOf(clean[i + 2]) & 63) << 6) | (B64.indexOf(clean[i + 3]) & 63);
    bytes.push((n >> 16) & 255);
    if (i + 2 < clean.length) bytes.push((n >> 8) & 255);
    if (i + 3 < clean.length) bytes.push(n & 255);
  }
  return new Uint8Array(bytes);
}

function uuid() {
  if (globalThis.crypto?.randomUUID) return crypto.randomUUID().replace(/-/g, '');
  let s = '';
  for (let i = 0; i < 32; i++) s += Math.floor(Math.random() * 16).toString(16);
  return s;
}

function field(bytes) {
  const out = new Uint8Array(4 + bytes.length);
  new DataView(out.buffer).setUint32(0, bytes.length, false);
  out.set(bytes, 4);
  return out;
}

const enc = (s) => new TextEncoder().encode(s);

// --- серверная подпись Ed25519 (приватный ключ в kv, один раз) ---

const PRIV_KEY = 'server:ed25519:pkcs8';

function bytesToB64(bytes) {
  let out = '';
  for (let i = 0; i < bytes.length; i += 3) {
    const b0 = bytes[i], b1 = bytes[i + 1], b2 = bytes[i + 2];
    out += B64[b0 >> 2];
    out += B64[((b0 & 3) << 4) | ((b1 ?? 0) >> 4)];
    out += i + 1 < bytes.length ? B64[((b1 & 15) << 2) | ((b2 ?? 0) >> 6)] : '=';
    out += i + 2 < bytes.length ? B64[b2 & 63] : '=';
  }
  return out;
}

function b64ToBytes(text) {
  const clean = text.replace(/[^A-Za-z0-9+/]/g, '');
  const out = [];
  for (let i = 0; i < clean.length; i += 4) {
    const n = (B64.indexOf(clean[i]) << 18) | (B64.indexOf(clean[i + 1]) << 12)
      | ((B64.indexOf(clean[i + 2]) & 63) << 6) | (B64.indexOf(clean[i + 3]) & 63);
    out.push((n >> 16) & 255);
    if (i + 2 < clean.length) out.push((n >> 8) & 255);
    if (i + 3 < clean.length) out.push(n & 255);
  }
  return new Uint8Array(out);
}

async function serverPrivateKey() {
  let stored = await kv.get(PRIV_KEY);
  if (!stored) {
    const pair = await crypto.subtle.generateKey({ name: 'Ed25519' }, true, ['sign', 'verify']);
    const pkcs8 = await crypto.subtle.exportKey('pkcs8', pair.privateKey);
    stored = bytesToB64(new Uint8Array(pkcs8));
    await kv.set(PRIV_KEY, stored);
  }
  return crypto.subtle.importKey('pkcs8', b64ToBytes(stored), { name: 'Ed25519' }, false, ['sign']);
}

async function sign(bytes) {
  const key = await serverPrivateKey();
  return new Uint8Array(await crypto.subtle.sign({ name: 'Ed25519' }, key, bytes));
}

// Envelope с подписью сервера: magic VZP1 + task_id + kind + body + nonce + ts + sig.
export async function buildEnvelope(body) {
  const taskIdHex = uuid();
  const taskId = new Uint8Array(16);
  for (let i = 0; i < 16; i++) taskId[i] = parseInt(taskIdHex.substr(i * 2, 2), 16);
  const nonce = new Uint8Array(16);
  for (let i = 0; i < 16; i++) nonce[i] = Math.floor(Math.random() * 256);
  const ts = new Uint8Array(8);
  new DataView(ts.buffer).setBigUint64(0, BigInt(Math.floor(Date.now() / 1000)), false);
  const parts = [
    enc('VZP1'),
    field(taskId),
    field(new Uint8Array([5])), // kind = cmd
    field(enc(JSON.stringify(body))),
    field(nonce),
    field(ts),
  ];
  let total = 0; for (const p of parts) total += p.length;
  const region = new Uint8Array(total);
  let off = 0; for (const p of parts) { region.set(p, off); off += p.length; }
  const sig = await sign(region);
  const out = new Uint8Array(total + 4 + 64);
  out.set(region, 0);
  new DataView(out.buffer).setUint32(total, 64, false);
  out.set(sig, total + 4);
  return { taskId: taskIdHex, base64: b64encode(out) };
}

async function put(path, content, message, sha) {
  const pat = await token();
  const body = { message, content, branch: BRANCH };
  if (sha) body.sha = sha;
  let res = await fetch(`${API}/${path}`, { method: 'PUT', headers: headers(pat), body: fetch.body.json(body) });
  if (res.status === 409 || res.status === 422) {
    const info = await get(path);
    if (info?.sha) {
      body.sha = info.sha;
      res = await fetch(`${API}/${path}`, { method: 'PUT', headers: headers(pat), body: fetch.body.json(body) });
    }
  }
  return res.status;
}

async function get(path) {
  const pat = await token();
  const res = await fetch(`${API}/${path}?ref=${BRANCH}`, { headers: headers(pat) });
  if (res.status !== 200) return null;
  return res.json();
}

async function del(path, sha) {
  const pat = await token();
  const res = await fetch(`${API}/${path}`, {
    method: 'DELETE', headers: headers(pat),
    body: fetch.body.json({ message: 'delivered', sha, branch: BRANCH }),
  });
  return res.status;
}

export async function putCmd(device, envelope) {
  return put(`dev/${device}/in.json`, envelope.base64, envelope.taskId);
}

export async function listDevices() {
  const pat = await token();
  const res = await fetch(`${API}/dev?ref=${BRANCH}`, { headers: headers(pat) });
  if (res.status !== 200) return [];
  const items = await res.json();
  const ids = Array.isArray(items) ? items.filter((x) => x.type === 'dir').map((x) => x.name) : [];
  const found = [];
  for (const id of ids) {
    const info = await deviceInfo(id);
    if (info) found.push({ id, info });
  }
  return found;
}

export async function deviceInfo(device) {
  const entry = await get(`dev/${device}/info.json`);
  if (!entry?.content) return null;
  try {
    return JSON.parse(new TextDecoder().decode(b64decode(entry.content)));
  } catch {
    return null;
  }
}

export async function helloInfo(device) {
  const entry = await get(`dev/${device}/hello.json`);
  if (!entry?.content) return null;
  try {
    return JSON.parse(new TextDecoder().decode(b64decode(entry.content)));
  } catch {
    return null;
  }
}

export async function listOut(device) {
  const pat = await token();
  const res = await fetch(`${API}/dev/${device}/out?ref=${BRANCH}`, { headers: headers(pat) });
  if (res.status !== 200) return [];
  const items = await res.json();
  return Array.isArray(items) ? items.map((x) => ({ name: x.name, sha: x.sha, size: x.size })) : [];
}

export async function readOut(device, name) {
  const entry = await get(`dev/${device}/out/${name}`);
  if (!entry?.content) return null;
  return b64decode(entry.content);
}

// Ждём dev/<device>/out/<taskId>.json до timeoutMs. Отдаём байты envelope или null.
export async function awaitOut(device, taskId, timeoutMs = 60000) {
  const pat = await token();
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    const res = await fetch(`${API}/dev/${device}/out/${taskId}.json?ref=${BRANCH}&t=${Date.now()}`, { headers: headers(pat) });
    if (res.status === 200) {
      const entry = await res.json();
      return b64decode(entry.content);
    }
    if (res.status === 403 || res.status === 429) break;
  }
  return null;
}

// Достаёт body из Envelope: magic VZP1 + task_id + kind + body + nonce + ts + sig.
export function envelopeBody(bytes) {
  let offset = 4;
  const nextField = () => {
    const length = new DataView(bytes.buffer, bytes.byteOffset + offset, 4).getUint32(0, false);
    offset += 4;
    const field = bytes.slice(offset, offset + length);
    offset += length;
    return field;
  };
  nextField();
  nextField();
  return new TextDecoder().decode(nextField());
}

export async function delOut(device, name) {
  const info = await get(`dev/${device}/out/${name}`);
  if (!info?.sha) return 0;
  return del(`dev/${device}/out/${name}`, info.sha);
}
