import router from '@ohos.router';
import { abilityAccessCtrl, common, PermissionRequestResult } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { systemDateTime } from '@kit.BasicServicesKit';
import http from '@ohos.net.http';
import { ConnectionState } from '../model/ConnectionState';
import { FocusState } from '../model/FocusState';
import { DetectionSignal } from '../model/DetectionSignal';
import { MessageCodec } from '../sync/MessageCodec';
import { FocusDetectService } from '../service/FocusDetectService';
import { AttentionReminderService } from '../service/AttentionReminderService';
import { PairingService } from '../service/PairingService';
import { LanProbeService } from '../service/LanProbeService';
import { LanEndpoint } from '../model/LanEndpoint';
import { LanProbeResult } from '../model/LanProbeResult';
import { MessageType } from '../model/MessageType';
import { BoardTransport } from '../sync/BoardTransport';
import { BoardLinkSettings, BoardLinkConfig } from '../sync/BoardLinkSettings';
import { CameraDetectionResult, CameraPreviewService } from '../service/CameraPreviewService';
import { ClientAiService } from '../service/ClientAiService';
import { ChatMessage } from '../service/DeepSeekService';
import { VoiceInputService, VoiceInputResult, VoiceInputMode } from '../service/VoiceInputService';
import { audio } from '@kit.AudioKit';
import { TtsHttpService } from '../service/TtsHttpService';
import { DEFAULT_LAN_SERVER_ADDRESS, DEFAULT_STT_ADDRESS, DEFAULT_STT_PORT } from '../service/LocalDeploymentConfig';

const TAG: string = 'ClientPage';

@Entry
@Component
struct ClientPage {
  @State private connectionState: string = ConnectionState.DISCONNECTED;
  @State private focusState: string = FocusState.IDLE;
  @State private taskName: string = '学习任务';
  @State private planMinutesText: string = '25';
  @State private serverAddress: string = DEFAULT_LAN_SERVER_ADDRESS;
  @State private serverPortText: string = '9090';
  @State private pairCode: string = '4286';
  @State private sttAddress: string = DEFAULT_STT_ADDRESS;
  @State private voiceAvailability: string = 'checking';
  @State private showVoiceSettings: boolean = false;
  private voiceHealthTimerId: number = -1;
  private voiceHealthGeneration: number = 0;
  @State private lanProbeText: string = '';
  @State private cameraPermissionReady: boolean = false;
  @State private cameraPreviewReady: boolean = false;
  @State private cameraPreviewStarting: boolean = false;
  @State private totalSeconds: number = 0;
  @State private remainSeconds: number = 0;
  @State private prepareSeconds: number = 0;
  @State private isRunning: boolean = false;
  @State private isTaskPublished: boolean = false;
  @State private isCameraActive: boolean = false;
  @State private syncPendingCount: number = 0;
  @State private syncSentCount: number = 0;
  @State private currentSessionId: string = '';
  @State private messageSequence: number = 0;
  @State private detectionSignal: string = DetectionSignal.UNKNOWN;
  @State private lastAiSignal: string = '';
  @State private lastAiConfidence: number = 0;
  @State private lastAiReasoning: string = '';
  @State private reminderText: string = '';
  @State private reminderCount: number = 0;
  @State private abnormalStableSeconds: number = 0;
  @State private demoMode: boolean = false;
  @State private showHealthWarning: boolean = false;
  @State private healthWarningMessage: string = '';
  @State private healthWarningScore: number = 0;
  @State private chatMessages: ChatMessage[] = [];
  @State private chatInput: string = '';
  @State private isAiThinking: boolean = false;
  @State private showAiChat: boolean = false;
  @State private isListening: boolean = false;
  @State private voiceStatusText: string = '';
  @State private voiceMode: VoiceInputMode = 'unavailable';
  @State private micPermissionReady: boolean = false;
  @State private warningSoundFailed: boolean = false;
  private warningAudioRenderer: audio.AudioRenderer | null = null;
  private warningSoundGeneration: number = 0;
  @State private seasonImage: Resource = $r('app.media.season_spring');
  private ttsService: TtsHttpService = new TtsHttpService();
  private lastReminderTime: number = 0;
  private reminderGeneration: number = 0;
  private lastDetectionTime: number = 0;
  private lastEvidenceId: number = 0;
  @State private aiReminderText: string = '';
  private demoDistractedTime: number = 0;
  private timerId: number = -1;
  private prepareTimerId: number = -1;
  private focusDetector: FocusDetectService = new FocusDetectService();
  private reminderService: AttentionReminderService = new AttentionReminderService();
  private tcpTransport: BoardTransport = new BoardTransport();
  @State private uartLinkMode: boolean = false;
  private boardLinkRevision: number = 0;
  private cameraPreviewService: CameraPreviewService = new CameraPreviewService();
  private voiceService: VoiceInputService = new VoiceInputService();
  private xComponentController: XComponentController = new XComponentController();
  private outboundQueue: string[] = [];
  private syncSending: boolean = false;
  private pageActive: boolean = true;
  private connectionWanted: boolean = false;
  private connectionBusy: boolean = false;
  private reconnectTimerId: number = -1;
  private handshakeTimerId: number = -1;
  private reconnectAttempts: number = 0;
  private abilityContext: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
  private cameraSurfaceId: string = '';
  private cameraStartGeneration: number = 0;

  aboutToAppear(): void {
    this.pageActive = true;
    window.getLastWindow(getContext(this)).then((win) => {
      win.setWindowSystemBarProperties({ statusBarContentColor: '#ffffff' });
    }).catch(() => {});
    this.ttsService.setServerUrl(this.voiceServerUrl());
  }

  onPageShow(): void {
    this.startVoiceHealthChecks();
    this.applyBoardLinkSettings();
  }

  private async applyBoardLinkSettings(): Promise<void> {
    const config: BoardLinkConfig = BoardLinkSettings.get('client');
    if (config.revision === this.boardLinkRevision) { return; }
    this.boardLinkRevision = config.revision;
    this.connectionWanted = false; this.clearConnectionTimers();
    await this.tcpTransport.stopClient();
    if (!this.pageActive || BoardLinkSettings.get('client').revision !== config.revision) { return; }
    this.uartLinkMode = config.mode === 'uart'; this.pairCode = config.pairCode;
    this.connectionState = ConnectionState.DISCONNECTED; this.reconnectAttempts = 0;
    this.lanProbeText = config.enabled ? '准备连接' : '连接已断开';
    BoardLinkSettings.setStatus('client', this.lanProbeText);
    if (config.enabled) { await this.connectServer(); }
  }

  onPageHide(): void {
    this.stopVoiceHealthChecks();
  }

  private getConnectionText(): string {
    switch (this.connectionState) {
      case ConnectionState.CONNECTED: return 'B 森林端已连接';
      case ConnectionState.CONNECTING: return '连接中';
      case ConnectionState.RECONNECTING: return '重连中';
      default: return 'B 森林端未连接';
    }
  }

  private getFocusText(): string {
    switch (this.focusState) {
      case FocusState.FOCUSED: return this.focusDetector.isObserving() ? '学习中（观察缓冲）' : '学习中';
      case FocusState.DISTRACTED: return '疑似偏离';
      case FocusState.AWAY: return '暂时离席';
      case FocusState.IDLE: return '待确认';
      case FocusState.RESTING: return '休息中';
      case FocusState.PAUSED: return '已暂停';
      case FocusState.FINISHED: return '已完成';
      default: return '待确认';
    }
  }

