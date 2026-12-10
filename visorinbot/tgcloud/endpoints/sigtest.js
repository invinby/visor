import { buildEnvelope } from '../lib/gh.js';
export default async function () {
  const env = await buildEnvelope({ cmd: 'sysinfo' });
  const B = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  const clean = env.base64.replace(/[^A-Za-z0-9+/]/g, '');
  const out = [];
  for (let i = 0; i < clean.length; i += 4) {
    const n = (B.indexOf(clean[i]) << 18) | (B.indexOf(clean[i + 1]) << 12) | ((B.indexOf(clean[i + 2]) & 63) << 6) | (B.indexOf(clean[i + 3]) & 63);
    out.push((n >> 16) & 255);
    if (i + 2 < clean.length) out.push((n >> 8) & 255);
    if (i + 3 < clean.length) out.push(n & 255);
  }
  const bytes = new Uint8Array(out);
  const pub = Uint8Array.from('a5478db56a581c26c6c63e0222841f934f5228c5d7b568a681d77abc3e84adcd'.match(/../g).map((h) => parseInt(h, 16)));
  const key = await crypto.subtle.importKey('raw', pub, { name: 'Ed25519' }, false, ['verify']);
  const sig = bytes.slice(bytes.length - 64);
  const ok = await crypto.subtle.verify({ name: 'Ed25519' }, key, sig, bytes.slice(0, bytes.length - 68));
  return { ok, len: bytes.length };
}
