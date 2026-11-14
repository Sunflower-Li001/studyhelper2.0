import { camera } from '@kit.CameraKit';
import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import util from '@ohos.util';
import { DetectionSignal } from '../model/DetectionSignal';
import { FrameActivityAnalyzer } from './FrameActivityAnalyzer';
import { AiFocusAnalyzer } from './AiFocusAnalyzer';

export interface FaceInfo {
  visible: boolean;
  cx: number;
  cy: number;
  areaRatio: number;
  offset: number;
}

export interface CameraDetectionResult {
  signal: string;
  evidenceId: number;
  message: string;
  faceInfo: FaceInfo;
  aiSignal?: string;
  aiConfidence?: number;
  aiReasoning?: string;
}

export class CameraPreviewService {
  private cameraInput: camera.CameraInput | null = null;
  private previewOutput: camera.PreviewOutput | null = null;
  private photoOutput: camera.PhotoOutput | null = null;
  private captureSession: camera.CaptureSession | null = null;
  private detectionCallback: ((result: CameraDetectionResult) => void) | null = null;
  private lastFaceVisible: boolean = false;
  private frameAnalyzer: FrameActivityAnalyzer = new FrameActivityAnalyzer();
  private aiAnalyzer: AiFocusAnalyzer = new AiFocusAnalyzer();
  private photoTimerId: number = -1;
  private generation: number = 0;
  private lifecycle: Promise<void> = Promise.resolve();

  /**
   * 保留旧协议字段；当前没有独立人脸检测器，不推断人脸存在。
   */
  getLastFaceVisible(): boolean {
    return this.lastFaceVisible;
  }

  startPreview(context: common.UIAbilityContext, surfaceId: string,
    detectionCallback?: ((result: CameraDetectionResult) => void) | null): Promise<string> {
    const generation: number = ++this.generation;
    const operation: Promise<string> = this.lifecycle.then(async () => {
      if (generation !== this.generation) { return 'cancelled'; }
      try {
        const status: string = await this.startPreviewInner(context, surfaceId, detectionCallback, generation);
        if (generation !== this.generation || !status.includes('started')) {
          await this.stopPreviewInner();
          return generation !== this.generation ? 'cancelled' : status;
        }
        return status;
      } catch (error) {
        await this.stopPreviewInner();
        throw new Error(String(error));
      }
    });
    this.lifecycle = operation.then(() => {}, () => {});
    return operation;
  }

  private async startPreviewInner(context: common.UIAbilityContext, surfaceId: string,
    detectionCallback: ((result: CameraDetectionResult) => void) | null | undefined, generation: number): Promise<string> {
    if (surfaceId.length === 0) {
      return 'surface not ready';
    }

    await this.stopPreviewInner();
    if (generation !== this.generation) { return 'cancelled'; }
    this.detectionCallback = detectionCallback ?? null;
    this.frameAnalyzer.reset();
    this.aiAnalyzer.reset();
    this.aiAnalyzer.configure(context);

    let cameraManager: camera.CameraManager;
    let cameras: camera.CameraDevice[];
    try {
      cameraManager = camera.getCameraManager(context);
      cameras = cameraManager.getSupportedCameras();
    } catch (error) {
      return 'cam mgr fail';
    }
    if (cameras.length === 0) {
      return 'no cam';
    }

    const camDevice: camera.CameraDevice = this.pickFrontCam(cameras);
    const cap: camera.CameraOutputCapability = cameraManager.getSupportedOutputCapability(camDevice);
    if (cap.previewProfiles.length === 0) {
      return 'no preview';
    }
    const profile: camera.Profile = this.pickProfile(cap.previewProfiles);

    let camInput: camera.CameraInput;
    let preOut: camera.PreviewOutput;
    try {
      camInput = cameraManager.createCameraInput(camDevice);
      this.cameraInput = camInput;
      preOut = cameraManager.createPreviewOutput(profile, surfaceId);
      this.previewOutput = preOut;
    } catch (error) {
      return 'create fail';
    }

    try {
      await camInput.open();
      if (generation !== this.generation) { return 'cancelled'; }
    } catch (error) {
      return 'open fail';
    }

    let photoOut: camera.PhotoOutput | null = null;
    try {
      const p = this.pickPhotoProfile(cap.photoProfiles);
      photoOut = cameraManager.createPhotoOutput(p);
      this.photoOutput = photoOut;
      console.info(`[FocusCam] photo output created, fmt=${p.format} size=${p.size.width}x${p.size.height}`);
      photoOut.on('photoAvailable', (_err, photo) => {
        console.info('[FocusCam] photoAvailable fired');
        this.analyze(photo.main, (succeeded: boolean) => {
          console.info(`[FocusCam] analyze done ok=${succeeded}`);
          try { photo.release(); } catch (_e) {}
        }, generation);
      });
    } catch (error) {
      console.info(`[FocusCam] photo output FAILED: ${String(error)}`);
      if (photoOut !== null) { try { await photoOut.release(); } catch (_error) {} }
      this.photoOutput = null;
      photoOut = null;
    }

    let session: camera.CaptureSession;
    try {
      session = cameraManager.createCaptureSession();
      this.captureSession = session;
    } catch (error) {
      return 'session fail';
    }

    try {
      session.beginConfig();
      session.addInput(camInput);
      session.addOutput(preOut);
      if (photoOut !== null) { session.addOutput(photoOut); }
      await session.commitConfig();
      if (generation !== this.generation) { return 'cancelled'; }
      await session.start();
      if (generation !== this.generation) { return 'cancelled'; }
    } catch (error) {
      return 'start fail';
    }

    if (photoOut !== null) { this.startSampling(photoOut); }
    console.info(`[FocusCam] session started, photoOut=${photoOut !== null}`);

    this.cameraInput = camInput;
    this.previewOutput = preOut;
    this.photoOutput = photoOut;
    this.captureSession = session;

    const tag: string = photoOut !== null ? ' +capture' : '';
    return `Camera preview started ${profile.size.width}x${profile.size.height}${tag}`;
  }

