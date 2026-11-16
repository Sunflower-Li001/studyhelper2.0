import router from '@ohos.router';
import { BoardLinkSettings, BoardLinkConfig } from '../sync/BoardLinkSettings';

interface SerialPageParams { pairCode: string; }

@Component
export struct SerialConnectionForm {
  role: string = 'client';
  @State private device: string = '';
  @State private baud: string = '115200';
  @State private pairCode: string = '4286';
  @State private status: string = '';
  @State private errorText: string = '';
  private timer: number = -1;
  aboutToAppear(): void {
    const config: BoardLinkConfig = BoardLinkSettings.get(this.role);
    this.device = config.device; this.baud = String(config.baud);
    const params: SerialPageParams = router.getParams() as SerialPageParams;
    this.pairCode = params?.pairCode || config.pairCode;
    this.status = BoardLinkSettings.status(this.role);
    this.timer = setInterval(() => { this.status = BoardLinkSettings.status(this.role); }, 500) as number;
  }
  aboutToDisappear(): void { if (this.timer >= 0) { clearInterval(this.timer); this.timer = -1; } }
  private apply(mode: string, enabled: boolean): void {
    try {
      BoardLinkSettings.save(this.role, mode, this.device.trim(), Number(this.baud), this.pairCode.trim(), enabled);
      router.back();
    } catch (error) { this.errorText = String(error); }
  }
  build() {
    Scroll() {
      Column({ space: 18 }) {
        Row() {
          Button('返回').onClick(() => { router.back(); })
          Blank()
          Text(this.role === 'client' ? 'A 客户端 · 串口连接' : 'B 服务端 · 串口连接').fontSize(22).fontWeight(FontWeight.Bold)
        }.width('100%')
        Text('鸿蒙板串口 ↔ 星闪模块 ↔ 星闪模块 ↔ 对端鸿蒙板').fontSize(14).width('100%')
        Text('连接状态：' + this.status).fontSize(16).width('100%').padding(16).backgroundColor('#E3EFE8').borderRadius(10)
        Text('本板串口设备').width('100%')
        TextInput({ text: this.device, placeholder: '填写实际设备路径，例如 /dev/ttyS3' })
          .onChange((value: string) => { this.device = value; })
        Text('波特率（应与本板外接模块一致）').width('100%')
        TextInput({ text: this.baud }).type(InputType.Number).onChange((value: string) => { this.baud = value; })
        Text('A/B 配对码（两端填写相同四位数字）').width('100%')
        TextInput({ text: this.pairCode }).type(InputType.Number).maxLength(4).onChange((value: string) => { this.pairCode = value; })
        Text(this.errorText).fontColor('#B42318').fontSize(14).width('100%')
        Button(this.role === 'client' ? '保存并连接 B 板' : '保存并等待 A 板').width('100%')
          .onClick(() => { this.apply('uart', true); })
        Button('断开串口并返回').width('100%').onClick(() => { this.apply('uart', false); })
        Button('切回 Wi-Fi 连接').width('100%').onClick(() => { this.apply('tcp', false); })
        Text('保存后返回主页面执行连接。串口打开后仍需收到对端配对消息，才显示 A/B 已连接。设置保留到本次应用退出。')
          .fontSize(13).fontColor('#526573').width('100%')
        Text('本页面负责学习任务和状态通信；星闪模块的无线配对与透传固件需先配置完成。')
          .fontSize(13).fontColor('#526573').width('100%')
      }.width('100%').padding(24)
    }.width('100%').height('100%').backgroundColor('#F3F7F4')
  }
}
