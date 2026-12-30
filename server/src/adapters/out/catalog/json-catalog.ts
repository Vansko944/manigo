import { readFileSync } from 'node:fs';
import type { Catalog } from '../../../application/ports/out.ts';

/** Même fichier que l'app iOS : un scénario ajouté sert aux deux. */
export const loadCatalog = (): Catalog =>
  JSON.parse(readFileSync(new URL('../../../../../content/game.json', import.meta.url), 'utf8'));
