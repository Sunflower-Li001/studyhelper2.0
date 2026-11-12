declare const studyYolo: {
  initialize(model: ArrayBuffer, classCount: number): Promise<string>;
  infer(rgba: ArrayBuffer, width: number, height: number, rowStride: number, rotation: number): Promise<string>;
  release(): Promise<string>;
  status(): string;
};
export default studyYolo;
