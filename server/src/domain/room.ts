import { DomainError } from './errors.ts';
import {
  drawDeck, drawRound, MAX_PLAYERS, MIN_PLAYERS, shuffle,
  type Draw, type Rng,
} from './draw.ts';
import { electAccused, electSolution, gains, noStats, updateStats, type Stats } from './scoring.ts';
import { fill, type Scenario } from './scenario.ts';

export type Settings = {
  saboteurs: number;
  manipulators: number;
  rounds: number;
  packs: string[];
  dares: boolean;
  /** Secondes par joueur, 0 = pas de tour de parole. */
  speechSeconds: number;
  debateSeconds: number;
};

export type Phase =
  | 'lobby' | 'briefing' | 'speaking' | 'debate' | 'vote' | 'accuse' | 'reveal' | 'journal';

export type Player = {
  id: string; name: string; tokenHash: string; left: boolean; score: number; stats: Stats;
};

export type Round = Draw & {
  scenarioId: string;
  /** Joueurs distribués au début de la manche. */
  players: string[];
  ready: string[];
  speaker: number;
  speechEndsAt: number | null;
  debateStartedAt: number | null;
  debateEndsAt: number | null;
  votes: Record<string, number>;
  ballots: Record<string, string[]>;
  picked: number | null;
  accused: string[];
  gains: Record<string, number>;
  dare: { player: string; text: string } | null;
};

export type Room = {
  code: string;
  hostId: string;
  settings: Settings;
  players: Player[];
  phase: Phase;
  deck: string[];
  played: string[];
  roundIndex: number;
  round: Round | null;
  journal: { title: string; text: string }[];
};

/** Ce dont les règles ont besoin du monde extérieur, fourni par l'application. */
export type World = {
  now: number;
  rng: Rng;
  scenarios: readonly Scenario[];
  dares: readonly string[];
};

const need = (ok: boolean, ...error: ConstructorParameters<typeof DomainError>): void => {
  if (!ok) throw new DomainError(...error);
};
const inPhase = (room: Room, ...phases: Phase[]) =>
  need(phases.includes(room.phase), 'WRONG_PHASE', 'La partie est déjà passée à la suite.');
const hostOnly = (room: Room, by: string) =>
  need(room.hostId === by, 'HOST_ONLY', "Seule la personne qui a créé la partie peut faire ça.");

const nameKey = (s: string) =>
  s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^\p{L}\p{N}]/gu, '');

export const present = (room: Room) => room.players.filter((p) => !p.left);
/** Ceux dont on attend une réponse : distribués dans la manche et toujours là. */
export const expected = (room: Room) =>
  present(room).filter((p) => room.round?.players.includes(p.id)).map((p) => p.id);

export function checkSettings(s: Settings, knownPacks: string[]): Settings {
  const ok = [1, 2, 3].includes(s.saboteurs) && [0, 1, 2, 3].includes(s.manipulators)
    && [3, 5].includes(s.rounds) && [0, 15, 30, 60].includes(s.speechSeconds)
    && [60, 120, 180, 300].includes(s.debateSeconds) && typeof s.dares === 'boolean'
    && Array.isArray(s.packs) && s.packs.length > 0 && s.packs.every((p) => knownPacks.includes(p));
  need(ok, 'INVALID_SETTINGS', 'Ces réglages ne sont pas valides.');
  return { ...s, packs: [...new Set(s.packs)] };
}

function newPlayer(room: Pick<Room, 'players'>, id: string, rawName: string, tokenHash: string): Player {
  const name = String(rawName ?? '').trim().replace(/\s+/g, ' ');
  need(name.length > 0 && name.length <= 16 && nameKey(name) !== '', 'INVALID_NAME', 'Choisis un prénom de 1 à 16 caractères.');
  need(!room.players.some((p) => !p.left && nameKey(p.name) === nameKey(name)), 'NAME_TAKEN', 'Ce prénom est déjà pris. Ajoute une initiale.');
  return { id, name, tokenHash, left: false, score: 0, stats: noStats() };
}

export function createRoom(code: string, hostId: string, name: string, tokenHash: string, settings: Settings): Room {
  return {
    code, hostId, settings, players: [newPlayer({ players: [] }, hostId, name, tokenHash)],
    phase: 'lobby', deck: [], played: [], roundIndex: 0, round: null, journal: [],
  };
}

