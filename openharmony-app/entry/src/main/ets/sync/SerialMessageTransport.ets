import uart from 'libstudy_uart.so';
import util from '@ohos.util';
import { systemDateTime } from '@kit.BasicServicesKit';
import { BoardLinkConfig } from './BoardLinkSettings';
import { TcpLanTransport, TcpMessageCallback, TcpStatusCallback } from './TcpLanTransport';

export class SerialMessageTransport {
  private opened: boolean = false;
  private generation: number = 0;
  private timer: number = -1;
  private pending: Uint8Array = new Uint8Array(0);
  private queuedBytes: number = 0;
  private tail: Promise<void> = Promise.resolve();
  private onStatus: TcpStatusCallback | null = null;
  open(config: BoardLinkConfig, onMessage: TcpMessageCallback, onStatus: TcpStatusCallback): void {
    this.close();
    this.onStatus = onStatus;
    if (!uart.openUart(config.device, config.baud)) { throw new Error('串口打开失败'); }
    this.opened = true;
    const generation: number = this.generation;
    onStatus('串口已打开，等待对端配对');
    this.timer = setInterval(() => {
      if (!this.opened || generation !== this.generation) { return; }
      try {
        const bytes: Uint8Array = uart.readData();
        if (bytes.length > 0) {
          const incoming: ArrayBuffer = new ArrayBuffer(bytes.length);
          new Uint8Array(incoming).set(bytes);
          const next: Uint8Array = TcpLanTransport.consumeLineFrames(this.pending, incoming, onMessage);
          if (generation === this.generation) { this.pending = next; }
        }
      } catch (error) {
        const callback: TcpStatusCallback | null = this.onStatus;
        this.close(); callback?.('串口读取失败：' + String(error), false);
      }
    }, 50) as number;
  }
  send(message: string): Promise<boolean> {
    const bytes: Uint8Array = new util.TextEncoder().encodeInto(message + '\n');
    if (!this.opened || message.length === 0 || message.includes('\n') || bytes.length > 65536 || this.queuedBytes + bytes.length > 131072) {
      return Promise.resolve(false);
    }
    const generation: number = this.generation;
    this.queuedBytes += bytes.length;
    const job: Promise<boolean> = this.tail.then(async (): Promise<boolean> => {
      let offset: number = 0;
      const deadline: number = systemDateTime.getTime() + 15000;
      try {
        while (offset < bytes.length) {
          if (!this.opened || generation !== this.generation) { return false; }
          if (systemDateTime.getTime() > deadline) { throw new Error('串口写入超时'); }
          const chunk: Uint8Array = bytes.subarray(offset, Math.min(offset + 256, bytes.length));
          const written: number = uart.writeData(chunk);
          if (!Number.isInteger(written) || written < 0 || written > chunk.length) { throw new Error('串口返回了无效写入长度'); }
          offset += written;
          if (offset < bytes.length) { await new Promise<void>((resolve) => { setTimeout(resolve, 20); }); }
        }
        return true;
      } catch (error) {
        if (generation === this.generation) {
          const callback: TcpStatusCallback | null = this.onStatus;
          this.close(); callback?.('串口发送失败：' + String(error), false);
        }
        return false;
      } finally {
        if (generation === this.generation) { this.queuedBytes -= bytes.length; }
      }
    });
    this.tail = job.then(() => {}, () => {});
    return job;
  }
  close(): void {
    this.generation += 1;
    if (this.timer >= 0) { clearInterval(this.timer); this.timer = -1; }
    if (this.opened) { try { uart.closeUart(); } catch (_error) {} }
    this.opened = false; this.pending = new Uint8Array(0); this.queuedBytes = 0;
    this.tail = Promise.resolve(); this.onStatus = null;
  }
}
