import { TcpLanTransport, TcpMessageCallback, TcpStatusCallback } from './TcpLanTransport';
import { BoardLinkSettings } from './BoardLinkSettings';
import { SerialMessageTransport } from './SerialMessageTransport';

export class BoardTransport {
  private tcp: TcpLanTransport = new TcpLanTransport();
  private serial: SerialMessageTransport | null = null;
  private generation: number = 0;
  private async open(role: string, address: string, port: number, onMessage: TcpMessageCallback, onStatus: TcpStatusCallback): Promise<void> {
    const generation: number = ++this.generation;
    const status: TcpStatusCallback = (text: string, connected?: boolean) => {
      if (generation === this.generation) { BoardLinkSettings.setStatus(role, text); onStatus(text, connected); }
    };
    this.serial?.close(); this.serial = null;
    await this.tcp.stopClient(); await this.tcp.stopServer();
    if (generation !== this.generation) { throw new Error('连接操作已取消'); }
    const config = BoardLinkSettings.get(role);
    const receive: TcpMessageCallback = (message: string) => { if (generation === this.generation) { onMessage(message); } };
    try {
      if (config.mode === 'uart') {
        this.serial = new SerialMessageTransport();
        this.serial.open(config, receive, status);
      } else if (role === 'client') {
        await this.tcp.connectClient(address, port, receive, status);
      } else {
        await this.tcp.listenServer(port, receive, status);
      }
    } catch (error) {
      status('连接失败：' + String(error), false); throw new Error(String(error));
    }
  }
  connectClient(address: string, port: number, onMessage: TcpMessageCallback, onStatus: TcpStatusCallback): Promise<void> {
    return this.open('client', address, port, onMessage, onStatus);
  }
  listenServer(port: number, onMessage: TcpMessageCallback, onStatus: TcpStatusCallback): Promise<void> {
    return this.open('server', '', port, onMessage, onStatus);
  }
  sendFromClient(message: string): Promise<boolean> { return this.serial ? this.serial.send(message) : this.tcp.sendFromClient(message); }
  sendFromServer(message: string): Promise<boolean> { return this.serial ? this.serial.send(message) : this.tcp.sendFromServer(message); }
  async stopClient(): Promise<void> { this.generation += 1; this.serial?.close(); this.serial = null; await this.tcp.stopClient(); }
  async stopServer(): Promise<void> { this.generation += 1; this.serial?.close(); this.serial = null; await this.tcp.stopServer(); }
}