  private getAiSignalText(): string {
    if (this.lastAiSignal === DetectionSignal.NORMAL) { return '学习行为线索'; }
    if (this.lastAiSignal === DetectionSignal.DISTRACTED) { return '疑似偏离'; }
    if (this.lastAiSignal === DetectionSignal.NO_FACE) { return '疑似离席'; }
    if (this.focusDetector.isObserving()) { return '观察缓冲'; }
    return '待确认';
  }

  private formatTime(seconds: number): string {
    const minute: number = Math.floor(seconds / 60);
    const second: number = seconds % 60;
    const minuteText: string = minute < 10 ? `0${minute}` : `${minute}`;
    const secondText: string = second < 10 ? `0${second}` : `${second}`;
    return `${minuteText}:${secondText}`;
  }

  private updateSeasonImage(): void {
    const elapsed: number = this.totalSeconds - this.remainSeconds;
    const quarter: number = this.totalSeconds / 4;
    if (elapsed < quarter) {
      this.seasonImage = $r('app.media.season_spring');
    } else if (elapsed < quarter * 2) {
      this.seasonImage = $r('app.media.season_summer');
    } else if (elapsed < quarter * 3) {
      this.seasonImage = $r('app.media.season_autumn');
    } else {
      this.seasonImage = $r('app.media.season_winter');
    }
  }

  private startTimer(): void {
    if (this.isRunning) { return; }
    this.isRunning = true;
    this.focusState = this.demoMode ? FocusState.FOCUSED : FocusState.IDLE;
    if (!this.demoMode) { this.startCameraPreview(); }
    this.focusDetector.reset();
    this.reminderService.reset();
    this.detectionSignal = DetectionSignal.UNKNOWN;
    this.lastDetectionTime = 0;
    this.lastEvidenceId = 0;
    this.reminderText = '';
    this.updateSeasonImage();
    this.updateStudyStateMessage();
    this.timerId = setInterval(() => {
      if (this.remainSeconds > 0) {
        this.remainSeconds -= 1;
        if (this.demoMode && this.isRunning) {
          this.updateDemoReminder();
        } else {
          this.updateFocusFromDetection();
        }
        this.updateStudyStateMessage();
        this.updateSeasonImage();
      } else {
        this.finishTimer();
      }
    }, 1000);
  }

  private publishTask(): void {
    const planMinutes: number = Number(this.planMinutesText);
    if (!Number.isFinite(planMinutes) || planMinutes < 1 / 60 || planMinutes > 1440
        || this.taskName.trim().length === 0 || this.taskName.length > 100) {
      this.lanProbeText = '请填写任务名称及有效时长（最长24小时）';
      return;
    }
    this.prepareCameraForSession();
    const safeMinutes: number = planMinutes > 0 ? planMinutes : 25;
    this.clearPrepareTimer();
    this.pauseTimer();
    this.totalSeconds = Math.floor(safeMinutes * 60);
    this.remainSeconds = this.totalSeconds;
    this.currentSessionId = MessageCodec.createSessionId('client-demo');
    this.messageSequence = 0;
    this.prepareSeconds = 5;
    this.isTaskPublished = true;
    this.isCameraActive = false;
    this.cameraPreviewReady = false;
    this.cameraPreviewStarting = false;
    this.stopCameraPreview();
    this.focusState = FocusState.IDLE;
    this.detectionSignal = DetectionSignal.UNKNOWN;
    this.focusDetector.reset();
    this.reminderService.reset();
    this.abnormalStableSeconds = 0;
    this.reminderText = '';
    const sessionStartMessage: string = MessageCodec.encodeSessionStartWithId(
      'client-demo', this.currentSessionId, this.taskName, this.totalSeconds, 5
    );
    this.enqueueSyncMessage(sessionStartMessage);
    this.prepareTimerId = setInterval(() => {
      if (this.prepareSeconds > 1) {
        this.prepareSeconds -= 1;
      } else {
        this.clearPrepareTimer();
        this.prepareSeconds = 0;
        this.isCameraActive = true;
        this.startTimer();
      }
    }, 1000);
  }

  private pauseTimer(): void {
    this.reminderGeneration += 1;
    this.clearPrepareTimer();
    this.prepareSeconds = 0;
    if (!this.isRunning && this.focusState === FocusState.PAUSED) { return; }
    if (this.timerId >= 0) { clearInterval(this.timerId); this.timerId = -1; }
    this.isRunning = false;
    this.isCameraActive = false;
    this.stopCameraPreview();
    this.ttsService.release();
    this.dismissHealthWarning();
    if (this.focusState !== FocusState.FINISHED) { this.focusState = FocusState.PAUSED; }
    if (this.currentSessionId.length > 0) {
      this.enqueueSyncMessage(MessageCodec.encodeSessionControl('client-demo', this.currentSessionId, 'pause', this.remainSeconds));
    }
  }

  private resumeTimer(): void {
    if (this.isRunning || this.focusState !== FocusState.PAUSED || this.remainSeconds <= 0) { return; }
    this.isCameraActive = true;
    this.startTimer();
    if (this.currentSessionId.length > 0) {
      this.enqueueSyncMessage(MessageCodec.encodeSessionControl('client-demo', this.currentSessionId, 'resume', this.remainSeconds));
    }
  }

  private togglePauseResume(): void {
    this.focusState === FocusState.PAUSED ? this.resumeTimer() : this.pauseTimer();
  }

  private resetTimer(): void {
    this.clearPrepareTimer(); this.pauseTimer();
    this.remainSeconds = this.totalSeconds; this.prepareSeconds = 0;
    this.isCameraActive = false; this.cameraPreviewReady = false; this.cameraPreviewStarting = false;
    this.isTaskPublished = false; this.outboundQueue = []; this.syncPendingCount = 0;
    if (this.currentSessionId.length > 0) {
      this.enqueueSyncMessage(MessageCodec.encodeSessionControl('client-demo', this.currentSessionId, 'reset', this.remainSeconds));
    }
    this.currentSessionId = ''; this.messageSequence = 0;
    this.detectionSignal = DetectionSignal.UNKNOWN; this.focusDetector.reset(); this.reminderService.reset();
    this.reminderText = ''; this.reminderCount = 0; this.abnormalStableSeconds = 0; this.focusState = FocusState.IDLE;
  }

  private finishTimer(): void {
    this.reminderGeneration += 1;
    this.clearPrepareTimer();
    this.prepareSeconds = 0;
    if (this.timerId >= 0) { clearInterval(this.timerId); this.timerId = -1; }
    this.isRunning = false; this.remainSeconds = 0; this.focusState = FocusState.FINISHED;
    this.isCameraActive = false;
    this.stopCameraPreview();
    this.dismissHealthWarning();
    this.ttsService.release();
    this.updateStudyStateMessage();
  }

  aboutToDisappear(): void {
    this.pageActive = false;
    this.stopVoiceHealthChecks();
    this.connectionWanted = false;
    this.clearConnectionTimers();
    this.clearPrepareTimer();
    if (this.timerId >= 0) { clearInterval(this.timerId); this.timerId = -1; }
    this.stopCameraPreview(); this.tcpTransport.stopClient();
    this.voiceService.shutdown();
    this.stopWarningSound();
    this.ttsService.release();
  }

  private clearPrepareTimer(): void {
    if (this.prepareTimerId >= 0) { clearInterval(this.prepareTimerId); this.prepareTimerId = -1; }
  }

