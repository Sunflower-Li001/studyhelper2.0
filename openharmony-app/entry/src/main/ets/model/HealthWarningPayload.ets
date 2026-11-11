export interface HealthWarningPayload {
  sessionId: string;
  healthScore: number;
  growthScore: number;
  treeStage: string;
  treeMood: string;
  message: string;
}
