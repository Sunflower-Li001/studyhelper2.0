export interface AbnormalEventPayload {
  sessionId: string;
  abnormalType: string;
  focusState: string;
  durationSeconds: number;
  reminderCount: number;
}
