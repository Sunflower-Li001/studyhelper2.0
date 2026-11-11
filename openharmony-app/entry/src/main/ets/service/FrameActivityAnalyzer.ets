import { DetectionSignal } from '../model/DetectionSignal';

export interface FrameAnalysisResult {
  signal: string;
  message: string;
  faceVisible: boolean;
}

interface BaselineStats {
  mean: number;
  std: number;
}

/**
 * 两阈值帧差分析（抗光照突变 + 自适应阈值）：
 *
 * ① 抗光照突变：摄像头自动曝光/光线整体变化时，整帧亮度会整体漂移，
 *    原始帧差会把这种全局变化误判为"剧烈运动"。现按整帧平均亮度的比例
 *    （k = 当前均值 / 上一帧均值）校正上一帧后再算帧差，
 *    全局亮度变化被滤除，只保留真实运动产生的差异。
 *
 * ② 自适应阈值：固定阈值必然误判个体习惯差异（有人学习时爱动、有人几乎不动）。
 *    现基于"专注状态下"的运动基线（μ = 均值, σ = 标准差）动态计算：
 *      - 运动阈值 moveTh = max(3.0, μ + 1.5σ)：显著超出个人常态 → 分心
 *      - 静止阈值 stillTh = min(1.5, μ + 0.5σ)：明显低于个人常态 → 静止
 *    基线只在 NORMAL（专注）信号下更新，避免分心/离开期间的高运动量把
 *    个人常态基线拉偏。冷启动（基线样本不足）时退回固定阈值 1.5 / 5.0。
 *
 * ③ 计数平滑：暗帧/静止帧/运动帧计数器与四档信号映射保持不变。
 */
export class FrameActivityAnalyzer {
  private prevSamples: number[] = [];
  private prevMean: number = 0;
  private diffHistory: number[] = [];
  private stillFrames: number = 0;
  private moveFrames: number = 0;
  private darkFrames: number = 0;

  // 自适应阈值参数
  private static readonly HISTORY_MAX = 24;        // 运动基线窗口（帧，约 29 秒）
  private static readonly HISTORY_WARMUP = 10;     // 基线样本少于该值用固定阈值兜底
  private static readonly FIXED_STILL_TH = 1.5;    // 固定静止阈值（冷启动兜底）
  private static readonly FIXED_MOVE_TH = 5.0;     // 固定运动阈值（冷启动兜底）
  private static readonly MOVE_Z = 1.5;            // 运动阈值 = μ + 1.5σ
  private static readonly MOVE_FLOOR = 3.0;        // 运动阈值下限（避免基线极低时过灵敏）
  private static readonly STILL_Z = 0.5;           // 静止阈值 = μ + 0.5σ
  private static readonly STILL_CEIL = 1.5;        // 静止阈值上限
  private static readonly DARK_STILL_DIFF = 2.0;   // 暗环境判定"静止"的帧差上限
  private static readonly BASELINE_CAP = 50;       // 基线排除的超大幅运动上限（镜头遮挡/光线剧变等极端帧）

  reset(): void {
    this.prevSamples = [];
    this.prevMean = 0;
    this.diffHistory = [];
    this.stillFrames = 0;
    this.moveFrames = 0;
    this.darkFrames = 0;
  }

