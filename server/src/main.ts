/** Racine de composition : seul endroit qui connaît tous les adaptateurs. */
import { createHttpServer } from './adapters/in/http/server.ts';
import { loadCatalog } from './adapters/out/catalog/json-catalog.ts';
import { createMemoryRooms } from './adapters/out/memory/room-repository.ts';
import { secureRandom, sha256, systemClock } from './adapters/out/system/system.ts';
import { createGameService } from './application/game-service.ts';
import type { RoomRepository } from './application/ports/out.ts';

async function chooseRooms(): Promise<RoomRepository> {
  const url = process.env.DATABASE_URL;
  if (!url) {
    if (process.env.NODE_ENV === 'production') throw new Error('DATABASE_URL est obligatoire en production.');
    console.warn('DATABASE_URL absent : parties gardées en mémoire.');
    return createMemoryRooms();
  }
  const { default: pg } = await import('pg');
  const { createPostgresRooms, SCHEMA } = await import('./adapters/out/postgres/room-repository.ts');
  const pool = new pg.Pool({ connectionString: url, max: 10 });
  pool.on('error', (e) => console.error(JSON.stringify({ level: 'error', error: String(e) })));
  await pool.query(SCHEMA);
  return createPostgresRooms(pool);
}

const game = createGameService({
  rooms: await chooseRooms(), catalog: loadCatalog(), clock: systemClock, random: secureRandom, hasher: sha256,
});
const port = Number(process.env.PORT ?? 8787);
const server = createHttpServer(game, { proxyHops: Number(process.env.TRUST_PROXY_HOPS ?? 0) });
server.listen(port, () => console.log(`Manigo écoute sur le port ${port}`));
process.on('SIGTERM', () => server.close(() => process.exit(0)));
