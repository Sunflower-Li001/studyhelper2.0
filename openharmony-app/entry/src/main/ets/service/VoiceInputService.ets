import { audio } from '@kit.AudioKit';
import http from '@ohos.net.http';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@ohos.base';
import { BRIDGE_TOKEN } from './LocalBridgeConfig';

const TAG: string = 'VoiceInput';

export interface VoiceInputResult {
  text: string;
  isFinal: boolean;
}

export type VoiceInputMode = 'server' | 'unavailable';

const SAMPLE_RATE: number = 16000;
const CHANNELS: number = 1;
const SAMPLE_BITS: number = 16;
const BYTES_PER_SAMPLE: number = SAMPLE_BITS / 8;
const MAX_RECORD_MS: number = 15000; // 最长录15秒

const CHARS: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

function uint8ArrayToBase64(bytes: Uint8Array): string {
  let result: string = '';
  for (let i: number = 0; i < bytes.length; i += 3) {
    const b0: number = bytes[i];
    const b1: number = i + 1 < bytes.length ? bytes[i + 1] : 0;
    const b2: number = i + 2 < bytes.length ? bytes[i + 2] : 0;
    result += CHARS.charAt(b0 >> 2);
    result += CHARS.charAt(((b0 & 3) << 4) | (b1 >> 4));
    result += i + 1 < bytes.length ? CHARS.charAt(((b1 & 15) << 2) | (b2 >> 6)) : '=';
    result += i + 2 < bytes.length ? CHARS.charAt(b2 & 63) : '=';
  }
  return result;
}

function pcmToWav(pcmData: ArrayBuffer): ArrayBuffer {
  const pcmBytes: Uint8Array = new Uint8Array(pcmData);
  const dataLength: number = pcmBytes.length;
  const wav: Uint8Array = new Uint8Array(44 + dataLength);
  const v: DataView = new DataView(wav.buffer);

  // RIFF header
  v.setUint8(0, 0x52); v.setUint8(1, 0x49); v.setUint8(2, 0x46); v.setUint8(3, 0x46);
  v.setUint32(4, 36 + dataLength, true);
  // WAVE fmt
  v.setUint8(8, 0x57); v.setUint8(9, 0x41); v.setUint8(10, 0x56); v.setUint8(11, 0x45);
  v.setUint8(12, 0x66); v.setUint8(13, 0x6D); v.setUint8(14, 0x74); v.setUint8(15, 0x20);
  v.setUint32(16, 16, true);
  v.setUint16(20, 1, true);
  v.setUint16(22, CHANNELS, true);
  v.setUint32(24, SAMPLE_RATE, true);
  v.setUint32(28, SAMPLE_RATE * CHANNELS * BYTES_PER_SAMPLE, true);
  v.setUint16(32, CHANNELS * BYTES_PER_SAMPLE, true);
  v.setUint16(34, SAMPLE_BITS, true);
  // data chunk
  v.setUint8(36, 0x64); v.setUint8(37, 0x61); v.setUint8(38, 0x74); v.setUint8(39, 0x61);
  v.setUint32(40, dataLength, true);

  wav.set(pcmBytes, 44);
  return wav.buffer as ArrayBuffer;
}

function mergeBuffers(chunks: ArrayBuffer[]): ArrayBuffer {
  let total: number = 0;
  for (const buf of chunks) {
    total += buf.byteLength;
  }
  const merged: Uint8Array = new Uint8Array(total);
  let offset: number = 0;
  for (const buf of chunks) {
    merged.set(new Uint8Array(buf), offset);
    offset += buf.byteLength;
  }
  return merged.buffer as ArrayBuffer;
}

function httpPost(url: string, body: string, timeout: number): Promise<string> {
  return new Promise<string>((resolve, reject) => {
    const req: http.HttpRequest = http.createHttp();
    req.request(url, {
      method: http.RequestMethod.POST,
      header: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + BRIDGE_TOKEN },
      extraData: body,
      connectTimeout: timeout,
      readTimeout: timeout
    } as http.HttpRequestOptions, (err: BusinessError, data: http.HttpResponse) => {
      req.destroy();
      if (!err) {
        resolve(data.result as string);
      } else {
        reject(err.message || '请求失败');
      }
    });
  });
}

export class VoiceInputService {
  private audioCapturer: audio.AudioCapturer | null = null;
  private listening: boolean = false;
  private mode: VoiceInputMode = 'server';
  private resultCallback: ((result: VoiceInputResult) => void) | null = null;
  private errorCallback: ((error: string) => void) | null = null;
  private initialized: boolean = false;
  private recordedChunks: ArrayBuffer[] = [];
  private recordStartTime: number = 0;
  private maxTimerId: number = -1;
  private serverUrl: string = '';

  getMode(): VoiceInputMode {
    return this.mode;
  }

  getIsListening(): boolean {
    return this.listening;
  }

  async init(): Promise<void> {
    if (this.initialized) {
      return;
    }
    this.mode = 'server';
    this.initialized = true;
  }

