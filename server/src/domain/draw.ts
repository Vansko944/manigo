import { UNDECIDED } from './scenario.ts';

/** Nombre dans [0, 1[. Injecté : le domaine ne connaît pas Math.random. */
export type Rng = () => number;

export const shuffle = <T>(items: readonly T[], rng: Rng): T[] => {
  const a = [...items];
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(rng() * (i + 1));
    [a[i], a[j]] = [a[j]!, a[i]!];
  }
  return a;
};

export const MIN_PLAYERS = 3;
export const MAX_PLAYERS = 10;
export const maxSaboteurs = (players: number) => Math.min(3, Math.floor((players - 1) / 2));
export const maxManipulators = (players: number, saboteurs: number) =>
  Math.min(3, players - saboteurs - 1);
export const solutionCount = (players: number) => (players < 6 ? 4 : 5);

export type Draw = {
  /** Joueurs cités dans le scénario. */
  a: string;
  b: string;
  saboteurs: string[];
  /** joueur → solution à faire gagner */
  manipulators: Record<string, number>;
  trap: number;
  /** Ordre d'affichage : la position 0 est la lettre A. */
  order: number[];
};

export function drawRound(players: string[], saboteurs: number, manipulators: number, rng: Rng): Draw {
  const cast = shuffle(players, rng);
  const dealt = shuffle(players, rng);
  const nSab = Math.min(saboteurs, maxSaboteurs(players.length));
  const nMan = Math.min(manipulators, maxManipulators(players.length, nSab));
  const order = [...shuffle([0, 1, 2, 3], rng).slice(0, solutionCount(players.length) - 1), UNDECIDED];
  const trap = order[Math.floor(rng() * order.length)]!;
  const free = shuffle(order.filter((s) => s !== trap), rng);
  return {
    a: cast[0]!,
    b: cast[1]!,
    saboteurs: dealt.slice(0, nSab),
    manipulators: Object.fromEntries(
      dealt.slice(nSab, nSab + nMan).map((p, k) => [p, free[k % free.length]!]),
    ),
    trap,
    order,
  };
}

/** Un scénario de chaque paquet à tour de rôle, les jamais joués d'abord. */
export function drawDeck(
  scenarios: readonly { id: string; pack: string }[], packs: string[], rounds: number,
  played: string[], rng: Rng,
): string[] {
  const piles = shuffle(packs, rng).map((pack) => {
    const ids = shuffle(scenarios.filter((s) => s.pack === pack).map((s) => s.id), rng);
    return [...ids.filter((i) => !played.includes(i)), ...ids.filter((i) => played.includes(i))];
  });
  const deck: string[] = [];
  for (let turn = 0; deck.length < rounds && piles.some((p) => p[turn]); turn++) {
    for (const pile of piles) if (pile[turn] && deck.length < rounds) deck.push(pile[turn]!);
  }
  return deck;
}
