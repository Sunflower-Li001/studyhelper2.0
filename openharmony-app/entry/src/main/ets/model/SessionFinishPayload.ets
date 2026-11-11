export interface SessionFinishPayload {
  sessionId: string;
  taskName: string;
  focusedSeconds: number;
  distractedSeconds: number;
  awaySeconds: number;
  unconfirmedSeconds?: number;
  focusRate: number;
  rewardLevel: string;
}
