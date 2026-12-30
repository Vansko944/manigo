import { createServer, type IncomingMessage, type Server } from 'node:http';
import { ApplicationError, type Action, type GameService } from '../../../application/ports/in.ts';
import { DomainError } from '../../../domain/errors.ts';
import { createRateLimit } from './rate-limit.ts';

type Options = { proxyHops?: number; entriesPerMinute?: number };

const MAX_BODY = 8 * 1024;
const STATUS: Record<string, number> = {
  ROOM_NOT_FOUND: 404, UNAUTHORIZED: 401, BUSY: 503, UNKNOWN_ACTION: 400,
  HOST_ONLY: 403, NOT_YOUR_TURN: 403, INVALID_NAME: 400, INVALID_SETTINGS: 400, INVALID_CHOICE: 400,
};

class HttpError extends Error {
  readonly status: number;
  readonly code: string;
  constructor(status: number, code: string, message: string) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

async function readBody(req: IncomingMessage): Promise<Record<string, unknown>> {
  const chunks: Buffer[] = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > MAX_BODY) throw new HttpError(413, 'TOO_LARGE', 'Requête trop longue.');
    chunks.push(chunk);
  }
  try {
    const body = JSON.parse(Buffer.concat(chunks).toString('utf8'));
    if (body && typeof body === 'object' && !Array.isArray(body)) return body;
  } catch { /* traité juste en dessous */ }
  throw new HttpError(400, 'INVALID_BODY', 'Requête illisible.');
}

/** Derrière un hébergeur, l'adresse du client est la n-ième en partant de la droite. */
function clientAddress(req: IncomingMessage, hops: number): string {
  const chain = String(req.headers['x-forwarded-for'] ?? '').split(',').map((s) => s.trim()).filter(Boolean);
  return (hops > 0 && chain.at(-hops)) || req.socket.remoteAddress || 'unknown';
}

export function createHttpServer(game: GameService, { proxyHops = 0, entriesPerMinute = 40 }: Options = {}): Server {
  const allowEntry = createRateLimit(entriesPerMinute, 60_000);

  async function route(req: IncomingMessage): Promise<[number, unknown]> {
    const path = new URL(req.url ?? '/', 'http://localhost').pathname;
    if (req.method === 'GET' && path === '/health') return [200, { status: 'ok' }];

    const match = path.match(/^\/v1\/rooms(?:\/([A-Za-z]{5})(?:\/(players|actions|players\/me))?)?$/);
    if (!match) throw new HttpError(404, 'NOT_FOUND', 'Adresse inconnue.');
    const code = match[1]?.toUpperCase();
    const target = `${req.method} ${code ? '/:code' : ''}${match[2] ? `/${match[2]}` : ''}`;
    const token = () => req.headers.authorization?.match(/^Bearer (\S+)$/)?.[1] ?? '';
    const guardEntry = () => {
      if (!allowEntry(clientAddress(req, proxyHops))) throw new HttpError(429, 'TOO_MANY_REQUESTS', "Trop d'essais. Attends une minute.");
    };

    switch (target) {
      case 'POST ': {
        guardEntry();
        const body = await readBody(req);
        return [201, await game.create(body.name as string, (body.settings ?? {}) as never)];
      }
      case 'POST /:code/players': {
        guardEntry();
        return [201, await game.join(code!, (await readBody(req)).name as string)];
      }
      case 'GET /:code': return [200, await game.view(code!, token())];
      case 'POST /:code/actions': return [200, await game.act(code!, token(), (await readBody(req)) as unknown as Action)];
      case 'DELETE /:code/players/me': await game.leave(code!, token()); return [204, null];
      default: throw new HttpError(405, 'METHOD_NOT_ALLOWED', 'Méthode non autorisée.');
    }
  }

  return createServer(async (req, res) => {
    let status: number;
    let body: unknown;
    try {
      [status, body] = await route(req);
    } catch (e) {
      if (e instanceof HttpError) [status, body] = [e.status, { error: e.code, message: e.message }];
      else if (e instanceof DomainError || e instanceof ApplicationError) {
        [status, body] = [STATUS[e.code] ?? 409, { error: e.code, message: e.message }];
      } else {
        console.error(JSON.stringify({ level: 'error', method: req.method, error: String(e) }));
        [status, body] = [500, { error: 'INTERNAL', message: 'Le serveur a eu un problème. Réessaie.' }];
      }
    }
    res.writeHead(status, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store', 'x-content-type-options': 'nosniff' });
    res.end(status === 204 ? undefined : JSON.stringify(body));
  });
}
