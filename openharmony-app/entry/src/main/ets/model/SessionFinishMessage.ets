import { SessionFinishPayload } from './SessionFinishPayload';

export interface SessionFinishMessage {
  type: string;
  deviceId: string;
  timestamp: number;
  payload: SessionFinishPayload;
}
