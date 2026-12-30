import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import { after, before, test } from 'node:test';
import { createHttpServer } from '../src/adapters/in/http/server.ts';
import { loadCatalog } from '../src/adapters/out/catalog/json-catalog.ts';
import { createMemoryRooms } from '../src/adapters/out/memory/room-repository.ts';
import { secureRandom, sha256 } from '../src/adapters/out/system/system.ts';
import { createGameService } from '../src/application/game-service.ts';
import type { RoomView } from '../src/domain/view.ts';
import { settings } from './helpers.ts';

let now = 1_000_000;
const catalog = loadCatalog();
const game = createGameService({ rooms: createMemoryRooms(), catalog, clock: { now: () => now }, random: secureRandom, hasher: sha256 });
const server = createHttpServer(game, { entriesPerMinute: 200 });
let base = '';
before(async () => {
  await new Promise<void>((r) => server.listen(0, '127.0.0.1', r));
  base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
});
after(() => server.close());

async function call(method: string, path: string, token = '', body?: unknown) {
  const res = await fetch(base + path, { method, headers: { authorization: `Bearer ${token}` }, body: body ? JSON.stringify(body) : undefined });
  return { status: res.status, body: res.status === 204 ? null : await res.json() as any };
}
async function table(names: string[], custom = settings) {
  const host = (await call('POST', '/v1/rooms', '', { name: names[0], settings: custom })).body;
  const path = `/v1/rooms/${host.view.code}`;
  const tokens: string[] = [host.token];
  for (const name of names.slice(1)) tokens.push((await call('POST', `${path}/players`, '', { name })).body.token);
  const act = (i: number, action: object) => call('POST', `${path}/actions`, tokens[i], action);
  const view = async (i: number): Promise<RoomView> => (await call('GET', path, tokens[i])).body;
  return { path, tokens, act, view };
}

test('une partie complète, du salon au journal', async () => {
  const t = await table(['Léa', 'Tom', 'Inès', 'Max']);
  const n = 4;
  assert.equal((await t.act(1, { type: 'start' })).body.error, 'HOST_ONLY');
  assert.equal((await t.act(0, { type: 'start' })).status, 200);
  for (let round = 0; round < 3; round++) {
    const views = await Promise.all([0, 1, 2, 3].map(t.view));
    assert.deepEqual(views.map((v) => v.round!.role!.kind).sort(), ['innocent', 'innocent', 'manipulateur', 'saboteur']);
    for (const v of views) {
      assert.equal(v.round!.reveal, null);
      assert.equal(v.round!.twist, null);
      assert.equal(v.round!.solutions.length, 4);
      assert.doesNotMatch(JSON.stringify(v), /tokenHash|consequence|\{[AB]\}/);
      const others = JSON.stringify({ ...v, round: { ...v.round, role: null } });
      assert.doesNotMatch(others, /saboteur"|trap|manipulateur"/, 'aucun secret hors de son propre rôle');
      if (v.round!.role!.kind === 'innocent') assert.equal(v.round!.role!.target, null);
    }
    // Tous prêts en même temps : les écritures concurrentes ne se perdent pas.
    const all = await Promise.all([0, 1, 2, 3].map((i) => t.act(i, { type: 'ready' })));
    assert.ok(all.every((r) => r.status === 200));
    let v = await t.view(0);
    assert.equal(v.phase, 'speaking');
    assert.equal(v.round!.speakerId, v.players[round % n]!.id);
    for (let i = 0; i < n; i++) {
      const speaker = (i + round) % n;
      const outsider = [1, 2, 3].find((x) => x !== speaker)!;
      assert.equal((await t.act(outsider, { type: 'endSpeech' })).body.error, 'NOT_YOUR_TURN');
      assert.equal((await t.act(speaker, { type: 'startSpeech' })).body.round.speechEndsAt, now + 30_000);
      assert.equal((await t.act(speaker, { type: 'endSpeech' })).status, 200);
    }
    v = await t.view(1);
    assert.equal(v.phase, 'debate');
    now += 29_000;
    assert.equal((await t.view(1)).round!.twist, null);
    now += 1_000;
    assert.ok((await t.view(1)).round!.twist);
    assert.equal((await t.act(1, { type: 'vote', position: 0 })).body.error, 'WRONG_PHASE');
    now += 30_000;
    assert.equal((await t.view(1)).phase, 'vote');
    for (let i = 0; i < n; i++) await t.act(i, { type: 'vote', position: 1 });
    v = await t.view(2);
    assert.equal(v.phase, 'accuse');
    assert.equal(v.round!.picked, 1);
    assert.equal((await t.act(0, { type: 'accuse', players: [v.players[0]!.id] })).body.error, 'INVALID_CHOICE');
    for (let i = 0; i < n; i++) await t.act(i, { type: 'accuse', players: [v.players[(i + 1) % n]!.id] });
    v = await t.view(3);
    assert.equal(v.phase, 'reveal');
    assert.deepEqual(v.round!.reveal!.accused, [], 'une voix chacun : personne');
    assert.ok(v.round!.reveal!.dare);
    assert.equal(v.journal.length, round + 1);
    assert.equal((await t.act(0, { type: 'next' })).status, 200);
  }
  const end = await t.view(0);
  assert.equal(end.phase, 'journal');
  assert.ok(end.players.every((p) => p.stats));
  assert.equal((await t.act(0, { type: 'lobby' })).body.phase, 'lobby');
});

test('un départ débloque la table et transmet la partie', async () => {
  const t = await table(['A', 'B', 'C', 'D']);
  await t.act(0, { type: 'start' });
  for (const i of [1, 2, 3]) await t.act(i, { type: 'ready' });
  assert.equal((await t.view(1)).phase, 'briefing');
  assert.equal((await call('DELETE', `${t.path}/players/me`, t.tokens[0])).status, 204);
  const v = await t.view(1);
  assert.equal(v.phase, 'speaking');
  assert.equal(v.hostId, v.me);
  assert.notEqual(v.round!.speakerId, v.players[0]!.id, "la personne partie n'a pas la parole");
  assert.equal((await call('GET', t.path, t.tokens[0])).status, 401);
  for (let i = 0; i < 4; i++) await t.act(1, { type: 'force' });
  assert.equal((await t.act(1, { type: 'force' })).body.phase, 'accuse');
  const end = await t.act(1, { type: 'force' });
  assert.equal(end.body.phase, 'reveal');
});

test('refus propres', async () => {
  const t = await table(['Zoé', 'Bob']);
  assert.equal((await call('POST', `${t.path}/players`, '', { name: 'zoe' })).body.error, 'NAME_TAKEN');
  assert.equal((await call('POST', `${t.path}/players`, '', { name: '   ' })).body.error, 'INVALID_NAME');
  assert.equal((await t.act(0, { type: 'start' })).body.error, 'NOT_ENOUGH_PLAYERS');
  assert.equal((await t.act(0, { type: 'nope' })).status, 400);
  assert.equal((await call('GET', t.path, 'faux')).status, 401);
  assert.equal((await call('GET', '/v1/rooms/ZZZZZ', 'x')).status, 404);
  assert.equal((await call('POST', '/v1/rooms', '', { name: 'A', settings: { ...settings, packs: ['x'] } })).body.error, 'INVALID_SETTINGS');
  assert.equal((await call('POST', '/v1/rooms', '', { name: 'A' })).status, 400);
  assert.equal((await call('POST', '/v1/rooms', '', { name: 'x'.repeat(9000) })).status, 413);
  await t.act(0, { type: 'kick', player: (await t.view(1)).me });
  assert.equal((await call('GET', t.path, t.tokens[1])).status, 401);
});