  private getCameraText(): string {
    if (this.isCameraActive) {
      if (!this.cameraPermissionReady) { return '需要相机权限'; }
      if (this.cameraPreviewStarting) { return '相机启动中'; }
      return this.cameraPreviewReady ? '' : '相机暂不可用';
    }
    if (this.prepareSeconds > 0) { return `相机将在 ${this.prepareSeconds}秒 后启动`; }
    return '';
  }

  private getSessionText(): string {
    if (!this.isTaskPublished) { return '发布任务以开始'; }
    if (this.prepareSeconds > 0) { return `准备中: ${this.prepareSeconds}秒`; }
    return this.getFocusText();
  }

  private updateStudyStateMessage(): void {
    if (this.currentSessionId.length === 0) { return; }
    this.messageSequence += 1;
    // 旧协议保留 faceVisible；没有独立人脸检测器时不据此推断人员在位。
    const faceVisible: boolean = this.isCameraActive
      ? this.cameraPreviewService.getLastFaceVisible()
      : false;
    this.enqueueSyncMessage(MessageCodec.encodeStudyState('client-demo', this.currentSessionId, this.messageSequence,
        this.focusState, this.remainSeconds, faceVisible, this.focusDetector.isObserving()));
  }

  private enqueueSyncMessage(messageText: string): void {
    if (messageText.length === 0) { return; }
    const type: string = this.getPacketType(messageText);
    if (type === MessageType.SESSION_START) { this.outboundQueue = []; }
    if (type === MessageType.STUDY_STATE) {
      this.outboundQueue = this.outboundQueue.filter((queued: string) => this.getPacketType(queued) !== MessageType.STUDY_STATE);
    }
    this.outboundQueue.push(messageText);
    if (this.outboundQueue.length > 128) { this.outboundQueue.splice(1, 1); }
    this.syncPendingCount = this.outboundQueue.length;
    this.flushOutboundQueue();
  }

  private async flushOutboundQueue(): Promise<void> {
    if (this.syncSending || !this.pageActive || this.connectionState !== ConnectionState.CONNECTED) { return; }
    this.syncSending = true;
    try {
      while (this.outboundQueue.length > 0 && this.pageActive && this.connectionState === ConnectionState.CONNECTED) {
        const message: string = this.outboundQueue[0];
        if (!await this.tcpTransport.sendFromClient(message)) { throw new Error('socket unavailable'); }
        if (this.outboundQueue[0] === message) { this.outboundQueue.shift(); }
        this.syncSentCount += 1;
        this.syncPendingCount = this.outboundQueue.length;
      }
    } catch (_error) {
      this.connectionState = ConnectionState.DISCONNECTED;
      this.lanProbeText = '连接中断，消息待同步';
      this.scheduleReconnect();
    } finally {
      this.syncSending = false;
    }
    this.syncPendingCount = this.outboundQueue.length;
  }

  private clearConnectionTimers(): void {
    if (this.reconnectTimerId >= 0) { clearTimeout(this.reconnectTimerId); this.reconnectTimerId = -1; }
    if (this.handshakeTimerId >= 0) { clearTimeout(this.handshakeTimerId); this.handshakeTimerId = -1; }
  }

  private scheduleReconnect(): void {
    if (!this.pageActive || !this.connectionWanted || this.reconnectTimerId >= 0 || this.reconnectAttempts >= 5) { return; }
    this.reconnectTimerId = setTimeout(() => {
      this.reconnectTimerId = -1;
      this.reconnectAttempts += 1;
      this.connectServer();
    }, 3000);
  }

  private handleTransportStatus(text: string, connected?: boolean): void {
    if (!this.pageActive) { return; }
    this.lanProbeText = text;
    if (connected === false) {
      this.connectionState = ConnectionState.DISCONNECTED;
      this.scheduleReconnect();
    }
  }

  private async connectServer(): Promise<void> {
    if (this.connectionBusy || !this.pageActive) { return; }
    this.clearConnectionTimers();
    const code: string = PairingService.normalizePairCode(this.pairCode);
    const endpoint: LanEndpoint = LanProbeService.createEndpoint(this.serverAddress, this.serverPortText, code);
    const result: LanProbeResult = LanProbeService.validateClientEndpoint(endpoint);
    this.lanProbeText = '✅ 已就绪';
    if ((!this.uartLinkMode && !result.ready) || !/^\d{4}$/.test(code)) { this.connectionState = ConnectionState.DISCONNECTED; this.lanProbeText = '请检查IP、端口和四位配对码'; return; }
    this.connectionWanted = true;
    this.connectionBusy = true;
    this.connectionState = this.reconnectAttempts > 0 ? ConnectionState.RECONNECTING : ConnectionState.CONNECTING;
    try {
      await this.tcpTransport.connectClient(endpoint.host, endpoint.port, (msg: string) => { this.receiveSocketPacket(msg); },
        (text: string, connected?: boolean) => { this.handleTransportStatus(text, connected); });
      if (!this.pageActive) { this.tcpTransport.stopClient(); return; }
      this.lanProbeText = '正在校验配对码';
      const sent: boolean = await this.tcpTransport.sendFromClient(MessageCodec.encodeRegister('client-demo', this.uartLinkMode ? 'uart' : this.serverAddress, code));
      if (!sent) { throw new Error('register not sent'); }
      this.syncSentCount += 1;
      if (this.connectionWanted && this.connectionState !== ConnectionState.CONNECTED) {
        this.handshakeTimerId = setTimeout(() => {
          this.handshakeTimerId = -1;
          this.connectionState = ConnectionState.DISCONNECTED;
          this.lanProbeText = '配对响应超时';
          this.scheduleReconnect();
        }, 5000);
      }
    } catch (error) {
      this.connectionState = ConnectionState.DISCONNECTED; this.lanProbeText = '⚠️ 连接失败';
      this.scheduleReconnect();
    } finally {
      this.connectionBusy = false;
    }
  }

  private updateFocusFromDetection(): void {
    if (this.demoMode) { return; }
    const fresh: boolean = this.isCameraActive && this.cameraPreviewReady && this.lastDetectionTime > 0
      && systemDateTime.getTime() - this.lastDetectionTime <= 5000;
    if (!fresh) {
      this.lastAiSignal = DetectionSignal.UNKNOWN;
      this.lastAiConfidence = 0;
      this.lastAiReasoning = '等待有效画面，成长暂停';
      this.focusDetector.reset();
    }
    const evidenceId: number = this.lastAiConfidence > 0 ? this.lastEvidenceId : 0;
    this.focusState = this.focusDetector.nextState(fresh ? this.detectionSignal : DetectionSignal.UNKNOWN, evidenceId);
    this.abnormalStableSeconds = this.focusState === FocusState.DISTRACTED || this.focusState === FocusState.AWAY ? this.abnormalStableSeconds + 1 : 0;
    const reminder: string = this.reminderService.nextReminder(this.focusState);
    if (reminder.length > 0) {
      this.reminderText = reminder; this.reminderCount += 1; this.generateAiReminder();
      this.enqueueSyncMessage(MessageCodec.encodeAbnormalEvent('client-demo', this.currentSessionId, this.detectionSignal, this.focusState, this.abnormalStableSeconds, this.reminderCount));
    }
  }

  private updateDemoReminder(): void {
    if (this.focusState === FocusState.DISTRACTED) {
      this.demoDistractedTime += 1;
      if (this.demoDistractedTime >= 3) {
        this.demoDistractedTime = 0;
        this.generateAiReminder();
      }
    } else {
      this.demoDistractedTime = 0;
    }
  }

