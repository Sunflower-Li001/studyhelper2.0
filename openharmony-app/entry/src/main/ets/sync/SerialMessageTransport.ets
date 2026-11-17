import uart from 'libstudy_uart.so';
import util from '@ohos.util';
import buffer from '@ohos.buffer';
import { systemDateTime } from '@kit.BasicServicesKit';
import { BoardLinkConfig } from './BoardLinkSettings';
import { TcpMessageCallback, TcpStatusCallback } from './TcpLanTransport';

export class SerialMessageTransport {
  private opened: boolean = false;
  private generation: number = 0;
  private timer: number = -1;
  private pending: Uint8Array = new Uint8Array(0);
  private queuedBytes: number = 0;
  private tail: Promise<void> = Promise.resolve();
  private onStatus: TcpStatusCallback | null = null;
  // The attached SLE demo drops rapid notifications and replaces non-printable bytes.
  private static readonly CHUNK_BYTES: number = 16;
  private static readonly CHUNK_DELAY_MS: number = 40;
  open(config: BoardLinkConfig, onMessage: TcpMessageCallback, onStatus: TcpStatusCallback): void {
    this.close();
    this.onStatus = onStatus;
    if (typeof uart === 'undefined' || typeof uart.openUart !== 'function') {
      throw new Error('串口原生库未加载，请安装包含本板 CPU 架构的 OpenHarmony 版本');
    }
    if (!uart.openUart(config.device, config.baud)) { throw new Error('串口打开失败'); }
    this.opened = true;
    console.info(`[StudyUART] Opened ${config.device}, ${config.baud}, 8N1; waiting for peer pairing`);
    const generation: number = this.generation;
    onStatus('串口已打开，等待对端配对');
    this.timer = setInterval(() => {
      if (!this.opened || generation !== this.generation) { return; }
      try {
        const bytes: Uint8Array = uart.readData();
        if (bytes.length > 0) {
          console.info(`[StudyUART] RX bytes=${bytes.length}`);
          const incoming: ArrayBuffer = new ArrayBuffer(bytes.length);
          new Uint8Array(incoming).set(bytes);
          const next: Uint8Array = SerialMessageTransport.consumeFrames(this.pending, incoming, (frame: string) => {
            console.info(`[StudyUART] RX JSON chars=${frame.length}`);
            onMessage(frame);
          });
          if (generation === this.generation) { this.pending = next; }
        }
      } catch (error) {
        const callback: TcpStatusCallback | null = this.onStatus;
        this.close(); callback?.('串口读取失败：' + String(error), false);
      }
    }, 50) as number;
  }
  static consumeFrames(pending: Uint8Array, data: ArrayBuffer, callback: TcpMessageCallback): Uint8Array {
    const incoming: Uint8Array = new Uint8Array(data);
    if (pending.length + incoming.length > 131072) { return new Uint8Array(0); }
    const merged: Uint8Array = new Uint8Array(pending.length + incoming.length);
    merged.set(pending); merged.set(incoming, pending.length);
    let start: number = -1;
    let depth: number = 0;
    let quoted: boolean = false;
    let escaped: boolean = false;
    for (let i: number = 0; i < merged.length; i++) {
      const byte: number = merged[i];
      if (start < 0) {
        if (byte === 123) { start = i; depth = 1; quoted = false; escaped = false; }
        continue;
      }
      if (i - start >= 65536) { start = -1; depth = 0; continue; }
      if (quoted) {
        if (escaped) { escaped = false; }
        else if (byte === 92) { escaped = true; }
        else if (byte === 34) { quoted = false; }
      } else if (byte === 34) { quoted = true; }
      else if (byte === 123) { depth += 1; }
      else if (byte === 125) {
        depth -= 1;
        if (depth === 0) {
          const frame: string = buffer.from(merged.slice(start, i + 1)).toString('utf-8');
          let valid: boolean = false;
          try { JSON.parse(frame); valid = true; } catch (_error) {}
          if (!valid) { console.warn(`[StudyUART] Invalid JSON chars=${frame.length}`); }
          start = -1;
          if (valid) { try { callback(frame); } catch (_error) { console.warn('[StudyUART] ignored invalid message'); } }
        }
      }
    }
    return start >= 0 ? merged.slice(start) : new Uint8Array(0);
  }
  send(message: string): Promise<boolean> {
    const ascii: string = message.replace(/[^\x20-\x7e]/g,
        (character: string): string => '\\u' + character.charCodeAt(0).toString(16).padStart(4, '0'));
    const bytes: Uint8Array = new util.TextEncoder().encodeInto(ascii + '\n');
    if (!this.opened || message.length === 0 || message.includes('\n') || bytes.length > 65536 || this.queuedBytes + bytes.length > 131072) {
      return Promise.resolve(false);
    }
    const generation: number = this.generation;
    this.queuedBytes += bytes.length;
    const job: Promise<boolean> = this.tail.then(async (): Promise<boolean> => {
      let offset: number = 0;
      const deadline: number = systemDateTime.getTime() + 5000
          + Math.ceil(bytes.length / SerialMessageTransport.CHUNK_BYTES) * SerialMessageTransport.CHUNK_DELAY_MS;
      try {
        while (offset < bytes.length) {
          if (!this.opened || generation !== this.generation) { return false; }
          if (systemDateTime.getTime() > deadline) { throw new Error('串口写入超时'); }
          const chunk: Uint8Array = bytes.subarray(offset, Math.min(offset + SerialMessageTransport.CHUNK_BYTES, bytes.length));
          const written: number = uart.writeData(chunk);
          if (!Number.isInteger(written) || written < 0 || written > chunk.length) { throw new Error('串口返回了无效写入长度'); }
          offset += written;
          if (offset < bytes.length) {
            await new Promise<void>((resolve) => { setTimeout(resolve, SerialMessageTransport.CHUNK_DELAY_MS); });
          }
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
