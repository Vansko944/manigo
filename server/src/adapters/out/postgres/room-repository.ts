import type { Pool } from 'pg';
import type { RoomRepository } from '../../../application/ports/out.ts';

export const SCHEMA = `
  CREATE TABLE IF NOT EXISTS rooms (
    code       TEXT PRIMARY KEY,
    version    INTEGER NOT NULL,
    state      JSONB NOT NULL,
    touched_at TIMESTAMPTZ NOT NULL
  );
  CREATE INDEX IF NOT EXISTS rooms_touched_at ON rooms (touched_at);
`;

export function createPostgresRooms(pool: Pick<Pool, 'query'>): RoomRepository {
  return {
    async insert(room, now) {
      const r = await pool.query(
        'INSERT INTO rooms (code, version, state, touched_at) VALUES ($1, 1, $2, $3) ON CONFLICT DO NOTHING',
        [room.code, JSON.stringify(room), new Date(now)]);
      return r.rowCount === 1;
    },
    async find(code) {
      const r = await pool.query('SELECT state, version FROM rooms WHERE code = $1', [code]);
      return r.rows[0] ? { room: r.rows[0].state, version: r.rows[0].version } : null;
    },
    async save(room, version, now) {
      const r = await pool.query(
        'UPDATE rooms SET state = $2, version = version + 1, touched_at = $4 WHERE code = $1 AND version = $3',
        [room.code, JSON.stringify(room), version, new Date(now)]);
      return r.rowCount === 1;
    },
    async deleteIdleSince(instant) {
      await pool.query('DELETE FROM rooms WHERE touched_at < $1', [new Date(instant)]);
    },
  };
}
