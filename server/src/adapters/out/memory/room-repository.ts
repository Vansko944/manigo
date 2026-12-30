import type { RoomRepository, Stored } from '../../../application/ports/out.ts';

/** Pour les tests et le développement : tout disparaît à l'arrêt. */
export function createMemoryRooms(): RoomRepository {
  const rows = new Map<string, Stored & { touchedAt: number }>();
  return {
    async insert(room, now) {
      if (rows.has(room.code)) return false;
      rows.set(room.code, { room: structuredClone(room), version: 1, touchedAt: now });
      return true;
    },
    async find(code) {
      const row = rows.get(code);
      return row ? { room: structuredClone(row.room), version: row.version } : null;
    },
    async save(room, version, now) {
      if (rows.get(room.code)?.version !== version) return false;
      rows.set(room.code, { room: structuredClone(room), version: version + 1, touchedAt: now });
      return true;
    },
    async deleteIdleSince(instant) {
      for (const [code, row] of rows) if (row.touchedAt < instant) rows.delete(code);
    },
  };
}