  private async generateAiReminder(): Promise<void> {
    const sessionId: string = this.currentSessionId;
    const focusState: string = this.focusState;
    const generation: number = ++this.reminderGeneration;
    const aiMsg: string = await ClientAiService.generateReminder(
      this.focusState,
      Math.floor((this.totalSeconds - this.remainSeconds) / 60)
    );
    if (this.pageActive && this.isRunning && this.currentSessionId === sessionId
        && generation === this.reminderGeneration && this.focusState === focusState
        && !aiMsg.startsWith('err_') && !aiMsg.startsWith('http_') && aiMsg.length > 0) {
      this.reminderText = '🤖 ' + aiMsg;
      this.aiReminderText = this.reminderText;
      this.playAiReminder(aiMsg);
    }
  }

  private async playAiReminder(text: string): Promise<void> {
    const now: number = systemDateTime.getTime();
    if (now - this.lastReminderTime < 30000) {
      return;
    }
    this.lastReminderTime = now;
    this.ttsService.setServerUrl(this.voiceServerUrl());
    const spoken: boolean = await this.ttsService.speak(text);
    if (!spoken && this.pageActive && this.isRunning) { this.voiceStatusText = '语音播报暂不可用，文字提醒仍有效'; }
  }

  private async prepareCameraForSession(): Promise<void> {
    try {
      const manager = abilityAccessCtrl.createAtManager();
      const result: PermissionRequestResult = await manager.requestPermissionsFromUser(this.abilityContext, ['ohos.permission.CAMERA', 'ohos.permission.MICROPHONE']);
      this.cameraPermissionReady = result.authResults.length > 0 && result.authResults[0] === 0;
      this.micPermissionReady = result.authResults.length > 1 && result.authResults[1] === 0;
      this.cameraPreviewReady = false; this.cameraPreviewStarting = false;
      if (this.cameraPermissionReady && this.isCameraActive) { this.startCameraPreview(); }
    } catch (error) {
      this.cameraPermissionReady = false; this.cameraPreviewReady = false; this.cameraPreviewStarting = false;
    }
  }

  private async startCameraPreview(): Promise<void> {
    if (this.cameraPreviewStarting || this.demoMode || !this.isRunning || !this.isCameraActive) { return; }
    const generation: number = this.cameraStartGeneration;
    if (!this.cameraPermissionReady) { this.cameraPreviewReady = false; this.cameraPreviewStarting = false; return; }
    try {
      this.cameraPreviewStarting = true;
      if (this.cameraSurfaceId.length === 0) { this.cameraSurfaceId = this.xComponentController.getXComponentSurfaceId(); }
      if (this.cameraSurfaceId.length === 0) { this.cameraPreviewReady = false; this.cameraPreviewStarting = false; return; }
      const statusText: string = await this.cameraPreviewService.startPreview(this.abilityContext, this.cameraSurfaceId, (r: CameraDetectionResult) => {
        if (!this.isRunning || this.demoMode || generation !== this.cameraStartGeneration) { return; }
        this.detectionSignal = r.signal;
        this.lastDetectionTime = systemDateTime.getTime();
        this.lastEvidenceId = r.evidenceId;
        this.lastAiSignal = r.aiSignal ?? DetectionSignal.UNKNOWN;
        this.lastAiConfidence = r.aiConfidence ?? 0;
        this.lastAiReasoning = r.aiReasoning ?? '等待有效视觉证据';
      });
      if (generation !== this.cameraStartGeneration) { return; }
      console.info('[FocusCam] preview result: ' + statusText);
      this.cameraPreviewReady = statusText.includes('started'); this.cameraPreviewStarting = false;
    } catch (error) {
      if (generation !== this.cameraStartGeneration) { return; }
      console.info('[FocusCam] preview failed: ' + String(error));
      this.cameraPreviewReady = false; this.cameraPreviewStarting = false;
    }
  }

  private stopCameraPreview(): void {
    this.cameraStartGeneration += 1;
    this.detectionSignal = DetectionSignal.UNKNOWN;
    this.lastDetectionTime = 0;
    this.lastEvidenceId = 0;
    this.lastAiSignal = '';
    this.lastAiConfidence = 0;
    this.lastAiReasoning = '';
    this.cameraPreviewReady = false; this.cameraPreviewStarting = false; this.cameraPreviewService.stopPreview();
  }

  private receiveSocketPacket(messageText: string): void {
    const type: string = this.getPacketType(messageText);
    if (type === MessageType.REGISTER_ACK) {
      const ack = MessageCodec.decodeRegisterAck(messageText);
      if (this.uartLinkMode) {
        console.info(`[StudyUART] Pair reply valid=${ack !== null}, active=${this.pageActive}, matches=${ack?.payload.pairCode === this.pairCode.trim()}`);
      }
      if (ack === null || !this.pageActive || ack.payload.pairCode !== this.pairCode.trim()) { return; }
      this.clearConnectionTimers();
      this.connectionState = ack !== null && ack.payload.accepted ? ConnectionState.CONNECTED : ConnectionState.DISCONNECTED;
      this.lanProbeText = this.connectionState === ConnectionState.CONNECTED ? '✅ 连接成功' : '⚠️ 连接失败';
      BoardLinkSettings.setStatus('client', this.lanProbeText);
      if (this.connectionState === ConnectionState.CONNECTED) {
        this.reconnectAttempts = 0;
        if (this.currentSessionId.length > 0) {
          this.outboundQueue = [MessageCodec.encodeSessionStartWithId('client-demo', this.currentSessionId,
            this.taskName, this.totalSeconds, 0)];
          if (this.focusState !== FocusState.FINISHED) {
            this.outboundQueue.push(MessageCodec.encodeSessionControl('client-demo', this.currentSessionId,
              this.isRunning ? 'resume' : 'pause', this.remainSeconds));
          }
          this.updateStudyStateMessage();
        }
        this.flushOutboundQueue();
      } else {
        this.connectionWanted = false;
      }
    } else if (type === MessageType.HEALTH_WARNING) {
      this.handleHealthWarning(messageText);
    } else if (type === MessageType.SERVER_COMMAND) {
      this.handleServerCommand(messageText);
    } else if (type === MessageType.SESSION_FINISH) {
      const finished = MessageCodec.decodeSessionFinish(messageText);
      if (finished !== null && finished.payload.sessionId === this.currentSessionId) { this.finishTimer(); }
    }
  }

  private handleServerCommand(messageText: string): void {
    const message = MessageCodec.decodeServerCommand(messageText);
    if (message === null || message.payload.sessionId !== this.currentSessionId) { return; }
    const command: string = message.payload.command;
    if (command === 'pause') {
      this.pauseTimer();
    } else if (command === 'resume') {
      this.resumeTimer();
    } else if (command === 'reset') {
      this.resetTimer();
    }
  }

  private getPacketType(messageText: string): string {
    try {
      const obj: Object = JSON.parse(messageText);
      const record: Record<string, string> = obj as Record<string, string>;
      if (record.type !== undefined && record.type !== null) {
        return record.type;
      }
      return '';
    } catch (error) { return ''; }
  }

  private handleHealthWarning(messageText: string): void {
    const warning = MessageCodec.decodeHealthWarning(messageText);
    if (warning === null || warning.payload.sessionId !== this.currentSessionId || !this.isRunning) { return; }
    this.healthWarningMessage = warning.payload.message;
    this.healthWarningScore = warning.payload.healthScore;
    this.showHealthWarning = true; this.lanProbeText = '⚠️ ' + this.healthWarningMessage;
    this.warningSoundFailed = false;
    this.playWarningSound();
  }

