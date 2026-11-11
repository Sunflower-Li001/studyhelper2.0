import { HeartbeatPayload } from './HeartbeatPayload';

export interface HeartbeatMessage {
  type: string;
  deviceId: string;
  timestamp: number;
  payload: HeartbeatPayload;
}
