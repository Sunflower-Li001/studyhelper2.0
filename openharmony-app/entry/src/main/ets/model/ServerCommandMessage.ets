import { ServerCommandPayload } from './ServerCommandPayload';

export interface ServerCommandMessage {
  type: string;
  deviceId: string;
  timestamp: number;
  payload: ServerCommandPayload;
}
