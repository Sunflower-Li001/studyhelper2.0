import { ConnectionState } from '../model/ConnectionState';
import { SyncEndpoint } from './SyncEndpoint';

export class SyncServer implements SyncEndpoint {
  private pairCode: string = '';
  private connectionState: string = ConnectionState.WAITING;
  private lastReceivedMessage: string = '';

  configure(pairCode: string): void {
    this.pairCode = pairCode;
  }

  start(): void {
    this.connectionState = ConnectionState.WAITING;
  }

  markConnected(): void {
    this.connectionState = ConnectionState.CONNECTED;
  }

  stop(): void {
    this.connectionState = ConnectionState.DISCONNECTED;
  }

  send(messageText: string): boolean {
    return messageText.length > 0 && this.connectionState === ConnectionState.CONNECTED;
  }

  receive(messageText: string): boolean {
    if (messageText.length === 0) {
      return false;
    }
    this.lastReceivedMessage = messageText;
    return true;
  }

  getStatusText(): string {
    return `${this.connectionState} ${this.pairCode}`;
  }

  getLastReceivedMessage(): string {
    return this.lastReceivedMessage;
  }
}
