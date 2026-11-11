import { StudyStatePayload } from './StudyStatePayload';

export interface StudyStateMessage {
  type: string;
  deviceId: string;
  timestamp: number;
  payload: StudyStatePayload;
}
