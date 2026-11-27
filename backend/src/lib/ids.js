import crypto from 'node:crypto';

const PREFIX_SET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

export function newId(prefix) {
  return `${prefix}-${Date.now()}-${shortCode(6)}`;
}

export function shortCode(length = 6) {
  let out = '';
  const bytes = crypto.randomBytes(length);
  for (let i = 0; i < length; i += 1) {
    out += PREFIX_SET[bytes[i] % PREFIX_SET.length];
  }
  return out;
}
