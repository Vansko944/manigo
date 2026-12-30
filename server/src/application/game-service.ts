import * as rules from '../domain/room.ts';
import type { Room, Settings, World } from '../domain/room.ts';
import { viewFor } from '../domain/view.ts';
import { ApplicationError, type Action, type GameService } from './ports/in.ts';
import type { Catalog, Clock, Hasher, Randomness, RoomRepository } from './ports/out.ts';

type Deps = { rooms: RoomRepository; catalog: Catalog; clock: Clock; random: Randomness; hasher: Hasher };

/** Sans I, O, 0, 1 : on se dicte le code à voix haute, dans le bruit. */
const LETTERS = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
const CODE_LENGTH = 5;
const ROOM_LIFETIME = 24 * 3600 * 1000;
const ATTEMPTS = 12;

export function createGameService({ rooms, catalog, clock, random, hasher }: Deps): GameService {
  const packs = catalog.packs.map((p) => p.id);
  const world = (): World => ({
    now: clock.now(), rng: () => random.next(), scenarios: catalog.scenarios, dares: catalog.dares,
  });
  const see = (room: Room, me: string) => viewFor(room, me, catalog.scenarios, clock.now());
  const newCode = () =>
    Array.from({ length: CODE_LENGTH }, () => LETTERS[Math.floor(random.next() * LETTERS.length)]).join('');

  function authenticate(room: Room, token: string): string {
    const hash = hasher.hash(token);
    const player = room.players.find((p) => !p.left && p.tokenHash === hash);
    if (!player) throw new ApplicationError('UNAUTHORIZED', "Tu n'es plus dans cette partie.");
    return player.id;
  }

  /** Charge, applique, enregistre ; recommence si un autre joueur a écrit en même temps. */
  async function update<T>(code: string, change: (room: Room, w: World) => T): Promise<T> {
    for (let i = 0; i < ATTEMPTS; i++) {
      const stored = await rooms.find(code);
      if (!stored) throw new ApplicationError('ROOM_NOT_FOUND', "Aucune partie avec ce code.");
      const w = world();
      rules.settle(stored.room, w);
      const result = change(stored.room, w);
      if (await rooms.save(stored.room, stored.version, w.now)) return result;
    }
    throw new ApplicationError('BUSY', 'Trop de monde en même temps. Réessaie.');
  }

  function apply(room: Room, me: string, action: Action, w: World): void {
    switch (action.type) {
      case 'settings': return rules.changeSettings(room, me, action.settings, packs);
      case 'start': return rules.start(room, me, w);
      case 'ready': return rules.ready(room, me, w);
      case 'startSpeech': return rules.startSpeech(room, me, w);
      case 'endSpeech': return rules.endSpeech(room, me, w);
      case 'vote': return rules.vote(room, me, action.position, w);
      case 'accuse': return rules.accuse(room, me, action.players, w);
      case 'force': return rules.force(room, me, w);
      case 'next': return rules.next(room, me, w);
      case 'lobby': return rules.backToLobby(room, me);
      case 'kick': return rules.kick(room, me, action.player, w);
      default: throw new ApplicationError('UNKNOWN_ACTION', 'Action inconnue.');
    }
  }

  return {
    async create(name: string, settings: Settings) {
      const checked = rules.checkSettings(settings, packs);
      await rooms.deleteIdleSince(clock.now() - ROOM_LIFETIME);
      const token = random.token();
      const id = random.id();
      for (let i = 0; i < ATTEMPTS; i++) {
        const room = rules.createRoom(newCode(), id, name, hasher.hash(token), checked);
        if (await rooms.insert(room, clock.now())) return { token, view: see(room, id) };
      }
      throw new ApplicationError('BUSY', 'Impossible de créer une partie. Réessaie.');
    },

    join(code, name) {
      const token = random.token();
      const id = random.id();
      return update(code, (room) => {
        rules.join(room, id, name, hasher.hash(token));
        return { token, view: see(room, id) };
      });
    },

    async view(code, token) {
      const stored = await rooms.find(code);
      if (!stored) throw new ApplicationError('ROOM_NOT_FOUND', "Cette partie n'existe plus.");
      const me = authenticate(stored.room, token);
      // La lecture n'écrit rien : le temps écoulé est rejoué à la prochaine action.
      rules.settle(stored.room, world());
      return see(stored.room, me);
    },

    act(code, token, action) {
      return update(code, (room, w) => {
        const me = authenticate(room, token);
        apply(room, me, action, w);
        return see(room, me);
      });
    },

    leave(code, token) {
      return update(code, (room, w) => rules.leave(room, authenticate(room, token), w));
    },
  };
}
