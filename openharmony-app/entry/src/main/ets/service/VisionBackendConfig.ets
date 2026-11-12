// Keep cloud vision as the default until the actual board runtime/model is verified.
export const USE_LOCAL_YOLO: boolean = false;
export const LOCAL_YOLO_MODEL: string = 'models/study-rk3568.rknn';
export const LOCAL_YOLO_ROTATION: number = 0;
export const LOCAL_YOLO_MIN_SCORE: number = 0.7;
export const LOCAL_YOLO_CLASSES: string[] = [
  'teacher', 'stand', 'play_phone', 'discuss', 'sleep', 'talking', 'turn_around'
];