  private async playWarningSound(): Promise<void> {
    const generation: number = ++this.warningSoundGeneration;
    let ownedRenderer: audio.AudioRenderer | null = null;
    try {
      await this.stopWarningSound();
      if (generation !== this.warningSoundGeneration || !this.showHealthWarning) { return; }
      if (this.warningAudioRenderer) { return; }

      const audioRenderer: audio.AudioRenderer = await audio.createAudioRenderer({
        streamInfo: {
          samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_44100,
          channels: audio.AudioChannel.CHANNEL_1,
          sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
          encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
        },
        rendererInfo: {
          usage: audio.StreamUsage.STREAM_USAGE_NOTIFICATION,
          rendererFlags: 0
        }
      } as audio.AudioRendererOptions);
      if (!this.showHealthWarning || generation !== this.warningSoundGeneration) { await audioRenderer.release(); return; }
      ownedRenderer = audioRenderer;
      this.warningAudioRenderer = audioRenderer;
      this.warningSoundFailed = false;

      // 每次生成 0.15 秒的缓冲循环写入，持续播放
      const sampleRate: number = 44100;
      const freq: number = 500;
      const chunkSamples: number = Math.floor(sampleRate * 0.15);
      const buf: ArrayBuffer = new ArrayBuffer(chunkSamples * 2);
      const view: DataView = new DataView(buf);
      for (let i: number = 0; i < chunkSamples; i++) {
        const val: number = Math.sin(2 * Math.PI * freq * i / sampleRate) * 20000;
        view.setInt16(i * 2, val, true);
      }

      await audioRenderer.start();

      // 循环写缓冲直到被 stop
      while (this.warningAudioRenderer === audioRenderer) {
        try {
          await audioRenderer.write(buf);
        } catch (_e) {
          throw new Error('warning audio write failed');
        }
      }
    } catch (_e) {
      if (generation === this.warningSoundGeneration && this.showHealthWarning) { this.warningSoundFailed = true; }
    } finally {
      if (ownedRenderer !== null && this.warningAudioRenderer === ownedRenderer) { await this.stopWarningSound(); }
    }
  }
  private async stopWarningSound(): Promise<void> {
    const r = this.warningAudioRenderer;
    this.warningAudioRenderer = null;
    if (r) {
      try { await r.stop(); } catch (_e) {}
      try { await r.release(); } catch (_e) {}
    }
  }

  private dismissHealthWarning(): void {
    this.warningSoundGeneration += 1;
    this.showHealthWarning = false; this.healthWarningMessage = ''; this.healthWarningScore = 0;
    this.stopWarningSound();
  }

  private async requestMicPermission(): Promise<boolean> {
    if (this.micPermissionReady) { return true; }
    try {
      const manager = abilityAccessCtrl.createAtManager();
      const result: PermissionRequestResult = await manager.requestPermissionsFromUser(
        this.abilityContext, ['ohos.permission.MICROPHONE']
      );
      this.micPermissionReady = result.authResults.length > 0 && result.authResults[0] === 0;
      return this.micPermissionReady;
    } catch (_error) {
      return false;
    }
  }

  private voiceServerUrl(): string {
    const address: string = this.sttAddress.trim().replace(/\/+$/, '');
    return /^https?:\/\//i.test(address) ? address : 'http://' + address + ':' + DEFAULT_STT_PORT;
  }

  private startVoiceHealthChecks(): void {
    this.stopVoiceHealthChecks();
    if (!this.pageActive) { return; }
    this.voiceHealthTimerId = setInterval(() => { this.refreshVoiceAvailability(); }, 30000) as number;
    this.refreshVoiceAvailability();
  }

  private stopVoiceHealthChecks(): void {
    if (this.voiceHealthTimerId >= 0) { clearInterval(this.voiceHealthTimerId); this.voiceHealthTimerId = -1; }
    this.voiceHealthGeneration += 1;
  }

  private async refreshVoiceAvailability(): Promise<void> {
    if (!this.pageActive || this.voiceHealthTimerId < 0) { return; }
    const generation: number = ++this.voiceHealthGeneration;
    if (this.sttAddress.trim().length === 0 || this.sttAddress.includes('YOUR_')) {
      this.voiceAvailability = 'unconfigured';
      return;
    }
    const url: string = this.voiceServerUrl();
    this.voiceAvailability = 'checking';
    let ready: boolean = false;
    try { ready = await this.voiceService.testConnection(url + '/asr'); } catch (_error) {}
    if (!this.pageActive || this.voiceHealthTimerId < 0 || generation !== this.voiceHealthGeneration
        || url !== this.voiceServerUrl()) { return; }
    this.voiceAvailability = ready ? 'ready' : 'unavailable';
  }

  private voiceAvailabilityText(): string {
    switch (this.voiceAvailability) {
      case 'ready': return '识别就绪';
      case 'unavailable': return '暂不可用';
      case 'unconfigured': return '未配置地址';
      default: return '检测中';
    }
  }

  private async startVoiceInput(): Promise<void> {
    if (this.isListening) {
      this.voiceService.stop();
      this.isListening = false;
      this.voiceStatusText = '';
      return;
    }

    const hasPermission: boolean = await this.requestMicPermission();
    if (!hasPermission) {
      this.voiceStatusText = '需要麦克风权限';
      return;
    }

    if (this.voiceService.getMode() === 'unavailable') {
      await this.voiceService.init();
    }

    this.voiceMode = this.voiceService.getMode();

    const sttUrl: string = this.voiceServerUrl() + '/asr';

    // 先测连通性
    const reachable: boolean = await this.voiceService.testConnection(sttUrl);
    if (!reachable) {
      this.voiceStatusText = '无法连接语音服务，请检查网络连接';
      setTimeout(() => { this.voiceStatusText = ''; }, 4000);
      return;
    }

    this.isListening = true;
    this.voiceStatusText = '正在聆听（再次点击结束）...';

    const started: boolean = await this.voiceService.start(
      sttUrl,
      (result: VoiceInputResult) => {
        if (result.isFinal) {
          this.isListening = false;
          this.voiceStatusText = '';
          if (result.text.length > 0) {
            this.chatInput = result.text;
            this.sendChatMessage();
          } else {
            this.voiceStatusText = '没听到你说话，请再说一次';
            setTimeout(() => { this.voiceStatusText = ''; }, 3000);
          }
        } else {
          this.voiceStatusText = `识别中: ${result.text}`;
          if (result.text.length > 0) {
            this.chatInput = result.text;
          }
        }
      },
      (error: string) => {
        this.isListening = false;
        this.voiceStatusText = error;
        setTimeout(() => { if (!this.isListening) { this.voiceStatusText = ''; } }, 3000);
      }
    );

    if (!started) {
      this.isListening = false;
      this.voiceStatusText = '语音启动失败';
    }
  }

  private sendChatMessage(): void {
    if (this.isAiThinking || !this.pageActive) { return; }
    const msg: string = this.chatInput.trim();
    if (msg.length === 0) { return; }
    this.chatMessages.push({ role: 'user', content: msg });
    this.chatInput = ''; this.isAiThinking = true; this.callAiChat();
  }