  stopPreview(): Promise<void> {
    this.generation += 1;
    this.stopSampling();
    this.detectionCallback = null;
    this.aiAnalyzer.reset();
    const operation: Promise<void> = this.lifecycle.then(() => this.stopPreviewInner());
    this.lifecycle = operation.then(() => {}, () => {});
    return operation;
  }

  private async stopPreviewInner(): Promise<void> {
    this.stopSampling();
    if (this.photoOutput !== null) {
      try { this.photoOutput.off('photoAvailable'); } catch (_) {}
      try { await this.photoOutput.release(); } catch (_) {}
      this.photoOutput = null;
    }
    if (this.captureSession !== null) {
      try { await this.captureSession.stop(); } catch (_) {}
      try { await this.captureSession.release(); } catch (_) {}
      this.captureSession = null;
    }
    if (this.previewOutput !== null) {
      try { await this.previewOutput.release(); } catch (_) {}
      this.previewOutput = null;
    }
    if (this.cameraInput !== null) {
      try { await this.cameraInput.close(); } catch (_) {}
      this.cameraInput = null;
    }
    this.detectionCallback = null;
    this.lastFaceVisible = false;
    this.frameAnalyzer.reset();
    this.aiAnalyzer.reset();
  }

  private startSampling(po: camera.PhotoOutput): void {
    this.stopSampling();
    this.photoTimerId = setInterval(() => {
      try { po.capture().catch(() => { console.warn('[FocusCam] capture unavailable'); }); } catch (_error) {}
    }, 1200);
  }
  private stopSampling(): void {
    if (this.photoTimerId >= 0) {
      clearInterval(this.photoTimerId);
      this.photoTimerId = -1;
    }
  }

  private analyze(img: image.Image, onDone: (ok: boolean) => void, generation: number): void {
    this.doAnalyzeH(img, generation).then(onDone);
  }

