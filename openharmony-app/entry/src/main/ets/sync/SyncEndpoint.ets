export interface SyncEndpoint {
  start(): void;
  stop(): void;
  send(messageText: string): boolean;
  getStatusText(): string;
}
