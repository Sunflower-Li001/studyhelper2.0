import { ConnectionState } from '../model/ConnectionState';
import { SyncEndpoint } from './SyncEndpoint';

export class SyncClient implements SyncEndpoint {
  private serverAddress: string = '';
  private pairCode: string = '';
  private connectionState: string = ConnectionState.DISCONNECTED;
  private lastSentMessage: string = '';

  configure(serverAddress: string, pairCode: string): void {
    this.serverAddress = serverAddress;
    this.pairCode = pairCode;
  }

  start(): void {
    this.connectionState = ConnectionState.CONNECTING;
  }

  markConnected(): void {
    this.connectionState = ConnectionState.CONNECTED;
  }

  stop(): void {
    this.connectionState = ConnectionState.DISCONNECTED;
  }

  send(messageText: string): boolean {
    if (messageText.length === 0) {
      return false;
    }
    this.lastSentMessage = messageText;
    return this.connectionState === ConnectionState.CONNECTED || this.connectionState === ConnectionState.CONNECTING;
  }

  getStatusText(): string {
    return `${this.connectionState} ${this.serverAddress} ${this.pairCode}`;
  }

  getLastSentMessage(): string {
    return this.lastSentMessage;
  }
}
