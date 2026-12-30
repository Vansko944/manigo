import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { test } from 'node:test';

const src = resolve(import.meta.dirname, '../src');
const imports = (folder: string) =>
  readdirSync(join(src, folder), { recursive: true, encoding: 'utf8' })
    .filter((f) => f.endsWith('.ts'))
    .flatMap((f) => {
      const file = join(src, folder, f);
      return [...readFileSync(file, 'utf8').matchAll(/from '([^']+)'/g)].map(([, spec]) => ({
        file: relative(src, file),
        to: spec!.startsWith('.') ? relative(src, resolve(dirname(file), spec!)) : spec!,
      }));
    });

test("hexagone : le domaine n'importe que le domaine", () => {
  assert.deepEqual(imports('domain').filter((i) => !i.to.startsWith('domain/')), []);
});
test("hexagone : l'application ignore les adaptateurs et les bibliothèques", () => {
  assert.deepEqual(imports('application').filter((i) => !/^(domain|application)\//.test(i.to)), []);
});
