import http from '@ohos.net.http';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { audio } from '@kit.AudioKit';
import util from '@ohos.util';
import { BRIDGE_TOKEN } from './LocalBridgeConfig';

const TAG: string = 'TtsHttpService';

export class TtsHttpService {
  private serverUrl: string = '';
  private playing: boolean = false;
  private generation: number = 0;
  private request: http.HttpRequest | null = null;
  private renderer: audio.AudioRenderer | null = null;

  setServerUrl(url: string): void {
    this.serverUrl = url.replace(/\/tts$/, '');
  }

  async speak(text: string): Promise<boolean> {
    if (this.playing || this.serverUrl.length === 0) {
      return false;
    }
    this.playing = true;
    const generation: number = ++this.generation;
    const request: http.HttpRequest = http.createHttp();
    this.request = request;
    let renderer: audio.AudioRenderer | null = null;
    try {
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + BRIDGE_TOKEN },
        extraData: JSON.stringify({ text: text }),
        connectTimeout: 10000,
        readTimeout: 15000
      };
      const response: http.HttpResponse = await request.request(this.serverUrl + '/tts', options);
      if (generation !== this.generation) { return false; }
      if (response.responseCode !== 200) { throw new Error('TTS HTTP failure'); }
      const raw: string = typeof response.result === 'string' ? response.result as string : JSON.stringify(response.result);
      const reply: Record<string, Object> = JSON.parse(raw) as Record<string, Object>;
      if (reply === null || reply['code'] !== 0 || typeof reply['pcm'] !== 'string' || (reply['pcm'] as string).length === 0) {
        throw new Error('TTS returned no audio');
      }
      const pcm: Uint8Array = new util.Base64Helper().decodeSync(reply['pcm'] as string);
      if (pcm.length === 0 || pcm.length % 2 !== 0 || pcm.length > 2880000) { throw new Error('Invalid TTS audio'); }
      const rendererOptions: audio.AudioRendererOptions = {
        streamInfo: {
          samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_24000,
          channels: audio.AudioChannel.CHANNEL_1,
          sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
          encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
        },
        rendererInfo: { usage: audio.StreamUsage.STREAM_USAGE_NOTIFICATION, rendererFlags: 0 }
      };
      renderer = await audio.createAudioRenderer(rendererOptions);
      if (generation !== this.generation) { await renderer.release(); return false; }
      this.renderer = renderer;
      const bufferSize: number = await renderer.getBufferSize();
      if (bufferSize < 2) { throw new Error('Invalid audio buffer size'); }
      await renderer.start();
      let offset: number = 0;
      while (offset < pcm.length && generation === this.generation) {
        const length: number = Math.min(bufferSize - bufferSize % 2, pcm.length - offset);
        const chunk: ArrayBuffer = pcm.slice(offset, offset + length).buffer as ArrayBuffer;
        const written: number = await renderer.write(chunk);
        if (written <= 0 || written > length || written % 2 !== 0) { throw new Error('Audio write failed'); }
        offset += written;
      }
      if (generation !== this.generation) { return false; }
      await renderer.drain();
      return true;
    } catch (e) {
      hilog.warn(0x0000, TAG, `speak error: ${JSON.stringify(e)}`);
      return false;
    } finally {
      if (this.request === request) { this.request = null; request.destroy(); }
      if (renderer !== null && this.renderer === renderer) {
        this.renderer = null;
        await this.closeRenderer(renderer);
      }
      if (generation === this.generation) { this.playing = false; }
    }
  }

  private async closeRenderer(renderer: audio.AudioRenderer): Promise<void> {
    try { await renderer.stop(); } catch (_error) {}
    try { await renderer.release(); } catch (_error) {}
  }

  async release(): Promise<void> {
    this.generation += 1;
    this.playing = false;
    if (this.request !== null) { this.request.destroy(); this.request = null; }
    const renderer: audio.AudioRenderer | null = this.renderer;
    this.renderer = null;
    if (renderer !== null) { await this.closeRenderer(renderer); }
  }
}
