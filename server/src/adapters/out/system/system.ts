import { createHash, randomBytes, randomInt, randomUUID } from 'node:crypto';
import type { Clock, Hasher, Randomness } from '../../../application/ports/out.ts';

export const systemClock: Clock = { now: () => Date.now() };

export const secureRandom: Randomness = {
  next: () => randomInt(2 ** 32) / 2 ** 32,
  id: () => randomUUID(),
  token: () => randomBytes(32).toString('base64url'),
};

export const sha256: Hasher = { hash: (t) => createHash('sha256').update(t).digest('hex') };
