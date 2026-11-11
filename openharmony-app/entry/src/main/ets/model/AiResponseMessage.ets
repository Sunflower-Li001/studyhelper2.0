import { AiResponsePayload } from './AiResponsePayload';

export interface AiResponseMessage {
  type: string;
  deviceId: string;
  timestamp: number;
  payload: AiResponsePayload;
}
