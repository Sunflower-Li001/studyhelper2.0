import { SessionControlPayload } from './SessionControlPayload';

export interface SessionControlMessage {
  type: string;
  deviceId: string;
  timestamp: number;
  payload: SessionControlPayload;
}
