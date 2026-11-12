import router from '@ohos.router';
import { StudyUiTheme as Ui } from './StudyUiTheme';

@Component
export struct BoardHeader {
  @Prop role: string = 'A';
  @Prop title: string = '';
  @Prop subtitle: string = '';

  build() {
    Row({ space: 14 }) {
      Button('‹').width(44).height(44).fontSize(28)
        .fontColor(Ui.TEXT).backgroundColor(Ui.TILE).borderRadius(14)
        .accessibilityText('返回角色选择').onClick(() => { router.back(); })
      Column({ space: 5 }) {
        Text('鸿芯智学 / ' + this.role + ' 端').fontSize(12).fontColor(Ui.ACCENT)
        Text(this.title).fontSize(24).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
        Text(this.subtitle).fontSize(12).fontColor(Ui.MUTED).maxLines(2)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
    }.width('100%').padding({ top: 8, bottom: 12 })
  }
}
