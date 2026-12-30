import type { Settings } from '../../domain/room.ts';
import type { RoomView } from '../../domain/view.ts';

export type Action =
  | { type: 'settings'; settings: Settings }
  | { type: 'start' }
  | { type: 'ready' }
  | { type: 'startSpeech' }
  | { type: 'endSpeech' }
  | { type: 'vote'; position: number }
  | { type: 'accuse'; players: string[] }
  | { type: 'force' }
  | { type: 'next' }
  | { type: 'lobby' }
  | { type: 'kick'; player: string };

export type Seat = { token: string; view: RoomView };

export interface GameService {
  create(name: string, settings: Settings): Promise<Seat>;
  join(code: string, name: string): Promise<Seat>;
  view(code: string, token: string): Promise<RoomView>;
  act(code: string, token: string, action: Action): Promise<RoomView>;
  leave(code: string, token: string): Promise<void>;
}

export class ApplicationError extends Error {
  readonly code: 'ROOM_NOT_FOUND' | 'UNAUTHORIZED' | 'BUSY' | 'UNKNOWN_ACTION';
  constructor(code: ApplicationError['code'], message: string) {
    super(message);
    this.code = code;
  }
}
