export interface TreeRecord {
  taskName: string;
  focusedSeconds: number;
  distractedSeconds: number;
  awaySeconds: number;
  unconfirmedSeconds?: number;
  focusRate: number;
  rewardLevel: string;
  createdAt: number;
}
