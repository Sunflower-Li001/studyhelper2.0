import { DetectionSignal } from '../model/DetectionSignal';
import { FocusState } from '../model/FocusState';
import { systemDateTime } from '@kit.BasicServicesKit';

/**
 * 专注状态平滑器（第三层）。
 *
 * 输入为经过验证的视觉行为证据。观察缓冲只维持显示，两端据 observing 标志暂停计分。
 */
export class FocusDetectService {
  private noFaceSeconds: number = 0;
  private distractedSeconds: number = 0;
  private normalSeconds: number = 0;
  private idleSeconds: number = 0;
  private stableState: string = FocusState.IDLE;
  private lastEvidenceId: number = 0;
  private observationStartedAt: number = 0;
  private readonly OBSERVATION_BUFFER_MS: number = 10000;

  reset(): void {
    this.noFaceSeconds = 0;
    this.distractedSeconds = 0;
    this.normalSeconds = 0;
    this.idleSeconds = 0;
    this.stableState = FocusState.IDLE;
    this.lastEvidenceId = 0;
    this.observationStartedAt = 0;
  }

  isObserving(): boolean { return this.observationStartedAt > 0 && this.stableState === FocusState.FOCUSED; }

  nextState(signal: string, evidenceId: number = 0): string {
    if (signal === DetectionSignal.UNKNOWN && evidenceId > 0 && this.stableState === FocusState.FOCUSED) {
      const now: number = systemDateTime.getTime();
      if (this.observationStartedAt === 0) {
        this.observationStartedAt = now;
        console.info('[FocusState] observation buffer started');
      }
      const age: number = now - this.observationStartedAt;
      if (age >= 0 && age < this.OBSERVATION_BUFFER_MS) {
        this.noFaceSeconds = 0; this.distractedSeconds = 0; this.normalSeconds = 0; this.idleSeconds = 0;
        this.lastEvidenceId = evidenceId;
        return this.stableState;
      }
      console.info('[FocusState] observation buffer expired');
    }
    if (signal !== DetectionSignal.NORMAL && signal !== DetectionSignal.NO_FACE
      && signal !== DetectionSignal.DISTRACTED && signal !== DetectionSignal.IDLE) {
      this.reset();
      return this.stableState;
    }
    if (this.observationStartedAt > 0) { console.info('[FocusState] observation buffer ended on fresh evidence'); }
    this.observationStartedAt = 0;
    // 同一张图片的缓存结果不能反复累计为多个独立证据。
    if (evidenceId > 0 && evidenceId === this.lastEvidenceId) {
      return this.stableState;
    }
    this.lastEvidenceId = evidenceId;
    // 将信号分类
    if (signal === DetectionSignal.NO_FACE) {
      this.noFaceSeconds += 1;
      this.distractedSeconds = 0;
      this.normalSeconds = 0;
      this.idleSeconds = 0;
    } else if (signal === DetectionSignal.DISTRACTED) {
      this.distractedSeconds += 1;
      this.noFaceSeconds = 0;
      this.normalSeconds = 0;
      this.idleSeconds = 0;
    } else if (signal === DetectionSignal.IDLE) {
      this.idleSeconds += 1;
      this.noFaceSeconds = 0;
      this.distractedSeconds = 0;
      this.normalSeconds = 0;
    } else {
      this.normalSeconds += 1;
      this.noFaceSeconds = 0;
      this.distractedSeconds = 0;
      this.idleSeconds = 0;
    }

    if (this.noFaceSeconds >= 2) {
      this.stableState = FocusState.AWAY;
    } else if (this.distractedSeconds >= 3) {
      this.stableState = FocusState.DISTRACTED;
    } else if (this.idleSeconds >= 3) {
      this.stableState = FocusState.IDLE;
    } else if (this.normalSeconds >= 1 && this.distractedSeconds === 0 && this.idleSeconds === 0) {
      this.stableState = FocusState.FOCUSED;
    }

    return this.stableState;
  }
}