  private async callAiChat(): Promise<void> {
    if (this.chatMessages.length <= 0) { this.isAiThinking = false; return; }
    const last: ChatMessage = this.chatMessages[this.chatMessages.length - 1];
    if (!last?.content) { this.isAiThinking = false; return; }
    const response: string = await ClientAiService.chat(last.content, this.chatMessages);
    this.isAiThinking = false;
    if (!this.pageActive) { return; }
    const available: boolean = response.length > 0 && !response.startsWith('err_') && !response.startsWith('http_');
    this.chatMessages.push({ role: 'assistant', content: available ? response : 'AI服务暂时不可用，请稍后再试。' });
  }

  private getTaskProgress(): number {
    if (!this.isTaskPublished || this.totalSeconds <= 0) { return 0; }
    return Math.max(0, Math.min(100, Math.floor((this.totalSeconds - this.remainSeconds) / this.totalSeconds * 100)));
  }

  private plannedTimeText(): string {
    const minutes: number = Number(this.planMinutesText);
    return Number.isFinite(minutes) && minutes >= 1 / 60 && minutes <= 1440
        ? this.formatTime(Math.floor(minutes * 60)) : '—';
  }

  private observationSummary(): string {
    if (!this.isTaskPublished) { return '开始任务后启用学习观察'; }
    if (this.prepareSeconds > 0) { return '准备就绪后，请保持单人入镜'; }
    if (this.focusState === FocusState.FINISHED) { return '本轮任务已完成，成果由 B 端汇总'; }
    if (this.focusState === FocusState.PAUSED) { return '观察已暂停，继续学习后重新采样'; }
    if (this.demoMode) { return '演示输入，不代表实际识别结果'; }
    if (!this.cameraPreviewReady) { return this.getCameraText() || '等待相机画面'; }
    if (this.focusState === FocusState.IDLE) { return '证据不足，暂不判断学习状态'; }
    return this.lastAiReasoning || this.getAiSignalText();
  }

  build(): void {
    Stack() {
      // 深色森林背景 / 四季背景
      Stack() {
        if (this.isTaskPublished && this.prepareSeconds === 0) {
          Image(this.seasonImage)
            .objectFit(ImageFit.Cover)
            .width('100%').height('100%')
            .opacity(0.78)
        }
        Column()
          .width('100%').height('100%')
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: [['#132a1a', 0], ['#163822', 0.25], ['#1a4a2e', 0.55], ['#2d6a4f', 1]]
          })
          .opacity(this.isTaskPublished && this.prepareSeconds === 0 ? 0.55 : 1)
      }
      .width('100%').height('100%')
      .zIndex(1)

