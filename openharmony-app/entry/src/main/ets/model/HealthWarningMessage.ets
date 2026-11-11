import { HealthWarningPayload } from './HealthWarningPayload';

export interface HealthWarningMessage {
  type: string;
  deviceId: string;
  timestamp: number;
  payload: HealthWarningPayload;
}
