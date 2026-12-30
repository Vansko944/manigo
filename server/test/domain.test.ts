import assert from 'node:assert/strict';
import { test } from 'node:test';
import { drawDeck, drawRound, maxManipulators, maxSaboteurs, solutionCount } from '../src/domain/draw.ts';
import { electAccused, electSolution, gains } from '../src/domain/scoring.ts';
import { loadCatalog } from '../src/adapters/out/catalog/json-catalog.ts';
import { seeded } from './helpers.ts';

const ids = (n: number) => Array.from({ length: n }, (_, i) => `p${i}`);

test('tirage : rôles disjoints, piège affiché, manipulateurs jamais sur le piège', () => {
  const rng = seeded(1);
  for (let n = 3; n <= 10; n++) for (let s = 1; s <= maxSaboteurs(n); s++) for (let m = 0; m <= maxManipulators(n, s); m++) {
    for (let k = 0; k < 40; k++) {
      const d = drawRound(ids(n), s, m, rng);
      assert.equal(d.saboteurs.length, s);
      assert.equal(Object.keys(d.manipulators).length, m);
      assert.ok(d.saboteurs.every((p) => !(p in d.manipulators)));
      assert.equal(d.order.length, solutionCount(n));
      assert.equal(d.order.at(-1), 4);
      assert.ok(d.order.includes(d.trap));
      assert.ok(Object.values(d.manipulators).every((t) => t !== d.trap && d.order.includes(t)));
      assert.notEqual(d.a, d.b);
    }
  }
});

test('tirage : chaque joueur est saboteur aussi souvent', () => {
  const rng = seeded(7);
  const count: Record<string, number> = {};
  for (let i = 0; i < 5000; i++) for (const p of drawRound(ids(5), 1, 1, rng).saboteurs) count[p] = (count[p] ?? 0) + 1;
  for (const p of ids(5)) assert.ok(Math.abs(count[p]! - 1000) < 120, `${p}: ${count[p]}`);
});

test('barème', () => {
  const draw = { a: 's', b: 'i', saboteurs: ['s'], manipulators: { m: 1 }, trap: 0, order: [0, 1, 2, 4] };
  const g = (picked: number, accused: string[]) => gains(['s', 'm', 'i'], draw, picked, accused);
  assert.deepEqual(g(0, ['i']), { s: 3, m: 0, i: 0 });
  assert.deepEqual(g(0, ['s']), { s: 1, m: 1, i: 1 });
  assert.deepEqual(g(2, ['i']), { s: 1, m: 2, i: 2 });
  assert.deepEqual(g(2, ['s']), { s: 0, m: 3, i: 3 });
  assert.deepEqual(g(1, ['m']), { s: 1, m: 6, i: 2 });
  assert.deepEqual(g(0, ['m']), { s: 3, m: 2, i: 0 });
});

test('vote : majorité, sinon on ne tranche pas', () => {
  assert.equal(electSolution([1, 1, 2]), 1);
  assert.equal(electSolution([1, 2]), 4);
  assert.equal(electSolution([]), 4);
});

test('accusation : une égalité sur la dernière place ne désigne personne', () => {
  assert.deepEqual(electAccused([['a'], ['a'], ['b']], 1), ['a']);
  assert.deepEqual(electAccused([['a'], ['b']], 1), []);
  assert.deepEqual(electAccused([['a', 'b'], ['a', 'c'], ['a', 'b']], 2), ['a', 'b']);
  assert.deepEqual(electAccused([['a', 'b'], ['a', 'c']], 2), ['a']);
});

test('pioche : sans doublon, jamais joués en premier', () => {
  const { scenarios, packs } = loadCatalog();
  const all = packs.map((p) => p.id);
  const first = drawDeck(scenarios, all, 5, [], seeded(3));
  assert.equal(new Set(first.map((id) => scenarios.find((s) => s.id === id)!.pack)).size, 5);
  let played: string[] = [];
  for (let i = 0; i < 6; i++) played = [...played, ...drawDeck(scenarios, all, 5, played, seeded(i))];
  assert.equal(new Set(played).size, 30);
  assert.equal(drawDeck(scenarios, ['trash'], 5, [], seeded(4)).length, 5);
});
