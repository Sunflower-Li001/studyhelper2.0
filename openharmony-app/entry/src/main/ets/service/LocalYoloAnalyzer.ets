import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import util from '@ohos.util';
import nativeYolo from 'libstudy_yolo.so';
import { AiFocusVerdict } from './VisionVerdictParser';
import { DetectionSignal } from '../model/DetectionSignal';
import { LOCAL_YOLO_MODEL, LOCAL_YOLO_ROTATION, LOCAL_YOLO_MIN_SCORE, LOCAL_YOLO_CLASSES } from './VisionBackendConfig';

interface NativeDetection {
  classId: number;
  score: number;
  box: number[];
}
interface NativeResult {
  backend: string;
  elapsedMs: number;
  detections: NativeDetection[];
}

export class LocalYoloAnalyzer {
  private context: common.UIAbilityContext | null = null;
  private initialization: Promise<void> | null = null;
  private generation: number = 0;

  configure(context: common.UIAbilityContext): void { this.context = context; }

  reset(): void {
    this.generation += 1;
    this.initialization = null;
    nativeYolo.release().catch(() => {});
  }

  private async initialize(generation: number): Promise<void> {
    if (this.context === null) { throw new Error('Local vision context is unavailable'); }
    const model: Uint8Array = await this.context.resourceManager.getRawFileContent(LOCAL_YOLO_MODEL);
    if (generation !== this.generation) { throw new Error('Local model initialization was cancelled'); }
    const buffer: ArrayBuffer = model.buffer.slice(model.byteOffset, model.byteOffset + model.byteLength) as ArrayBuffer;
    await nativeYolo.initialize(buffer, LOCAL_YOLO_CLASSES.length);
  }

  async analyze(jpegBase64: string, observedAt: number): Promise<AiFocusVerdict> {
    const generation: number = this.generation;
    let source: image.ImageSource | null = null;
    let pixels: image.PixelMap | null = null;
    try {
      if (this.initialization === null) { this.initialization = this.initialize(generation); }
      await this.initialization;
      if (generation !== this.generation) { return LocalYoloAnalyzer.unknown(observedAt); }
      const data: Uint8Array = new util.Base64Helper().decodeSync(jpegBase64);
      source = image.createImageSource(data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength) as ArrayBuffer);
      const options: image.DecodingOptions = { desiredPixelFormat: image.PixelMapFormat.RGBA_8888 };
      pixels = await source.createPixelMap(options);
      const info: image.ImageInfo = await pixels.getImageInfo();
      const stride: number = pixels.getBytesNumberPerRow();
      const bytes: number = pixels.getPixelBytesNumber();
      if (info.size.width < 1 || info.size.height < 1 || info.size.width > 4096 || info.size.height > 4096
          || bytes > 64 * 1024 * 1024 || stride < info.size.width * 4 || bytes < stride * info.size.height) {
        throw new Error('Camera frame exceeds local inference bounds');
      }
      const rgba: ArrayBuffer = new ArrayBuffer(bytes);
      await pixels.readPixelsToBuffer(rgba);
      if (generation !== this.generation) { return LocalYoloAnalyzer.unknown(observedAt); }
      const result: string = await nativeYolo.infer(rgba, info.size.width, info.size.height, stride, LOCAL_YOLO_ROTATION);
      if (generation !== this.generation) { return LocalYoloAnalyzer.unknown(observedAt); }
      return LocalYoloAnalyzer.verdict(result, observedAt);
    } catch (error) {
      if (generation === this.generation) { console.warn(`[LocalYOLO] ${String(error)}`); }
      return LocalYoloAnalyzer.unknown(observedAt, '本地模型或推理环境未就绪，待确认');
    } finally {
      try { if (pixels !== null) { await pixels.release(); } } catch (_) {}
      try { if (source !== null) { await source.release(); } } catch (_) {}
    }
  }

  static verdict(raw: string, observedAt: number): AiFocusVerdict {
    try {
      const result: NativeResult = JSON.parse(raw) as NativeResult;
      if (!result || result.backend !== 'rknn' || !Number.isFinite(result.elapsedMs) || result.elapsedMs < 0
          || !Array.isArray(result.detections) || result.detections.length !== 1) { return LocalYoloAnalyzer.unknown(observedAt); }
      const detection: NativeDetection = result.detections[0];
      if (!detection || !Number.isInteger(detection.classId) || detection.classId < 0 || detection.classId >= LOCAL_YOLO_CLASSES.length
          || !Number.isFinite(detection.score) || detection.score < LOCAL_YOLO_MIN_SCORE || detection.score > 1
          || !Array.isArray(detection.box) || detection.box.length !== 4) { return LocalYoloAnalyzer.unknown(observedAt); }
      for (let i: number = 0; i < 4; i++) {
        if (!Number.isFinite(detection.box[i]) || detection.box[i] < 0 || detection.box[i] > 4096) { return LocalYoloAnalyzer.unknown(observedAt); }
      }
      if (detection.box[2] <= detection.box[0] || detection.box[3] <= detection.box[1]) { return LocalYoloAnalyzer.unknown(observedAt); }
      const label: string = LOCAL_YOLO_CLASSES[detection.classId];
      let signal: string = DetectionSignal.UNKNOWN;
      if (label === 'reading' || label === 'writing') { signal = DetectionSignal.NORMAL; }
      else if (label === 'play_phone' || label === 'phone_use' || label === 'turn_around'
          || label === 'turned_away' || label === 'sleep' || label === 'head_on_desk') { signal = DetectionSignal.DISTRACTED; }
      return { signal: signal, confidence: detection.score, reasoning: signal === DetectionSignal.UNKNOWN
        ? '本地模型缺少明确学习证据，待确认' : `本地可见行为线索：${label}`, ts: observedAt };
    } catch (_) { return LocalYoloAnalyzer.unknown(observedAt); }
  }

  private static unknown(observedAt: number, reasoning: string = '本地视觉证据不足，待确认'): AiFocusVerdict {
    return { signal: DetectionSignal.UNKNOWN, confidence: 0, reasoning: reasoning, ts: observedAt };
  }
}
