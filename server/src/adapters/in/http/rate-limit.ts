/** Fenêtre fixe par adresse. Suffit pour une instance ; à déplacer en base au-delà. */
export function createRateLimit(max: number, windowMs: number, now: () => number = Date.now) {
  const hits = new Map<string, { count: number; resetAt: number }>();
  return (key: string): boolean => {
    const t = now();
    if (hits.size > 10_000) for (const [k, h] of hits) if (h.resetAt <= t) hits.delete(k);
    const hit = hits.get(key);
    if (!hit || hit.resetAt <= t) {
      hits.set(key, { count: 1, resetAt: t + windowMs });
      return true;
    }
    return ++hit.count <= max;
  };
}
