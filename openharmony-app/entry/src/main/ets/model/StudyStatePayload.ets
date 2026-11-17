export interface StudyStatePayload {
  sessionId: string;
  sequence: number;
  focusState: string;
  remainSeconds: number;
  faceVisible: boolean;
  observing?: boolean;
}
