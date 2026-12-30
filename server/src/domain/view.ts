import { expected, nameOf, seats, speakers, twistVisible, type Room } from './room.ts';
import { fill, type Scenario } from './scenario.ts';

/**
 * Ce qu'un joueur a le droit de voir. Seul endroit où un secret peut sortir :
 * le piège et les rôles des autres n'apparaissent qu'à la révélation.
 */
export function viewFor(room: Room, me: string, scenarios: readonly Scenario[], now: number) {
  const r = room.round;
  const revealed = room.phase === 'reveal' || room.phase === 'journal';
  const scenario = r && scenarios.find((s) => s.id === r.scenarioId);
  const text = (t: string) => (r ? fill(t, nameOf(room, r.a), nameOf(room, r.b)) : t);
  const position = (solution: number) => r!.order.indexOf(solution);

  return {
    code: room.code,
    phase: room.phase,
    now,
    me,
    hostId: room.hostId,
    settings: room.settings,
    players: room.players.map((p) => ({
      id: p.id, name: p.name, left: p.left, score: p.score,
      ...(room.phase === 'journal' ? { stats: p.stats } : {}),
    })),
    roundIndex: room.roundIndex,
    roundCount: room.deck.length,
    journal: room.journal,
    round: r && scenario ? {
      title: scenario.title,
      problem: text(scenario.problem),
      twist: twistVisible(room, now) ? text(scenario.twist) : null,
      solutions: r.order.map((s) => ({ text: text(scenario.solutions[s]!.text), risk: text(scenario.solutions[s]!.risk) })),
      role: roleOf(room, me, position),
      seats: seats(room),
      done: doneIds(room),
      waitingFor: expected(room).filter((id) => !doneIds(room).includes(id)),
      speakerId: room.phase === 'speaking' ? speakers(room)[r.speaker] ?? null : null,
      speechEndsAt: r.speechEndsAt,
      debateEndsAt: r.debateEndsAt,
      picked: r.picked === null ? null : position(r.picked),
      reveal: revealed ? {
        trap: position(r.trap),
        saboteurs: r.saboteurs,
        manipulators: Object.entries(r.manipulators).map(([id, s]) => ({ id, target: position(s) })),
        accused: r.accused,
        gains: r.gains,
        dare: r.dare,
      } : null,
    } : null,
  };
}

function roleOf(room: Room, me: string, position: (s: number) => number) {
  const r = room.round!;
  if (!r.players.includes(me)) return null;
  if (r.saboteurs.includes(me)) {
    return { kind: 'saboteur' as const, target: position(r.trap), allies: r.saboteurs.filter((s) => s !== me) };
  }
  const target = r.manipulators[me];
  if (target !== undefined) return { kind: 'manipulateur' as const, target: position(target), allies: [] };
  return { kind: 'innocent' as const, target: null, allies: [] };
}

function doneIds(room: Room): string[] {
  const r = room.round!;
  switch (room.phase) {
    case 'briefing': return r.ready;
    case 'vote': return Object.keys(r.votes);
    case 'accuse': return Object.keys(r.ballots);
    default: return [];
  }
}

export type RoomView = ReturnType<typeof viewFor>;
