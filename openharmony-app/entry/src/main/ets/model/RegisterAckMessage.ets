import { RegisterAckPayload } from './RegisterAckPayload';

export interface RegisterAckMessage {
  type: string;
  deviceId: string;
  timestamp: number;
  payload: RegisterAckPayload;
}
