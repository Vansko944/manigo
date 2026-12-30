import assert from 'node:assert/strict';
import { test } from 'node:test';
import { PGlite } from '@electric-sql/pglite';
import { createMemoryRooms } from '../src/adapters/out/memory/room-repository.ts';
import { createPostgresRooms, SCHEMA } from '../src/adapters/out/postgres/room-repository.ts';
import type { RoomRepository } from '../src/application/ports/out.ts';
import { createRoom } from '../src/domain/room.ts';
import { settings } from './helpers.ts';

const adapters: Record<string, () => Promise<RoomRepository>> = {
  mémoire: async () => createMemoryRooms(),
  postgres: async () => {
    const db = new PGlite();
    await db.exec(SCHEMA);
    return createPostgresRooms({
      query: async (sql: string, args: unknown[]) => {
        const r = await db.query(sql, args);
        return { rows: r.rows, rowCount: r.affectedRows };
      },
    } as never);
  },
};

for (const [name, make] of Object.entries(adapters)) {
  test(`contrat du dépôt : ${name}`, async () => {
    const rooms = await make();
    const room = createRoom('ABCDE', 'h', 'Léa', 'x', settings);
    assert.equal(await rooms.insert(room, 1000), true);
    assert.equal(await rooms.insert(room, 1000), false);
    const found = await rooms.find('ABCDE');
    assert.deepEqual(found, { room, version: 1 });
    found!.room.roundIndex = 2;
    assert.equal((await rooms.find('ABCDE'))!.room.roundIndex, 0);
    assert.equal(await rooms.save(found!.room, 1, 2000), true);
    assert.equal(await rooms.save(found!.room, 1, 2000), false, 'version périmée refusée');
    assert.equal((await rooms.find('ABCDE'))!.version, 2);
    await rooms.deleteIdleSince(2000);
    assert.ok(await rooms.find('ABCDE'));
    await rooms.deleteIdleSince(2001);
    assert.equal(await rooms.find('ABCDE'), null);
  });
}