  analyzeLuma(buffer: ArrayBuffer, rowStride: number, width: number, height: number): FrameAnalysisResult {
    const data = new Uint8Array(buffer);
    if (data.length === 0 || width <= 0 || height <= 0 || rowStride <= 0) {
      return { signal: DetectionSignal.UNKNOWN, message: 'n/a', faceVisible: false };
    }

    // 采样亮度
    const stepX: number = Math.max(1, Math.floor(width / 10));
    const stepY: number = Math.max(1, Math.floor(height / 10));
    const samples: number[] = [];
    let totalBrightness: number = 0;
    let count: number = 0;

    for (let y = Math.floor(stepY / 2); y < height; y += stepY) {
      for (let x = Math.floor(stepX / 2); x < width; x += stepX) {
        const offset: number = y * rowStride + x;
        if (offset < data.length) {
          const v = data[offset];
          samples.push(v);
          totalBrightness += v;
          count += 1;
        }
      }
    }

    const brightness: number = count > 0 ? totalBrightness / count : 0;
    const isDark: boolean = brightness < 25;

    // 帧差（抗光照突变：按亮度比例归一化，暗环境退回原始帧差避免噪声放大）
    const diff: number = this.calcDiff(samples, brightness, isDark);
    this.prevSamples = samples;
    this.prevMean = brightness;

    // 自适应阈值（基于近期专注状态运动基线）
    const stillTh: number = this.adaptiveStillTh();
    const moveTh: number = this.adaptiveMoveTh();

    // ── 计数器 ──
    if (isDark && diff < FrameActivityAnalyzer.DARK_STILL_DIFF) {
      // 暗 + 静止
      this.darkFrames = Math.min(this.darkFrames + 1, 40);
      this.stillFrames = Math.max(0, this.stillFrames - 1);
      this.moveFrames = Math.max(0, this.moveFrames - 1);
    } else if (diff > moveTh) {
      // 显著超出个人常态的运动
      this.moveFrames = Math.min(this.moveFrames + 1, 20);
      this.stillFrames = Math.max(0, this.stillFrames - 1);
      this.darkFrames = Math.max(0, this.darkFrames - 1);
    } else if (diff < stillTh) {
      // 明显低于个人常态 → 静止
      this.stillFrames = Math.min(this.stillFrames + 1, 20);
      this.moveFrames = Math.max(0, this.moveFrames - 1);
      this.darkFrames = Math.max(0, this.darkFrames - 1);
    } else {
      // 正常活动 → 所有计数器衰减
      this.stillFrames = Math.max(0, this.stillFrames - 2);
      this.moveFrames = Math.max(0, this.moveFrames - 2);
      this.darkFrames = Math.max(0, this.darkFrames - 2);
    }

    // ── 判定（四档：离开/空闲/专注/分心）──
    let signal: string = DetectionSignal.NORMAL;

    if (this.darkFrames >= 10) {
      // 连续暗 → 离开
      signal = DetectionSignal.NO_FACE;
    } else if (this.stillFrames >= 10) {
      // 连续静止足够久 → 空闲
      signal = DetectionSignal.IDLE;
    } else if (this.moveFrames >= 3) {
      // 连续运动 → 分心
      signal = DetectionSignal.DISTRACTED;
    }
    // 其他 → NORMAL = FOCUSED

    // 基线更新：冷启动（样本未满 WARMUP）时任何"有人"帧都积累，尽快建立个人基线，
    // 避免好动用户因固定兜底阈值 5.0 太低而永远判分心、基线永远攒不满的死循环；
    // 基线建立后仅 NORMAL（专注）时计入，避免分心/离开期间的高运动量把个人常态基线拉偏。
    // 任何时期都排除 diff > BASELINE_CAP 的极端帧（镜头遮挡/光线剧变），避免把阈值拉钝。
    const isExtreme: boolean = diff > FrameActivityAnalyzer.BASELINE_CAP;
    if ((signal === DetectionSignal.NORMAL
      || this.diffHistory.length < FrameActivityAnalyzer.HISTORY_WARMUP)
      && !(isDark && diff < FrameActivityAnalyzer.DARK_STILL_DIFF)
      && !isExtreme) {
      this.diffHistory.push(diff);
      if (this.diffHistory.length > FrameActivityAnalyzer.HISTORY_MAX) {
        this.diffHistory.shift();
      }
    }

    // ── 画面中是否有人：暗+静止才判无人（与 NO_FACE 判定同源）──
    const faceVisible: boolean = !(brightness < 8 && diff < 2.0);

    return {
      signal: signal,
      message: `brt:${Math.round(brightness)} diff:${Math.round(diff * 10) / 10} st:${this.stillFrames} mv:${this.moveFrames} dk:${this.darkFrames} mu:${this.baselineMean().toFixed(1)} th:${moveTh.toFixed(1)}`,
      faceVisible: faceVisible,
    };
  }

  /**
   * 抗光照突变的帧差计算：
   *   用当前帧与上一帧的平均亮度比例 k 校正上一帧（模拟自动曝光/光照的整体漂移），
   *   再求平均绝对差。全局亮度变化被 k 抵消，只剩真实运动产生的差异。
   */
  private calcDiff(samples: number[], curMean: number, isDark: boolean): number {
    if (this.prevSamples.length !== samples.length || samples.length === 0) {
      return 0;
    }
    const k: number = (isDark || this.prevMean <= 0 || curMean <= 0) ? 1 : curMean / this.prevMean;
    let total: number = 0;
    for (let i = 0; i < samples.length; i += 1) {
      total += Math.abs(samples[i] - this.prevSamples[i] * k);
    }
    return total / samples.length;
  }

  private baselineMean(): number {
    const n: number = this.diffHistory.length;
    if (n === 0) {
      return 0;
    }
    let sum: number = 0;
    for (let i = 0; i < n; i += 1) {
      sum += this.diffHistory[i];
    }
    return sum / n;
  }

  private baselineStats(): BaselineStats {
    const n: number = this.diffHistory.length;
    if (n === 0) {
      return { mean: 0, std: 0 };
    }
    const mean: number = this.baselineMean();
    let varSum: number = 0;
    for (let i = 0; i < n; i += 1) {
      const d: number = this.diffHistory[i] - mean;
      varSum += d * d;
    }
    const std: number = Math.sqrt(varSum / n);
    return { mean: mean, std: std };
  }

  private adaptiveMoveTh(): number {
    if (this.diffHistory.length < FrameActivityAnalyzer.HISTORY_WARMUP) {
      return FrameActivityAnalyzer.FIXED_MOVE_TH;
    }
    const stats = this.baselineStats();
    return Math.max(FrameActivityAnalyzer.MOVE_FLOOR, stats.mean + FrameActivityAnalyzer.MOVE_Z * stats.std);
  }

  private adaptiveStillTh(): number {
    if (this.diffHistory.length < FrameActivityAnalyzer.HISTORY_WARMUP) {
      return FrameActivityAnalyzer.FIXED_STILL_TH;
    }
    const stats = this.baselineStats();
    return Math.min(FrameActivityAnalyzer.STILL_CEIL, stats.mean + FrameActivityAnalyzer.STILL_Z * stats.std);
  }
}
