import { StudyUiTheme as Ui } from './StudyUiTheme';

@Component
export struct BoardMetric {
  @Prop label: string = '';
  @Prop value: string = '—';
  @Prop note: string = '';

  build() {
    Column({ space: 6 }) {
      Text(this.label).fontSize(12).fontColor(Ui.MUTED)
      Text(this.value).fontSize(26).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
        .maxLines(1).minFontSize(16).maxFontSize(26).heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
      if (this.note.length > 0) { Text(this.note).fontSize(11).fontColor(Ui.MUTED).maxLines(2) }
    }.alignItems(HorizontalAlign.Start).width('100%').padding(14)
      .backgroundColor(Ui.TILE).borderRadius(14)
  }
}
