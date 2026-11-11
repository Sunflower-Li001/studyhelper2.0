import { AbnormalEventPayload } from './AbnormalEventPayload';

export interface AbnormalEventMessage {
  type: string;
  deviceId: string;
  timestamp: number;
  payload: AbnormalEventPayload;
}
