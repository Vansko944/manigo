export type ErrorCode =
  | 'INVALID_NAME' | 'NAME_TAKEN' | 'INVALID_SETTINGS' | 'ROOM_FULL' | 'NOT_ENOUGH_PLAYERS'
  | 'ALREADY_STARTED' | 'WRONG_PHASE' | 'HOST_ONLY' | 'NOT_YOUR_TURN' | 'INVALID_CHOICE'
  | 'UNKNOWN_PLAYER';

export class DomainError extends Error {
  readonly code: ErrorCode;
  constructor(code: ErrorCode, message: string) {
    super(message);
    this.code = code;
  }
}