  async testConnection(serverUrl: string): Promise<boolean> {
    let httpRequest: http.HttpRequest | null = null;
    try {
      httpRequest = http.createHttp();
      // 去掉末尾的 /asr，拼上 /health
      const base: string = serverUrl.replace(/\/asr$/, '');
      const healthUrl: string = base + '/health';
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        header: { 'Authorization': 'Bearer ' + BRIDGE_TOKEN },
        connectTimeout: 5000,
        readTimeout: 5000
      };
      const resp: http.HttpResponse = await httpRequest.request(healthUrl, options);
      if (resp.responseCode === 200) {
        const obj: Record<string, Object> = JSON.parse(resp.result as string);
        return obj['status'] === 'ok' && obj['asr'] === true;
      }
      return false;
    } catch (e) {
      hilog.error(0x0000, TAG, `testConnection FAIL: ${JSON.stringify(e)}`);
      return false;
    } finally {
      httpRequest?.destroy();
    }
  }

  async start(
    serverUrl: string,
    resultCallback: (result: VoiceInputResult) => void,
    errorCallback: (error: string) => void
  ): Promise<boolean> {
    if (this.listening) {
      this.stop();
    }

    this.resultCallback = resultCallback;
    this.errorCallback = errorCallback;
    this.serverUrl = serverUrl;
    this.recordedChunks = [];

    try {
      const capturerOpts: audio.AudioCapturerOptions = {
        streamInfo: {
          samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000,
          channels: audio.AudioChannel.CHANNEL_1,
          sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
          encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
        },
        capturerInfo: {
          source: audio.SourceType.SOURCE_TYPE_MIC,
          capturerFlags: 0
        }
      };

      if (this.audioCapturer) {
        try {
          await this.audioCapturer.release();
        } catch (_e) {
          // ignore
        }
        this.audioCapturer = null;
      }

      this.audioCapturer = await audio.createAudioCapturer(capturerOpts);
      await this.audioCapturer.start();
      this.listening = true;
      this.recordStartTime = Date.now();

      // 开始轮询读取
      this.pollReadAudio();

      // 设置超时
      this.maxTimerId = setTimeout(() => {
        if (this.listening) {
          this.stop();
        }
      }, MAX_RECORD_MS) as number;

      return true;
    } catch (e) {
      this.listening = false;
      this.errorCallback?.('录音启动失败');
      hilog.error(0x0000, TAG, `start录音失败: ${JSON.stringify(e)}`);
      return false;
    }
  }

  private pollReadAudio(): void {
    if (!this.listening || !this.audioCapturer) {
      return;
    }

    const bufSize: number = 1280;
    this.audioCapturer.read(bufSize, false).then((buf: ArrayBuffer) => {
      if (!this.listening) {
        return;
      }
      if (buf.byteLength > 0) {
        this.recordedChunks.push(buf.slice(0));
      }
      // 继续轮询
      setTimeout(() => {
        this.pollReadAudio();
      }, 50);
    }).catch((e: Error) => {
      hilog.error(0x0000, TAG, `读取音频失败: ${JSON.stringify(e)}`);
      if (this.listening) {
        setTimeout(() => {
          this.pollReadAudio();
        }, 50);
      }
    });
  }

  stop(): void {
    if (!this.listening) {
      return;
    }

    this.listening = false;

    // 清理超时定时器
    if (this.maxTimerId >= 0) {
      clearTimeout(this.maxTimerId);
      this.maxTimerId = -1;
    }

    // 停止并释放录音器
    if (this.audioCapturer) {
      try {
        this.audioCapturer.stop();
        this.audioCapturer.release();
      } catch (_e) {
        // ignore
      }
      this.audioCapturer = null;
    }

    const chunks: ArrayBuffer[] = this.recordedChunks;
    this.recordedChunks = [];

    if (chunks.length === 0) {
      this.errorCallback?.('录音时间过短');
      return;
    }

    // 拼接 PCM → 转 WAV → Base64 编码
    try {
      const pcm: ArrayBuffer = mergeBuffers(chunks);
      const wav: ArrayBuffer = pcmToWav(pcm);
      const bytes: Uint8Array = new Uint8Array(wav);
      const b64: string = uint8ArrayToBase64(bytes);

      this.sendToSttServer(b64);
    } catch (e) {
      hilog.error(0x0000, TAG, `音频处理失败: ${JSON.stringify(e)}`);
      this.errorCallback?.('音频处理失败');
    }
  }

  private sendToSttServer(wavBase64: string): void {
    try {
      const body: string = JSON.stringify({ audio: wavBase64, rate: SAMPLE_RATE });

      httpPost(this.serverUrl, body, 15000).then((resp: string) => {
        const json: Record<string, Object> = JSON.parse(resp);
        if (json.code === 0) {
          const text: string = (json.text as string) || '';
          if (text.length > 0) {
            this.resultCallback?.({ text: text, isFinal: true });
          } else {
            this.errorCallback?.('没有识别到语音');
          }
        } else {
          this.errorCallback?.((json.message as string) || 'ASR失败');
        }
      }).catch((err: string) => {
        hilog.error(0x0000, TAG, `sendToSttServer FAIL: ${err}`);
        this.errorCallback?.('语音服务连接失败，请检查网络连接后重试');
      });
    } catch (e) {
      hilog.error(0x0000, TAG, `请求发送失败: ${JSON.stringify(e)}`);
      this.errorCallback?.('请求发送失败');
    }
  }

  shutdown(): void {
    this.stop();
    this.initialized = false;
    this.mode = 'unavailable';
  }
}
