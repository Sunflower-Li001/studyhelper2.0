import http from '@ohos.net.http';
import { systemDateTime } from '@kit.BasicServicesKit';
import { StudyForestInput, StudyForestMessage, StudyBridgeState, BridgeControl, BridgeControlResponse } from '../model/StudyBridgeState';
import { BRIDGE_ENABLED, BRIDGE_URL, BRIDGE_ROOM, BRIDGE_TOKEN } from './LocalBridgeConfig';

export class StudyBridgeService {
  private active: boolean = false;
  private busy: boolean = false;
  private generation: number = 0;
  private sequence: number = 0;
  private commandSequence: number = 0;
  private timer: number = -1;
  private requests: http.HttpRequest[] = [];
  private publisherId: string = `forest-${systemDateTime.getTime().toString(36)}-${Math.random().toString(36).slice(2, 10)}`;
  private input: (() => StudyForestInput) | null = null;
  private notify: ((state: StudyBridgeState | null, message: string) => void) | null = null;

  isConfigured(): boolean {
    return BRIDGE_ENABLED && /^https?:\/\/[^\s]+$/.test(BRIDGE_URL)
        && BRIDGE_URL.indexOf('YOUR_') < 0 && BRIDGE_TOKEN.length >= 16;
  }

  start(input: () => StudyForestInput, notify: (state: StudyBridgeState | null, message: string) => void): void {
    this.stop();
    this.input = input;
    this.notify = notify;
    if (!this.isConfigured()) {
      notify(null, '环境联动未开启');
      return;
    }
    this.active = true;
    this.timer = setInterval(() => { this.refresh(); }, 2000);
    this.refresh();
  }

  stop(): void {
    this.active = false;
    this.generation += 1;
    this.busy = false;
    if (this.timer >= 0) { clearInterval(this.timer); this.timer = -1; }
    const pending: http.HttpRequest[] = this.requests;
    this.requests = [];
    pending.forEach((request: http.HttpRequest) => { try { request.destroy(); } catch (_) {} });
    this.input = null;
    this.notify = null;
  }

  refresh(): void {
    if (!this.active || this.busy) { return; }
    this.poll(this.generation);
  }

  private async request(path: string, body: string = ''): Promise<string> {
    const request: http.HttpRequest = http.createHttp();
    this.requests.push(request);
    const options: http.HttpRequestOptions = {
      method: body.length > 0 ? http.RequestMethod.POST : http.RequestMethod.GET,
      header: { 'Content-Type': 'application/json', 'Authorization': `Bearer ${BRIDGE_TOKEN}` },
      connectTimeout: 3000,
      readTimeout: 3000,
      expectDataType: http.HttpDataType.STRING
    };
    if (body.length > 0) { options.extraData = body; }
    try {
      const response: http.HttpResponse = await request.request(`${BRIDGE_URL.replace(/\/$/, '')}/api/bridge/${path}`, options);
      if (response.responseCode !== 200 && response.responseCode !== 202) {
        throw new Error(response.responseCode === 401 ? '联动身份验证失败' : '环境联动暂不可用');
      }
      return response.result as string;
    } finally {
      const index: number = this.requests.indexOf(request);
      if (index >= 0) { this.requests.splice(index, 1); request.destroy(); }
    }
  }

  private async poll(generation: number): Promise<void> {
    if (this.input === null) { return; }
    this.busy = true;
    const input: StudyForestInput = this.input();
    this.sequence += 1;
    const message: StudyForestMessage = {
      version: 1, room: BRIDGE_ROOM, publisherId: this.publisherId, sequence: this.sequence,
      sessionId: input.sessionId, mode: input.mode, focus: input.focus, totalTrees: input.totalTrees,
      healthyTrees: input.healthyTrees, dormantEvents: input.dormantEvents,
      growth: input.growth, health: input.health, progress: input.progress
    };
    try {
      await this.request('forest', JSON.stringify(message));
      if (!this.active || generation !== this.generation) { return; }
      const raw: string = await this.request('status');
      if (!this.active || generation !== this.generation) { return; }
      const state: StudyBridgeState | null = StudyBridgeService.decode(raw);
      if (state === null) { throw new Error('环境数据格式不正确'); }
      this.notify?.(state, state.source === 'demo' ? '演示联动 · 未连接实物' : state.online ? '实物状态已同步' : '等待执行节点反馈');
    } catch (error) {
      if (this.active && generation === this.generation) { this.notify?.(null, '环境联动连接中断，等待重试'); }
    } finally {
      if (generation === this.generation) { this.busy = false; }
    }
  }

  async control(device: string, action: boolean): Promise<string> {
    if (!this.active || !this.isConfigured() || (device !== 'led' && device !== 'fan')) {
      throw new Error('设备控制未就绪');
    }
    const generation: number = this.generation;
    const command: BridgeControl = { requestId: `${this.publisherId}-${++this.commandSequence}`, device: device, action: action };
    const raw: string = await this.request('control', JSON.stringify(command));
    if (!this.active || generation !== this.generation) { throw new Error('页面已离开'); }
    const response: BridgeControlResponse = JSON.parse(raw) as BridgeControlResponse;
    if (response.requestId !== command.requestId || (response.status !== 'awaiting_report' && response.status !== 'observed')) {
      throw new Error('控制请求未被接受');
    }
    this.refresh();
    return '指令已受理，等待设备状态回报';
  }

  static decode(raw: string): StudyBridgeState | null {
    try {
      const state: StudyBridgeState = JSON.parse(raw) as StudyBridgeState;
      if (state === null || state.version !== 1 || state.room !== BRIDGE_ROOM
          || (state.source !== 'demo' && state.source !== 'live') || typeof state.connected !== 'boolean'
          || typeof state.online !== 'boolean' || typeof state.sensorFresh !== 'boolean' || !state.devices) { return null; }
      if (!StudyBridgeService.deviceValue(state.devices.fan) || !StudyBridgeService.deviceValue(state.devices.led)
          || !StudyBridgeService.deviceValue(state.devices.pump)) { return null; }
      if (state.sensor !== null) {
        if (!state.sensor || !StudyBridgeService.finite(state.sensor.temp, -50, 100)
            || !StudyBridgeService.finite(state.sensor.humi, 0, 100) || !StudyBridgeService.finite(state.sensor.light, 0, 200000)) { return null; }
      } else if (state.sensorFresh) { return null; }
      return state;
    } catch (_) { return null; }
  }

  private static finite(value: number, min: number, max: number): boolean {
    return typeof value === 'number' && Number.isFinite(value) && value >= min && value <= max;
  }

  private static deviceValue(value: boolean | null): boolean {
    return value === null || typeof value === 'boolean';
  }
}