export function join(room: Room, id: string, name: string, tokenHash: string): void {
  need(room.phase === 'lobby', 'ALREADY_STARTED', 'Cette partie a déjà commencé.');
  need(room.players.length < MAX_PLAYERS, 'ROOM_FULL', 'La partie est complète : 10 joueurs maximum.');
  room.players.push(newPlayer(room, id, name, tokenHash));
}

export function leave(room: Room, id: string, world: World): void {
  const player = room.players.find((p) => p.id === id);
  if (!player || player.left) return;
  player.left = true;
  if (room.phase === 'lobby') room.players = present(room);
  if (room.hostId === id) room.hostId = present(room)[0]?.id ?? id;
  // Son départ peut débloquer un vote que tout le monde attendait.
  if (room.round && expected(room).length) advanceIfComplete(room, world);
}

export function kick(room: Room, by: string, target: string, world: World): void {
  hostOnly(room, by);
  need(target !== by && present(room).some((p) => p.id === target), 'UNKNOWN_PLAYER', "Ce joueur n'est pas dans la partie.");
  leave(room, target, world);
}

export function changeSettings(room: Room, by: string, settings: Settings, knownPacks: string[]): void {
  hostOnly(room, by);
  inPhase(room, 'lobby');
  room.settings = checkSettings(settings, knownPacks);
}

export function start(room: Room, by: string, world: World): void {
  hostOnly(room, by);
  inPhase(room, 'lobby');
  need(present(room).length >= MIN_PLAYERS, 'NOT_ENOUGH_PLAYERS', 'Il faut au moins 3 joueurs.');
  room.players = present(room).map((p) => ({ ...p, score: 0, stats: noStats() }));
  room.deck = drawDeck(world.scenarios, room.settings.packs, room.settings.rounds, room.played, world.rng);
  room.journal = [];
  deal(room, 0, world);
}

function deal(room: Room, index: number, world: World): void {
  const ids = present(room).map((p) => p.id);
  need(ids.length >= MIN_PLAYERS, 'NOT_ENOUGH_PLAYERS', 'Il faut au moins 3 joueurs pour continuer.');
  room.roundIndex = index;
  room.phase = 'briefing';
  room.round = {
    ...drawRound(ids, room.settings.saboteurs, room.settings.manipulators, world.rng),
    scenarioId: room.deck[index]!, players: ids, ready: [], speaker: 0, speechEndsAt: null,
    debateStartedAt: null, debateEndsAt: null, votes: {}, ballots: {}, picked: null, accused: [],
    gains: {}, dare: null,
  };
}

const round = (room: Room): Round => {
  need(room.round !== null, 'WRONG_PHASE', "La partie n'a pas commencé.");
  return room.round!;
};
const participant = (room: Room, id: string) =>
  need(expected(room).includes(id), 'UNKNOWN_PLAYER', 'Tu ne joues pas cette manche.');

/** Ordre de parole : la première personne change à chaque manche. */
export const speakers = (room: Room): string[] => {
  const ids = round(room).players;
  const shift = room.roundIndex % ids.length;
  return [...ids.slice(shift), ...ids.slice(0, shift)];
};

export function ready(room: Room, by: string, world: World): void {
  inPhase(room, 'briefing');
  participant(room, by);
  const r = round(room);
  if (!r.ready.includes(by)) r.ready.push(by);
  advanceIfComplete(room, world);
}

export function startSpeech(room: Room, by: string, world: World): void {
  inPhase(room, 'speaking');
  const r = round(room);
  need(speakers(room)[r.speaker] === by || room.hostId === by, 'NOT_YOUR_TURN', "Ce n'est pas ton tour de parole.");
  r.speechEndsAt ??= world.now + room.settings.speechSeconds * 1000;
}

export function endSpeech(room: Room, by: string, world: World): void {
  inPhase(room, 'speaking');
  need(speakers(room)[round(room).speaker] === by || room.hostId === by, 'NOT_YOUR_TURN', "Ce n'est pas ton tour de parole.");
  nextSpeaker(room, world);
}

function nextSpeaker(room: Room, world: World): void {
  const r = round(room);
  const order = speakers(room);
  const here = expected(room);
  do r.speaker++; while (r.speaker < order.length && !here.includes(order[r.speaker]!));
  r.speechEndsAt = null;
  if (r.speaker >= order.length) openDebate(room, world);
}

function openDebate(room: Room, world: World): void {
  const r = round(room);
  room.phase = 'debate';
  r.debateStartedAt = world.now;
  r.debateEndsAt = world.now + room.settings.debateSeconds * 1000;
}