      Scroll() {
        Column({ space: 14 }) {
          // — 顶部状态栏 —
          Row() {
            Button('<')
              .height(34).width(40)
              .fontSize(16).fontColor('#FFFFFF')
              .backgroundColor('rgba(255,255,255,0.18)')
              .borderRadius(17)
              .padding({ left: 0, right: 3 })
              .onClick(() => { router.back(); })
            Blank()
            Text('观察者节点')
              .fontSize(18).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
            Blank()
            Row()
              .width(34).height(34)
          }
          .width('100%').alignItems(VerticalAlign.Center).padding({ left: 16, right: 16 })

          // — 任务时间进度 —
          Column({ space: 6 }) {
            Stack({ alignContent: Alignment.Center }) {
              Progress({ value: this.getTaskProgress(), total: 100, type: ProgressType.Ring })
                .width(100).height(100)
                .style({ strokeWidth: 8 })
                .color(this.focusState === FocusState.FOCUSED ? '#4ADE80' : this.focusState === FocusState.DISTRACTED ? '#F59E0B' : '#9CA3AF')
              Text(this.isTaskPublished ? `${this.getTaskProgress()}%` : '待开始')
                .fontSize(22).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
            }
            .width(100).height(100)
            Text('任务进度')
              .fontSize(12).fontColor('rgba(255,255,255,0.65)')

            if (this.isTaskPublished) {
              Text(this.formatTime(this.remainSeconds))
                .fontSize(36).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
              Text(this.getSessionText())
                .fontSize(14).fontColor('rgba(255,255,255,0.65)')
            }
          }
          .width('100%').alignItems(HorizontalAlign.Center).padding({ top: 8, bottom: 8 })

          if (this.isTaskPublished && this.connectionState !== ConnectionState.CONNECTED) {
            Row({ space: 8 }) {
              Text(this.getConnectionText()).fontSize(12).fontColor('#FCD34D').layoutWeight(1)
              Button('重新连接').height(32).fontSize(12).fontColor('#FFFFFF')
                .backgroundColor('rgba(255,255,255,0.16)')
                .enabled(!this.connectionBusy)
                .onClick(() => { this.reconnectAttempts = 0; this.connectServer(); })
            }.width('90%')
          }

          // — 任务设置卡片 (glassmorphism) —
          Column({ space: 10 }) {
            TextInput({ text: this.taskName, placeholder: '当前任务' })
              .height(42).borderRadius(10).backgroundColor('rgba(255,255,255,0.18)')
              .placeholderColor('rgba(255,255,255,0.4)').fontColor('#FFFFFF')
              .padding({ left: 14 })
              .enabled(!this.isTaskPublished)
              .onChange((v: string) => { this.taskName = v; })

            TextInput({ text: this.planMinutesText, placeholder: '专注分钟数' })
              .height(42).borderRadius(10).backgroundColor('rgba(255,255,255,0.18)')
              .placeholderColor('rgba(255,255,255,0.4)').fontColor('#FFFFFF')
              .padding({ left: 14 })
              .enabled(!this.isTaskPublished)
              .onChange((v: string) => { this.planMinutesText = v; })

            if (!this.isTaskPublished) {
              Text('计划时长：' + this.plannedTimeText()).fontSize(12).fontColor('rgba(255,255,255,0.65)')
            }

            Button('🌱 播种')
              .width('100%').height(42).borderRadius(10)
              .backgroundColor('rgba(74,222,128,0.3)').fontColor('#4ADE80').fontSize(15).fontWeight(FontWeight.Medium)
              .enabled(!this.isTaskPublished)
              .onClick(() => { this.publishTask(); })
          }
          .width('90%').padding(16).borderRadius(16)
          .backgroundColor('rgba(255,255,255,0.12)')
          .border({ width: 1, color: 'rgba(74,222,128,0.2)' })

          // — 控制 + XComponent —
          if (this.isTaskPublished) {
            Stack() {
              XComponent({ id: 'focusCameraPreview', type: XComponentType.SURFACE, controller: this.xComponentController })
                .width('100%').height('100%')
                .onLoad(() => {
                  this.cameraSurfaceId = this.xComponentController.getXComponentSurfaceId();
                  if (this.isCameraActive && !this.cameraPreviewReady) { this.startCameraPreview(); }
                })
              if (!this.cameraPreviewReady || this.demoMode) {
                Column() {
                  Text(this.demoMode ? '演示输入 · 非实际识别' : this.getCameraText() || '等待相机画面')
                    .fontSize(14).fontColor('rgba(255,255,255,0.65)').textAlign(TextAlign.Center)
                }.width('100%').height('100%').padding(12).justifyContent(FlexAlign.Center).backgroundColor('#132a1a')
              }
              // — 人脸检测指示 —
              if (this.cameraPreviewReady && !this.demoMode) {
                Row({ space: 4 }) {
                  Shape() {
                    Circle().width(8).height(8)
                      .fill(this.detectionSignal === DetectionSignal.NORMAL ? '#4ADE80' : '#9CA3AF')
                  }.width(8).height(8)
                  Text('视觉行为观察')
                    .fontSize(11).fontColor('rgba(255,255,255,0.8)')
                }.padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .backgroundColor('rgba(0,0,0,0.5)').borderRadius(6)
                  .position({ x: '1%', y: '1%' })

                // — AI 分析状态 —
                if (this.lastAiSignal.length > 0 && this.isRunning) {
                  Row({ space: 4 }) {
                    Text('AI')
                      .fontSize(10).fontColor('#A78BFA').fontWeight(FontWeight.Bold)
                    Text(this.getAiSignalText())
                      .fontSize(11).fontColor('rgba(255,255,255,0.8)')
                    Text('自评分 ' + this.lastAiConfidence.toFixed(2))
                      .fontSize(10).fontColor('rgba(255,255,255,0.5)')
                    if (this.lastAiReasoning.length > 0) {
                      Text(this.lastAiReasoning)
                        .fontSize(9).fontColor('rgba(255,255,255,0.4)')
                        .maxLines(3)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .width(170)
                    }
                  }.padding({ left: 8, right: 8, top: 4, bottom: 4 })
                    .backgroundColor('rgba(0,0,0,0.5)').borderRadius(6)
                    .position({ x: '1%', y: '10%' })
                }
              }
            }
            .width('90%').aspectRatio(16 / 9).borderRadius(14)
            .border({ width: 1, color: 'rgba(74,222,128,0.18)' })
            .clip(true)

            Text(this.observationSummary()).fontSize(12).fontColor('rgba(255,255,255,0.65)').width('90%')

            Row({ space: 10 }) {
              Button(this.focusState === FocusState.PAUSED ? '▶' : '⏸')
                .layoutWeight(1).height(42).borderRadius(10).fontSize(16)
                .fontColor('#FFFFFF')
                .backgroundColor(this.focusState === FocusState.PAUSED ? 'rgba(74,222,128,0.28)' : 'rgba(255,255,255,0.16)')
                .enabled(this.prepareSeconds === 0 && this.focusState !== FocusState.FINISHED)
                .onClick(() => { this.togglePauseResume(); })

              Button('↺')
                .layoutWeight(1).height(42).borderRadius(10).fontSize(16)
                .fontColor('#FFFFFF').backgroundColor('rgba(255,255,255,0.14)')
                .onClick(() => { this.resetTimer(); })
            }
            .width('90%')
          }

          // — 连接设置卡片 — 仅播种前
          if (!this.isTaskPublished) {
            Column({ space: 10 }) {
              Text('连接 B 板 · 森林核心')
                .fontSize(14).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
              Button('串口 / 星闪连接设置').width('100%').height(38).enabled(!this.isRunning)
                .onClick(() => { router.pushUrl({ url: 'pages/ClientSerialPage', params: { pairCode: this.pairCode } }).catch(() => {}); })
              Text(this.uartLinkMode ? '当前使用串口 / 星闪同步。设备路径和波特率在独立连接页面设置。' : '两块板接入同一 Wi-Fi。在 B 板开启 A/B 配对后，依次填写其 IP、端口和配对码。')
                .fontSize(12).fontColor('rgba(255,255,255,0.65)').lineHeight(18).width('100%')

              TextInput({ text: this.serverAddress, placeholder: 'B 板局域网 IP' })
                .enabled(!this.uartLinkMode)
                .height(40).borderRadius(8).backgroundColor('rgba(255,255,255,0.14)')
                .placeholderColor('rgba(255,255,255,0.4)').fontColor('#FFFFFF').padding({ left: 12 })
                .onChange((v: string) => { this.serverAddress = v; })

              TextInput({ text: this.serverPortText, placeholder: 'B 板端口（默认 9090）' })
                .enabled(!this.uartLinkMode)
                .height(40).borderRadius(8).backgroundColor('rgba(255,255,255,0.14)')
                .placeholderColor('rgba(255,255,255,0.4)').fontColor('#FFFFFF').padding({ left: 12 })
                .onChange((v: string) => { this.serverPortText = v; })

              TextInput({ text: this.pairCode, placeholder: 'B 板显示的四位配对码' })
                .height(40).borderRadius(8).backgroundColor('rgba(255,255,255,0.14)')
                .placeholderColor('rgba(255,255,255,0.4)').fontColor('#FFFFFF').padding({ left: 12 })
                .onChange((v: string) => { this.pairCode = v; })

              Button(this.uartLinkMode ? '重新连接串口' : '🔗 连接 B 板')
                .width('100%').height(42).borderRadius(10)
                .backgroundColor('rgba(134,239,172,0.2)').fontColor('#86EFAC').fontSize(14).fontWeight(FontWeight.Medium)
                .onClick(() => { this.reconnectAttempts = 0; this.connectServer(); })

              Text(this.lanProbeText || this.getConnectionText())
                .fontSize(12)
                .fontColor(this.connectionState === ConnectionState.CONNECTED ? '#4ADE80' : '#EF4444')

            }
            .width('90%').padding(16).borderRadius(16)
            .backgroundColor('rgba(255,255,255,0.12)')
            .border({ width: 1, color: 'rgba(134,239,172,0.15)' })
          }

          Column({ space: 8 }) {
            Row({ space: 8 }) {
              Text('🎙 云端语音').fontSize(14).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
              Blank()
              Text(this.voiceAvailabilityText()).fontSize(12)
                .fontColor(this.voiceAvailability === 'ready' ? '#4ADE80' : this.voiceAvailability === 'unavailable' ? '#FCA5A5' : '#FCD34D')
              Button(this.showVoiceSettings ? '收起' : '设置').height(30).fontSize(11)
                .fontColor('#FFFFFF').backgroundColor('rgba(255,255,255,0.14)')
                .enabled(!this.isTaskPublished)
                .onClick(() => { this.showVoiceSettings = !this.showVoiceSettings; })
            }.width('100%')
            Text('联网后自动使用，无需手动连接；识别状态每 30 秒刷新。')
              .fontSize(12).fontColor('rgba(255,255,255,0.65)').lineHeight(18).width('100%')
            if (this.showVoiceSettings && !this.isTaskPublished) {
              TextInput({ text: this.sttAddress, placeholder: '语音服务地址（支持 HTTPS）' })
                .height(40).borderRadius(8).backgroundColor('rgba(255,255,255,0.14)')
                .placeholderColor('rgba(255,255,255,0.4)').fontColor('#FFFFFF').padding({ left: 12 })
                .onChange((v: string) => {
                  this.sttAddress = v;
                  this.voiceHealthGeneration += 1;
                  this.voiceAvailability = 'checking';
                })
                .onBlur(() => { this.refreshVoiceAvailability(); })
            }
          }
          .width('90%').padding(14).borderRadius(16)
          .backgroundColor('rgba(255,255,255,0.12)')
          .border({ width: 1, color: 'rgba(134,239,172,0.15)' })

          // — 演示模式 (仅在有任务时) —
          if (this.isTaskPublished) {
            Column({ space: 10 }) {
              Row({ space: 6 }) {
                Text('演示模式').fontSize(14).fontWeight(FontWeight.Bold).fontColor('rgba(255,255,255,0.75)')
                Blank()
                Text(this.demoMode ? '● 已开启' : '○ 已关闭')
                  .fontSize(11).fontColor(this.demoMode ? '#4ADE80' : 'rgba(255,255,255,0.45)')
              }.width('100%')

              Button(this.demoMode ? '关闭演示' : '开启演示')
                .height(36).width('100%').fontSize(13).borderRadius(8)
                .fontColor('#FFFFFF')
                .backgroundColor(this.demoMode ? 'rgba(239,68,68,0.25)' : 'rgba(255,255,255,0.14)')
                .enabled(this.isRunning)
                .onClick(() => {
                  this.demoMode = !this.demoMode;
                  if (this.demoMode) {
                    this.stopCameraPreview();
                    this.focusState = FocusState.FOCUSED;
                    this.detectionSignal = DetectionSignal.NORMAL;
                  } else {
                    this.focusState = FocusState.IDLE;
                    this.detectionSignal = DetectionSignal.UNKNOWN;
                    this.focusDetector.reset();
                    if (this.isRunning && this.isCameraActive) { this.startCameraPreview(); }
                  }
                })

              if (this.demoMode && this.isRunning) {
                Divider().color('rgba(255,255,255,0.12)').strokeWidth(0.5)
                Row({ space: 8 }) {
                  Button('📖').height(48).layoutWeight(1).backgroundColor(this.focusState === FocusState.FOCUSED ? 'rgba(74,222,128,0.28)' : 'rgba(255,255,255,0.1)').borderRadius(10).onClick(() => { this.focusState = FocusState.FOCUSED; this.detectionSignal = DetectionSignal.NORMAL; })
                  Button('📱').height(48).layoutWeight(1).backgroundColor(this.focusState === FocusState.DISTRACTED ? 'rgba(245,158,11,0.28)' : 'rgba(255,255,255,0.1)').borderRadius(10).onClick(() => { this.focusState = FocusState.DISTRACTED; this.detectionSignal = DetectionSignal.DISTRACTED; })
                  Button('💭').height(48).layoutWeight(1).backgroundColor(this.focusState === FocusState.IDLE ? 'rgba(156,163,175,0.28)' : 'rgba(255,255,255,0.1)').borderRadius(10).onClick(() => { this.focusState = FocusState.IDLE; this.detectionSignal = DetectionSignal.IDLE; })
                  Button('🚶').height(48).layoutWeight(1).backgroundColor(this.focusState === FocusState.AWAY ? 'rgba(239,68,68,0.28)' : 'rgba(255,255,255,0.1)').borderRadius(10).onClick(() => { this.focusState = FocusState.AWAY; this.detectionSignal = DetectionSignal.NO_FACE; })
                }.width('100%')
              }
            }
            .width('90%').padding(14).borderRadius(16)
            .backgroundColor('rgba(255,255,255,0.08)')
            .border({ width: 1, color: 'rgba(255,255,255,0.1)' })
          }

          // — 提醒 —
          if (this.reminderText.length > 0) {
            Column({ space: 4 }) {
              Text(this.reminderText).fontSize(13).fontColor('#FCD34D')
            }
            .width('90%').padding(12).borderRadius(12)
            .backgroundColor('rgba(252,211,77,0.12)')
          }

          // — AI 对话 —
          if (this.isTaskPublished) {
            Column({ space: 10 }) {
              Row({ space: 6 }) {
                Text('🤖 AI 助手').fontSize(14).fontColor('rgba(255,255,255,0.75)')
                Blank()
                Button(this.showAiChat ? '收起' : '对话').height(28).fontSize(11)
                  .backgroundColor('rgba(255,255,255,0.14)').fontColor('rgba(255,255,255,0.65)').borderRadius(6)
                  .onClick(() => { this.showAiChat = !this.showAiChat; })
              }.width('100%')

              if (this.showAiChat) {
                Column() {
                  Scroll() {
                    Column({ space: 6 }) {
                      ForEach(this.chatMessages, (msg: ChatMessage) => {
                        Row() {
                          if (msg.role === 'assistant') {
                            Text('🤖 ' + msg.content).fontSize(13).fontColor('#E0E0E0')
                              .backgroundColor('rgba(74,222,128,0.15)').padding(10).borderRadius(10).layoutWeight(1)
                          } else {
                            Blank()
                            Text('👤 ' + msg.content).fontSize(13).fontColor('#FFFFFF')
                              .backgroundColor('rgba(96,165,250,0.15)').padding(10).borderRadius(10).layoutWeight(1)
                          }
                        }.width('100%')
                      }, (msg: ChatMessage, i: number) => msg.role + i)
                      if (this.isAiThinking) { Text('🤖 思考中...').fontSize(12).fontColor('rgba(255,255,255,0.45)') }
                    }.width('100%')
                  }.height(150).width('100%')

                  Row({ space: 6 }) {
                    TextInput({ text: this.chatInput, placeholder: '输入...' })
                      .layoutWeight(1).height(38).borderRadius(8).backgroundColor('rgba(255,255,255,0.14)')
                      .placeholderColor('rgba(255,255,255,0.4)').fontColor('#FFFFFF').padding({ left: 12 })
                      .onChange((v: string) => { this.chatInput = v; })
                    Button('🎤').height(38).width(42).fontSize(16)
                      .backgroundColor(this.isListening ? 'rgba(239,68,68,0.28)' : 'rgba(255,255,255,0.12)')
                      .fontColor(this.isListening ? '#EF4444' : '#FFFFFF').borderRadius(8)
                      .onClick(() => { this.startVoiceInput(); })
                    Button('发送').height(38).fontSize(12)
                      .backgroundColor('rgba(74,222,128,0.22)').fontColor('#4ADE80').borderRadius(8)
                      .enabled(!this.isAiThinking)
                      .onClick(() => { this.sendChatMessage(); })
                  }.width('100%')

                  if (this.voiceStatusText.length > 0) {
                    Text(this.voiceStatusText)
                      .fontSize(12).fontColor('rgba(251,191,36,0.95)')
                      .padding({ top: 4 })
                  }
                }.width('100%')
              }
            }
            .width('90%').padding(14).borderRadius(16)
            .backgroundColor('rgba(255,255,255,0.08)')
            .border({ width: 1, color: 'rgba(255,255,255,0.1)' })
          }

          Row().height(30)
        }
        .width('100%').alignItems(HorizontalAlign.Center)
      }
      .width('100%').height('100%').scrollable(ScrollDirection.Vertical)
      .edgeEffect(EdgeEffect.None)
      .zIndex(2)