  private async doAnalyzeH(img: image.Image, generation: number = this.generation): Promise<boolean> {
    try {
      if (generation !== this.generation) { return false; }
      console.info(`[FocusCam] analyze frame start, size=${img.size.width}x${img.size.height}`);
      // 板子 photo profile 只有 JPEG（fmt=2000），YUV 分量不可用
      // （getComponent(YUV_Y) 实测抛 "Unsupport arg type"）。
      // 统一走 JPEG：同一份数据既供视觉 AI 看图，又解码出亮度做帧差。
      const jpegComp = await img.getComponent(image.ComponentType.JPEG);
      if (generation !== this.generation) { return false; }
      const jpegB64: string = new util.Base64Helper().encodeToStringSync(new Uint8Array(jpegComp.byteBuffer));
      console.info(`[FocusCam] jpeg ok, b64len=${jpegB64.length}`);
      this.aiAnalyzer.setLastJpegBase64(jpegB64);

      // JPEG → PixelMap → RGBA；帧差亮度取 R 通道（offset = y*rowStride + x 恰好落在 R 上）
      const source = image.createImageSource(jpegComp.byteBuffer);
      let pixelMap: image.PixelMap | null = null;
      let rgbaBuf: ArrayBuffer = new ArrayBuffer(0);
      let frameWidth: number = img.size.width;
      let frameHeight: number = img.size.height;
      let frameStride: number = frameWidth * 4;
      try {
        // 原始照片约 1 MB；缩小并重新编码，减少热点上传延迟。
        const scale: number = Math.min(1, 640 / Math.max(frameWidth, frameHeight));
        const decoding: image.DecodingOptions = {
          desiredSize: { width: Math.max(1, Math.round(frameWidth * scale)), height: Math.max(1, Math.round(frameHeight * scale)) },
          desiredPixelFormat: image.PixelMapFormat.RGBA_8888
        };
        pixelMap = await source.createPixelMap(decoding);
        const info: image.ImageInfo = await pixelMap.getImageInfo();
        frameWidth = info.size.width;
        frameHeight = info.size.height;
        frameStride = pixelMap.getBytesNumberPerRow();
        const packer: image.ImagePacker = image.createImagePacker();
        try {
          const packing: image.PackingOption = { format: 'image/jpeg', quality: 65 };
          const upload: ArrayBuffer = await packer.packing(pixelMap, packing);
          if (generation !== this.generation) { return false; }
          const compactBase64: string = new util.Base64Helper().encodeToStringSync(new Uint8Array(upload));
          this.aiAnalyzer.setLastJpegBase64(compactBase64);
          console.info(`[FocusCam] upload JPEG size=${frameWidth}x${frameHeight}, bytes=${upload.byteLength}`);
        } catch (_error) {
          console.warn('[FocusCam] JPEG compaction unavailable, using original JPEG');
        } finally {
          try { await packer.release(); } catch (_error) {}
        }
        rgbaBuf = new ArrayBuffer(pixelMap.getPixelBytesNumber());
        await pixelMap.readPixelsToBuffer(rgbaBuf);
      } finally {
        if (pixelMap !== null) { try { await pixelMap.release(); } catch (_error) {} }
        try { await source.release(); } catch (_error) {}
      }
      if (generation !== this.generation) { return false; }

      const motionResult = this.frameAnalyzer.analyzeLuma(
        rgbaBuf, frameStride, frameWidth, frameHeight);
      console.info(`[FocusCam] frame: ${motionResult.message}`);

      // 帧差保留为活动诊断，不直接推断专注、空闲或离席。
      this.aiAnalyzer.tryTriggerAi();

      const aiVerdict = this.aiAnalyzer.getLastVerdict();
      let finalSignal: string = DetectionSignal.UNKNOWN;
      let aiSignal: string | undefined;
      let aiConfidence: number | undefined;
      let aiReasoning: string | undefined;

      if (aiVerdict !== null) {
        aiSignal = aiVerdict.signal;
        aiConfidence = aiVerdict.confidence;
        aiReasoning = aiVerdict.reasoning;
        if (aiVerdict.confidence >= 0.7) {
          finalSignal = aiVerdict.signal;
        }
      }

      if (this.detectionCallback !== null) {
        this.detectionCallback({
          signal: finalSignal,
          evidenceId: aiVerdict !== null ? aiVerdict.ts : 0,
          message: motionResult.message,
          faceInfo: {
            visible: false,
            cx: 0,
            cy: 0,
            areaRatio: 0,
            offset: 0,
          },
          aiSignal: aiSignal,
          aiConfidence: aiConfidence,
          aiReasoning: aiReasoning,
        });
      }
      return true;
    } catch (error) {
      console.info(`[FocusCam] analyze FAILED: ${String(error)}`);
      return false;
    }
  }

  private pickFrontCam(cams: camera.CameraDevice[]): camera.CameraDevice {
    for (let i = 0; i < cams.length; i += 1) {
      if (cams[i].cameraPosition === camera.CameraPosition.CAMERA_POSITION_FRONT) {
        return cams[i];
      }
    }
    return cams[0];
  }

  private pickProfile(list: camera.Profile[]): camera.Profile {
    let best = list[0];
    let bestScore = 9999;
    for (let i = 0; i < list.length; i += 1) {
      const w = list[i].size.width;
      const h = list[i].size.height;
      if (w <= 0 || h <= 0) { continue; }
      const s = Math.abs(w / h - 4 / 3) + Math.abs(w - 640) / 10000;
      if (s < bestScore) { bestScore = s; best = list[i]; }
    }
    return best;
  }

  private pickPhotoProfile(list: camera.Profile[]): camera.Profile {
    if (list.length === 0) { throw new Error('no photo'); }
    let best: camera.Profile | null = null;
    let bestScore = 99999;
    for (let i = 0; i < list.length; i += 1) {
      const w = list[i].size.width;
      const h = list[i].size.height;
      if (w <= 0 || h <= 0 || list[i].format !== camera.CameraFormat.CAMERA_FORMAT_JPEG) { continue; }
      const ps: number = Math.abs(w * h - 640 * 480) / 100000;
      const s = ps;
      if (s < bestScore) { bestScore = s; best = list[i]; }
    }
    if (best === null) { throw new Error('no JPEG photo profile'); }
    return best;
  }
}
