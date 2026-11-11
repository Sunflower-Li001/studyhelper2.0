import { FocusState } from '../model/FocusState';

export class AttentionReminderService {
  private abnormalSeconds: number = 0;
  private cooldownSeconds: number = 0;
  private lastState: string = FocusState.IDLE;

  reset(): void {
    this.abnormalSeconds = 0;
    this.cooldownSeconds = 0;
    this.lastState = FocusState.IDLE;
  }

  nextReminder(focusState: string): string {
    if (this.cooldownSeconds > 0) {
      this.cooldownSeconds -= 1;
    }

    if (focusState !== this.lastState) {
      this.abnormalSeconds = 0;
      this.lastState = focusState;
    }

    if (focusState === FocusState.DISTRACTED || focusState === FocusState.AWAY) {
      this.abnormalSeconds += 1;
    } else {
      this.abnormalSeconds = 0;
      return '';
    }

    if (this.cooldownSeconds > 0) {
      return '';
    }

    if (focusState === FocusState.AWAY && this.abnormalSeconds >= 2) {
      this.cooldownSeconds = 10;
      return '请回到摄像头画面！';
    }

    if (focusState === FocusState.DISTRACTED && this.abnormalSeconds >= 3) {
      this.cooldownSeconds = 10;
      return '请集中注意力！';
    }

    return '';
  }
}