export const twistVisible = (room: Room, now: number): boolean => {
  const r = room.round;
  if (!r?.debateStartedAt || !r.debateEndsAt) return false;
  return room.phase !== 'debate' || now >= (r.debateStartedAt + r.debateEndsAt) / 2;
};

export function vote(room: Room, by: string, position: number, world: World): void {
  inPhase(room, 'vote');
  participant(room, by);
  const r = round(room);
  const solution = r.order[position];
  need(solution !== undefined, 'INVALID_CHOICE', "Cette solution n'existe pas.");
  r.votes[by] = solution!;
  advanceIfComplete(room, world);
}

export const seats = (room: Room) => round(room).saboteurs.length;

export function accuse(room: Room, by: string, targets: string[], world: World): void {
  inPhase(room, 'accuse');
  participant(room, by);
  const r = round(room);
  const ids = Array.isArray(targets) ? [...new Set(targets)] : [];
  need(ids.length === seats(room) && ids.every((id) => id !== by && r.players.includes(id)),
    'INVALID_CHOICE', `Désigne ${seats(room)} autre(s) joueur(s).`);
  r.ballots[by] = ids;
  advanceIfComplete(room, world);
}

/** Passe à la suite sans attendre les retardataires. */
export function force(room: Room, by: string, world: World): void {
  hostOnly(room, by);
  inPhase(room, 'briefing', 'speaking', 'debate', 'vote', 'accuse');
  advance(room, world);
}

export function next(room: Room, by: string, world: World): void {
  hostOnly(room, by);
  inPhase(room, 'reveal');
  if (room.roundIndex + 1 < room.deck.length && present(room).length >= MIN_PLAYERS) deal(room, room.roundIndex + 1, world);
  else room.phase = 'journal';
}

export function backToLobby(room: Room, by: string): void {
  hostOnly(room, by);
  need(room.phase !== 'lobby', 'WRONG_PHASE', 'La partie est déjà dans la salle.');
  room.players = present(room);
  room.phase = 'lobby';
  room.round = null;
}

/** Applique le temps écoulé. Vrai si la partie a changé. */
export function settle(room: Room, world: World): boolean {
  if (room.phase !== 'debate' || world.now < round(room).debateEndsAt!) return false;
  room.phase = 'vote';
  return true;
}

function advanceIfComplete(room: Room, world: World): void {
  const r = round(room);
  const all = (done: (id: string) => boolean) => expected(room).every(done);
  if (room.phase === 'briefing' && all((id) => r.ready.includes(id))) advance(room, world);
  else if (room.phase === 'vote' && all((id) => id in r.votes)) advance(room, world);
  else if (room.phase === 'accuse' && all((id) => id in r.ballots)) advance(room, world);
  else if (room.phase === 'speaking' && !expected(room).includes(speakers(room)[r.speaker]!)) nextSpeaker(room, world);
}

function advance(room: Room, world: World): void {
  const r = round(room);
  switch (room.phase) {
    case 'briefing':
      if (!room.settings.speechSeconds) return openDebate(room, world);
      room.phase = 'speaking';
      return advanceIfComplete(room, world);
    case 'speaking': return nextSpeaker(room, world);
    case 'debate': room.phase = 'vote'; return;
    case 'vote':
      r.picked = electSolution(Object.values(r.votes));
      room.phase = 'accuse';
      return;
    case 'accuse': return reveal(room, world);
    default:
  }
}

function reveal(room: Room, world: World): void {
  const r = round(room);
  const picked = r.picked!;
  r.accused = electAccused(Object.values(r.ballots), seats(room));
  r.gains = gains(r.players, r, picked, r.accused);
  for (const p of room.players) {
    if (!r.players.includes(p.id)) continue;
    p.score += r.gains[p.id]!;
    p.stats = updateStats(p.stats, p.id, r, picked, r.accused);
  }
  if (room.settings.dares) {
    const here = expected(room);
    const lowest = Math.min(...here.map((id) => r.gains[id]!));
    const player = shuffle(here.filter((id) => r.gains[id] === lowest), world.rng)[0];
    const text = shuffle(world.dares, world.rng)[0];
    if (player && text) r.dare = { player, text };
  }
  const scenario = world.scenarios.find((s) => s.id === r.scenarioId)!;
  room.journal.push({ title: scenario.title, text: fill(scenario.solutions[picked]!.consequence, nameOf(room, r.a), nameOf(room, r.b)) });
  room.played.push(r.scenarioId);
  room.phase = 'reveal';
}

export const nameOf = (room: Room, id: string) => room.players.find((p) => p.id === id)?.name ?? '?';
