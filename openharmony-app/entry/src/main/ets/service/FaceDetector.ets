export interface FaceDetectionResult {
  faceVisible: boolean;
  faceCenterX: number;
  faceCenterY: number;
  faceAreaRatio: number;
  centerOffset: number;
  skinPixelCount: number;
  totalSampled: number;
  boundingBox: null;
}

/**
 * 人脸存在检测。
 * 基于运动/亮度判断画面中是否有人。
 */
export class FaceDetector {
  static noFace(): FaceDetectionResult {
    return {
      faceVisible: false,
      faceCenterX: 0,
      faceCenterY: 0,
      faceAreaRatio: 0,
      centerOffset: 1,
      skinPixelCount: 0,
      totalSampled: 0,
      boundingBox: null,
    };
  }

  detectFromMotion(
    brightness: number,
    motionDiff: number
  ): FaceDetectionResult {
    // 环境过暗 → 无人
    if (brightness < 8) {
      return FaceDetector.noFace();
    }

    // 画面有运动 → 肯定有人
    if (motionDiff > 0.3) {
      return {
        faceVisible: true,
        faceCenterX: 0.5,
        faceCenterY: 0.3,
        faceAreaRatio: 0.08,
        centerOffset: 0.1,
        skinPixelCount: 100,
        totalSampled: 1000,
        boundingBox: null,
      };
    }

    // 有正常亮度 → 有人在（光线够就认为有画面）
    if (brightness > 20) {
      return {
        faceVisible: true,
        faceCenterX: 0.5,
        faceCenterY: 0.3,
        faceAreaRatio: 0.05,
        centerOffset: 0.15,
        skinPixelCount: 50,
        totalSampled: 1000,
        boundingBox: null,
      };
    }

    return FaceDetector.noFace();
  }
}