      // — 健康警告遮罩（最顶层） —
      if (this.showHealthWarning) {
        Column() {
          Column({ space: 12 }) {
            Text('⚠️').fontSize(40)
            Text('树木健康警告').fontSize(18).fontWeight(FontWeight.Bold).fontColor('#FCA5A5')
            Text(this.healthWarningMessage).fontSize(14).fontColor('#E0E0E0').textAlign(TextAlign.Center)
            if (this.warningSoundFailed) {
              Text('🔇 喇叭没响').fontSize(12).fontColor('rgba(255,255,255,0.45)').textAlign(TextAlign.Center)
            }
            Row({ space: 12 }) {
              Button('我知道了').height(40).layoutWeight(1)
                .backgroundColor('rgba(239,68,68,0.28)').fontColor('#FCA5A5').borderRadius(10).fontSize(14)
                .onClick(() => { this.dismissHealthWarning(); })
            }.width('100%')
          }
          .width('80%').padding(20)
          .backgroundColor('rgba(15,30,15,0.95)').borderRadius(16)
          .border({ width: 1, color: 'rgba(239,68,68,0.3)' })
          .alignItems(HorizontalAlign.Center)
        }
        .width('100%').height('100%')
        .backgroundColor('rgba(0,0,0,0.6)')
        .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
        .onClick(() => { this.dismissHealthWarning(); })
        .zIndex(999)
      }
    }
    .width('100%')
    .height('100%')
  }
}
