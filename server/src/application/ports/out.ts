import type { Room } from '../../domain/room.ts';
import type { Scenario } from '../../domain/scenario.ts';

export type Stored = { room: Room; version: number };

export interface RoomRepository {
  /** Faux si le code est déjà utilisé. */
  insert(room: Room, now: number): Promise<boolean>;
  find(code: string): Promise<Stored | null>;
  /** Faux si quelqu'un a écrit entre-temps (version différente). */
  save(room: Room, version: number, now: number): Promise<boolean>;
  deleteIdleSince(instant: number): Promise<void>;
}

export interface Catalog {
  readonly packs: readonly { id: string; name: string }[];
  readonly scenarios: readonly Scenario[];
  readonly dares: readonly string[];
}

export interface Clock { now(): number }

export interface Randomness {
  /** Nombre dans [0, 1[, imprévisible. */
  next(): number;
  id(): string;
  token(): string;
}

export interface Hasher { hash(token: string): string }
