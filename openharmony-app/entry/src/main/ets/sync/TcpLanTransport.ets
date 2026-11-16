import socket from '@ohos.net.socket';
import buffer from '@ohos.buffer';

export type TcpMessageCallback = (messageText: string) => void;
export type TcpStatusCallback = (statusText: string, connected?: boolean) => void;

export class TcpLanTransport {
  private static sharedServer: socket.TCPSocketServer | null = null;
  private static sharedListeningPort: number = 0;
  private clientSocket: socket.TCPSocket | null = null;
  private serverSocket: socket.TCPSocketServer | null = null;
  private serverConnection: socket.TCPSocketConnection | null = null;
  private clientInboundBuffer: Uint8Array = new Uint8Array(0);
  private serverInboundBuffer: Uint8Array = new Uint8Array(0);
  private onClientMessage: TcpMessageCallback | null = null;
  private onClientStatus: TcpStatusCallback | null = null;
  private onServerMessage: TcpMessageCallback | null = null;
  private onServerStatus: TcpStatusCallback | null = null;

  async connectClient(address: string, port: number, onMessage: TcpMessageCallback,
    onStatus: TcpStatusCallback): Promise<void> {
    await this.stopClient();
    this.onClientMessage = onMessage;
    this.onClientStatus = onStatus;
    this.clientInboundBuffer = new Uint8Array(0);
    const tcpSocket: socket.TCPSocket = socket.constructTCPSocketInstance();
    this.clientSocket = tcpSocket;
    tcpSocket.on('connect', () => {
      if (this.clientSocket === tcpSocket) { this.emitClientStatus('client socket connected', true); }
    });
    tcpSocket.on('close', () => {
      if (this.clientSocket === tcpSocket) { this.clientSocket = null; this.emitClientStatus('client socket closed', false); }
    });
    tcpSocket.on('error', (error: Error) => {
      if (this.clientSocket === tcpSocket) { this.emitClientStatus(`client socket error: ${error.message}`, false); }
    });
    tcpSocket.on('message', (info: socket.SocketMessageInfo) => {
      if (this.clientSocket === tcpSocket) {
        this.clientInboundBuffer = this.consumeFrames(this.clientInboundBuffer, info.message, this.onClientMessage);
      }
    });
    await tcpSocket.connect({
      address: {
        address: address,
        port: port,
        family: 1
      },
      timeout: 5000
    });
  }

  async listenServer(port: number, onMessage: TcpMessageCallback, onStatus: TcpStatusCallback): Promise<void> {
    if (TcpLanTransport.sharedListeningPort !== 0 && TcpLanTransport.sharedListeningPort !== port) {
      throw new Error('请重启应用后修改监听端口');
    }
    await this.stopServer();
    this.onServerMessage = onMessage;
    this.onServerStatus = onStatus;
    this.serverInboundBuffer = new Uint8Array(0);
    const tcpServer: socket.TCPSocketServer = TcpLanTransport.sharedServer ?? socket.constructTCPSocketServerInstance();
    TcpLanTransport.sharedServer = tcpServer;
    this.serverSocket = tcpServer;
    tcpServer.on('connect', (connection: socket.TCPSocketConnection) => {
      if (this.serverConnection !== null) { connection.close().catch(() => {}); return; }
      this.serverConnection = connection;
      this.serverInboundBuffer = new Uint8Array(0);
      this.emitServerStatus('连接成功', true);
      connection.on('close', () => {
        if (this.serverConnection === connection) {
          this.serverConnection = null;
          this.serverInboundBuffer = new Uint8Array(0);
          this.emitServerStatus('client socket closed', false);
        }
      });
      connection.on('error', (error: Error) => {
        if (this.serverConnection === connection) {
          this.serverConnection = null;
          connection.close().catch(() => {});
          this.emitServerStatus(`server connection error: ${error.message}`, false);
        }
      });
      connection.on('message', (info: socket.SocketMessageInfo) => {
        if (this.serverConnection === connection) {
          this.serverInboundBuffer = this.consumeFrames(this.serverInboundBuffer, info.message, this.onServerMessage);
        }
      });
    });
    tcpServer.on('error', (error: Error) => {
      this.emitServerStatus(`server socket error: ${error.message}`, false);
    });
    // 此 SDK 的 TCPSocketServer 没有 close；重复启动时复用现有监听。
    if (TcpLanTransport.sharedListeningPort === 0) {
      await tcpServer.listen({
      address: '0.0.0.0',
      port: port,
      family: 1
      });
      TcpLanTransport.sharedListeningPort = port;
    }
    this.emitServerStatus(`listening on 0.0.0.0:${port}`);
  }

