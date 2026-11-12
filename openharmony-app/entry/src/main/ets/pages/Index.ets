import router from '@ohos.router';
import { RoleType } from '../model/RoleType';
import { StudyUiTheme as Ui } from '../view/StudyUiTheme';

@Entry
@Component
struct Index {
  private openRole(role: RoleType): void {
    router.pushUrl({ url: role === RoleType.CLIENT ? 'pages/ClientPage' : 'pages/ServerPage' });
  }

  build(): void {
    Stack() {
      Image($r('app.media.zhuyemian')).width('100%').height('100%').objectFit(ImageFit.Cover).opacity(0.12)
      Scroll() {
        Column({ space: 24 }) {
          Row({ space: 14 }) {
            Image($r('app.media.logo')).width(52).height(52).borderRadius(16)
            Column({ space: 5 }) {
              Text('鸿芯智学').fontSize(26).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
              Text('学习森林与环境协同').fontSize(13).fontColor(Ui.ACCENT)
            }.alignItems(HorizontalAlign.Start)
          }.width('100%')
          Column({ space: 12 }) {
            Text('让每一次学习，都留下生长痕迹。').fontSize(30).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
            Text('两块终端分工陪伴：一端观察学习，一端记录成长、调节环境，在休息时走进成果森林。')
              .fontSize(15).fontColor(Ui.MUTED).lineHeight(24)
          }.width('100%').alignItems(HorizontalAlign.Start).padding({ top: 12, bottom: 8 })
          GridRow({ columns: { xs: 1, sm: 1, md: 2, lg: 2 }, gutter: 18 }) {
            GridCol() {
              Column({ space: 16 }) {
                Text('A / LEARNING').fontSize(12).fontColor(Ui.ACCENT).letterSpacing(2)
                Text('学习观察端').fontSize(25).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
                Text('设定当前任务，观察可见行为，及时获得学习提醒。').fontSize(14).fontColor(Ui.MUTED).lineHeight(23)
                Text('任务计时 · 相机观察 · 语音陪伴').fontSize(12).fontColor(Ui.ACCENT)
                Button('进入 A 端').width('100%').height(48).fontColor(Ui.TEXT).backgroundColor(Ui.PRIMARY)
                  .onClick(() => { this.openRole(RoleType.CLIENT); })
              }.alignItems(HorizontalAlign.Start).width('100%').padding(24).borderRadius(22)
                .backgroundColor(Ui.PANEL).border({ width: 1, color: Ui.BORDER })
            }
            GridCol() {
              Column({ space: 16 }) {
                Text('B / COMPANION').fontSize(12).fontColor(Ui.ACCENT).letterSpacing(2)
                Text('森林陪伴端').fontSize(25).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
                Text('接收学习状态，展示成果成长，协同桌面环境与沉浸休息。').fontSize(14).fontColor(Ui.MUTED).lineHeight(23)
                Text('成果森林 · 补光通风 · VR 休息').fontSize(12).fontColor(Ui.ACCENT)
                Button('进入 B 端').width('100%').height(48).fontColor(Ui.TEXT).backgroundColor(Ui.PRIMARY)
                  .onClick(() => { this.openRole(RoleType.SERVER); })
              }.alignItems(HorizontalAlign.Start).width('100%').padding(24).borderRadius(22)
                .backgroundColor(Ui.PANEL).border({ width: 1, color: Ui.BORDER })
            }
          }.width('100%')
          Text('观察学习  →  记录成长  →  改善环境  →  沉浸休息').fontSize(13).fontColor(Ui.MUTED)
            .width('100%').padding({ top: 8, bottom: 24 })
        }.width('100%').constraintSize({ maxWidth: 1080 }).padding(24).alignItems(HorizontalAlign.Start)
      }.width('100%').height('100%').edgeEffect(EdgeEffect.None)
    }.width('100%').height('100%').backgroundColor(Ui.BACKGROUND)
  }
}
