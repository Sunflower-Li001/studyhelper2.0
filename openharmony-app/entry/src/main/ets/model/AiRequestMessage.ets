import { AiRequestPayload } from './AiRequestPayload';

export interface AiRequestMessage {
  type: string;
  deviceId: string;
  timestamp: number;
  payload: AiRequestPayload;
}