  async sendFromClient(messageText: string): Promise<boolean> {
    if (this.clientSocket === null || messageText.length === 0) {
      return false;
    }
    await this.clientSocket.send({
      data: this.toFrame(messageText),
      encoding: 'utf-8'
    });
    return true;
  }

  async sendFromServer(messageText: string): Promise<boolean> {
    if (this.serverConnection === null || messageText.length === 0) {
      return false;
    }
    await this.serverConnection.send({
      data: this.toFrame(messageText),
      encoding: 'utf-8'
    });
    return true;
  }

  async stopClient(): Promise<void> {
    if (this.clientSocket !== null) {
      try {
        this.clientSocket.off('message');
        this.clientSocket.off('connect');
        this.clientSocket.off('close');
        this.clientSocket.off('error');
        await this.clientSocket.close();
      } catch (error) {
        this.emitClientStatus(`client stop ignored: ${(error as Error).message}`);
      }
      this.clientSocket = null;
    }
  }

  async stopServer(): Promise<void> {
    if (this.serverConnection !== null) {
      try {
        this.serverConnection.off('message');
        this.serverConnection.off('close');
        this.serverConnection.off('error');
        await this.serverConnection.close();
      } catch (error) {
        this.emitServerStatus(`connection stop ignored: ${(error as Error).message}`);
      }
      this.serverConnection = null;
    }
    if (this.serverSocket !== null) {
      try {
        this.serverSocket.off('connect');
        this.serverSocket.off('error');
      } catch (error) {
        this.emitServerStatus(`server listener stop ignored: ${(error as Error).message}`);
      }
      // 保留监听实例，下一次启动复用；离开页面时已取消所有回调。
    }
  }

  private toFrame(messageText: string): string {
    return `${messageText}\n`;
  }

  private consumeFrames(pending: Uint8Array, data: ArrayBuffer, callback: TcpMessageCallback | null): Uint8Array {
    return TcpLanTransport.consumeLineFrames(pending, data, callback);
  }

  static consumeLineFrames(pending: Uint8Array, data: ArrayBuffer, callback: TcpMessageCallback | null): Uint8Array {
    const incoming: Uint8Array = new Uint8Array(data);
    if (pending.length + incoming.length > 262144) { return new Uint8Array(0); }
    const merged: Uint8Array = new Uint8Array(pending.length + incoming.length);
    merged.set(pending);
    merged.set(incoming, pending.length);
    let start: number = 0;
    for (let i = 0; i < merged.length; i++) {
      if (merged[i] !== 10) { continue; }
      if (callback !== null && i - start <= 65536) {
        const frame: string = buffer.from(merged.slice(start, i)).toString('utf-8').trim();
        if (frame.length > 0) {
          try { callback(frame); } catch (_error) { console.warn('[StudySync] ignored invalid frame'); }
        }
      }
      start = i + 1;
    }
    return merged.length - start <= 65536 ? merged.slice(start) : new Uint8Array(0);
  }

  private emitClientStatus(statusText: string, connected?: boolean): void {
    if (this.onClientStatus !== null) {
      this.onClientStatus(statusText, connected);
    }
  }

  private emitServerStatus(statusText: string, connected?: boolean): void {
    if (this.onServerStatus !== null) {
      this.onServerStatus(statusText, connected);
    }
  }
}
