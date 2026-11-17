import uart from 'libentry.so';
import util from '@ohos.util';
import { BusinessError, systemDateTime } from '@kit.BasicServicesKit';

@Entry
@Component
struct UartDemo {
  @State private devicePath: string = '/dev/ttyS3';
  @State private baudText: string = '115200';
  @State private sendText: string = 'HELLO';
  @State private opened: boolean = false;
  @State private sending: boolean = false;
  @State private received: string = '';
  @State private logs: string = '';
  @State private status: string = '填写实际串口设备路径，再打开串口';
  private timer: number = -1;
  private generation: number = 0;
  private decoder: util.TextDecoder = new util.TextDecoder('utf-8');

  onPageHide(): void { this.closePort(); }
  aboutToDisappear(): void { this.closePort(); }

  private log(text: string): void {
    this.logs = (systemDateTime.getTime().toString() + ' ' + text + '\n' + this.logs).slice(0, 4000);
  }

  private openPort(): void {
    const baud: number = Number(this.baudText);
    if (!/^\/dev\/[^\s]+$/.test(this.devicePath.trim()) || !Number.isInteger(baud)) {
      this.status = '请填写 /dev/ 开头的设备路径和整数波特率'; return;
    }
    try {
      this.closePort();
      if (typeof uart === 'undefined' || typeof uart.openUart !== 'function') {
        throw new Error('串口原生库未加载，请安装包含本板 CPU 架构的 OpenHarmony 版本');
      }
      this.opened = uart.openUart(this.devicePath.trim(), baud);
      this.decoder = new util.TextDecoder('utf-8');
      this.status = '本机串口已打开，等待接收数据';
      this.log('打开 ' + this.devicePath.trim() + ' / ' + baud + ' / 8N1');
      this.timer = setInterval(() => { this.readPort(); }, 100) as number;
    } catch (error) {
      this.status = (error as BusinessError).message || String(error); this.log(this.status);
    }
  }

  private closePort(): void {
    this.generation += 1;
    if (this.timer >= 0) { clearInterval(this.timer); this.timer = -1; }
    try { uart.closeUart(); } catch (_error) {}
    this.opened = false; this.sending = false;
    this.status = '串口已关闭';
  }

  private readPort(): void {
    if (!this.opened) { return; }
    try {
      const bytes: Uint8Array = uart.readData();
      if (bytes.length === 0) { return; }
      const options: util.DecodeToStringOptions = { stream: true };
      const text: string = this.decoder.decodeToString(bytes, options);
      const hex: string = Array.from(bytes).map((value: number) => value.toString(16).padStart(2, '0')).join(' ');
      this.received = ('收到 ' + bytes.length + ' 字节\n文本：' + text + '\nHEX：' + hex + '\n\n' + this.received).slice(0, 8000);
      this.log('RX ' + bytes.length + ' 字节');
    } catch (error) {
      const message: string = (error as BusinessError).message || String(error);
      this.closePort(); this.status = message; this.log(message);
    }
  }

  private async send(kind: string): Promise<void> {
    if (!this.opened || this.sending) { return; }
    const generation: number = this.generation;
    this.sending = true;
    try {
      let bytes: Uint8Array;
      if (kind === 'hex') {
        const hex: string = this.sendText.replace(/\s/g, '');
        if (hex.length === 0 || hex.length % 2 !== 0 || !/^[0-9a-f]+$/i.test(hex)) { throw new Error('请输入成对的十六进制字符'); }
        bytes = new Uint8Array(hex.length / 2);
        for (let i: number = 0; i < bytes.length; i++) { bytes[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16); }
      } else {
        bytes = new util.TextEncoder().encodeInto(this.sendText + (kind === 'crlf' ? '\r\n' : ''));
      }
      if (bytes.length === 0 || bytes.length > 4096) { throw new Error('每次发送 1 至 4096 字节'); }
      let offset: number = 0;
      const deadline: number = systemDateTime.getTime() + 5000 + Math.ceil(bytes.length / 16) * 40;
      while (offset < bytes.length) {
        if (generation !== this.generation || !this.opened) { return; }
        if (systemDateTime.getTime() > deadline) { throw new Error('写入超时，已写入 ' + offset + ' 字节；请核对接收端'); }
        const chunk: Uint8Array = bytes.subarray(offset, Math.min(offset + 16, bytes.length));
        const written: number = uart.writeData(chunk);
        if (!Number.isInteger(written) || written < 0 || written > chunk.length) { throw new Error('串口返回了无效写入长度'); }
        offset += written;
        if (offset < bytes.length) { await new Promise<void>((resolve) => { setTimeout(resolve, 40); }); }
      }
      this.status = '已写入本机串口 ' + offset + ' 字节'; this.log('TX ' + offset + ' 字节');
    } catch (error) {
      if (generation === this.generation) { this.status = (error as BusinessError).message || String(error); this.log(this.status); }
    } finally {
      if (generation === this.generation) { this.sending = false; }
    }
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        Text('UART 串口测试').fontSize(26).fontWeight(FontWeight.Bold)
        Text('鸿蒙开发板 ↔ 外接星闪模块').fontSize(15).fontColor('#526573')
        TextInput({ text: this.devicePath, placeholder: '实际串口路径，例如 /dev/ttyS3（以板子为准）' })
          .enabled(!this.opened).onChange((value: string) => { this.devicePath = value; })
        TextInput({ text: this.baudText, placeholder: '波特率，与模块一致' })
          .type(InputType.Number).enabled(!this.opened).onChange((value: string) => { this.baudText = value; })
        Button(this.opened ? '关闭串口' : '打开串口')
          .onClick(() => { if (this.opened) { this.closePort(); } else { this.openPort(); } })
        Text(this.status).fontSize(14).width('100%')
        TextInput({ text: this.sendText, placeholder: '文本或十六进制字节' })
          .maxLength(4096).onChange((value: string) => { this.sendText = value; })
        Row({ space: 8 }) {
          Button('发送文本').layoutWeight(1).enabled(this.opened && !this.sending).onClick(() => { this.send('text'); })
          Button('发送 + 换行').layoutWeight(1).enabled(this.opened && !this.sending).onClick(() => { this.send('crlf'); })
          Button('发送 HEX').layoutWeight(1).enabled(this.opened && !this.sending).onClick(() => { this.send('hex'); })
        }.width('100%')
        Text('接收数据').fontSize(18).width('100%')
        Text(this.received || '打开串口后自动接收，显示 UTF-8 文本和原始 HEX').fontSize(13).width('100%')
          .padding(12).backgroundColor('#FFFFFF').copyOption(CopyOptions.LocalDevice)
        Button('清空接收和日志').onClick(() => { this.received = ''; this.logs = ''; })
        Text('运行日志').fontSize(18).width('100%')
        Text(this.logs || '暂无日志').fontSize(12).width('100%').padding(12).backgroundColor('#FFFFFF')
        Text('“串口已打开”表示本机设备可访问；星闪无线连接请结合模块端状态和对端收发确认。')
          .fontSize(12).fontColor('#526573').width('100%')
      }.width('100%').padding(20)
    }.width('100%').height('100%').backgroundColor('#F1F5F8')
  }
}
