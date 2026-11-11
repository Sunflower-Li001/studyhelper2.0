import { RegisterPayload } from './RegisterPayload';

export interface RegisterMessage {
  type: string;
  deviceId: string;
  timestamp: number;
  payload: RegisterPayload;
}
