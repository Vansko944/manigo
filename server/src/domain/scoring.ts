import { UNDECIDED } from './scenario.ts';
import type { Draw } from './draw.ts';

/** Majorité relative ; égalité ou aucun vote = on ne tranche pas. */
export function electSolution(votes: number[]): number {
  const count = new Map<number, number>();
  for (const v of votes) count.set(v, (count.get(v) ?? 0) + 1);
  const ranked = [...count].sort((x, y) => y[1] - x[1]);
  if (!ranked.length || ranked[0]![1] === ranked[1]?.[1]) return UNDECIDED;
  return ranked[0]![0];
}

/**
 * Les `seats` joueurs les plus soupçonnés. Une égalité à cheval sur la dernière
 * place ne désigne personne : on n'accuse pas au hasard.
 */
export function electAccused(ballots: string[][], seats: number): string[] {
  const count = new Map<string, number>();
  for (const id of ballots.flat()) count.set(id, (count.get(id) ?? 0) + 1);
  const ranked = [...count].sort((x, y) => y[1] - x[1]);
  const firstOut = ranked[seats]?.[1] ?? 0;
  return ranked.slice(0, seats).filter(([, n]) => n > firstOut).map(([id]) => id);
}

export function gains(players: string[], draw: Draw, picked: number, accused: string[]): Record<string, number> {
  const trapped = picked === draw.trap;
  const caught = draw.saboteurs.filter((s) => accused.includes(s)).length;
  return Object.fromEntries(players.map((p) => {
    const exposed = accused.includes(p);
    if (draw.saboteurs.includes(p)) return [p, trapped ? (exposed ? 1 : 3) : exposed ? 0 : 1];
    const target = draw.manipulators[p];
    let points = caught;
    if (!trapped) points += target === picked ? 4 : 2;
    if (target !== undefined && exposed) points += 2;
    return [p, points];
  }));
}

export type Stats = { liar: number; pigeon: number; busted: number; bluff: number };
export const noStats = (): Stats => ({ liar: 0, pigeon: 0, busted: 0, bluff: 0 });

export function updateStats(stats: Stats, player: string, draw: Draw, picked: number, accused: string[]): Stats {
  const s = { ...stats };
  const exposed = accused.includes(player);
  const target = draw.manipulators[player];
  if (draw.saboteurs.includes(player)) exposed ? s.busted++ : s.liar++;
  else if (target !== undefined) {
    if (target === picked) s.liar++;
    if (exposed) s.bluff++;
  } else if (exposed) s.pigeon++;
  return s;
}
