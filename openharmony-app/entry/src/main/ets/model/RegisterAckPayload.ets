export interface RegisterAckPayload {
  accepted: boolean;
  pairCode: string;
  serverName: string;
  reason: string;
}
