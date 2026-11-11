import { SessionStartPayload } from './SessionStartPayload';

export interface SessionStartMessage {
  type: string;
  deviceId: string;
  timestamp: number;
  payload: SessionStartPayload;
}
