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
import { TcpLanTransport } from '../sync/TcpLanTransport';
import { CameraDetectionResult, CameraPreviewService } from '../service/CameraPreviewService';
import { ClientAiService } from '../service/ClientAiService';
import { ChatMessage } from '../service/DeepSeekService';
import { VoiceInputService, VoiceInputResult, VoiceInputMode } from '../service/VoiceInputService';
import { audio } from '@kit.AudioKit';
import { TtsHttpService } from '../service/TtsHttpService';
import { DEFAULT_LAN_SERVER_ADDRESS, DEFAULT_STT_ADDRESS, DEFAULT_STT_PORT } from '../service/LocalDeploymentConfig';

import { StudyUiTheme as Ui } from '../view/StudyUiTheme';
import { BoardHeader } from '../view/BoardHeader';
import { BoardMetric } from '../view/BoardMetric';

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
  @State private showConnectionSettings: boolean = false;
  @State private showObservationDetails: boolean = false;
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
  private tcpTransport: TcpLanTransport = new TcpLanTransport();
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
    this.ttsService.setServerUrl('http://' + this.sttAddress + ':' + DEFAULT_STT_PORT);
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
      case FocusState.FOCUSED: return '学习中';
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
    this.enqueueSyncMessage(MessageCodec.encodeStudyState('client-demo', this.currentSessionId, this.messageSequence, this.focusState, this.remainSeconds, faceVisible));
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
    if (!result.ready) { this.connectionState = ConnectionState.DISCONNECTED; this.lanProbeText = '请检查IP、端口和四位配对码'; return; }
    this.connectionWanted = true;
    this.connectionBusy = true;
    this.connectionState = this.reconnectAttempts > 0 ? ConnectionState.RECONNECTING : ConnectionState.CONNECTING;
    try {
      await this.tcpTransport.connectClient(endpoint.host, endpoint.port, (msg: string) => { this.receiveSocketPacket(msg); },
        (text: string, connected?: boolean) => { this.handleTransportStatus(text, connected); });
      if (!this.pageActive) { this.tcpTransport.stopClient(); return; }
      this.lanProbeText = '正在校验配对码';
      const sent: boolean = await this.tcpTransport.sendFromClient(MessageCodec.encodeRegister('client-demo', this.serverAddress, code));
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
    }
    this.focusState = this.focusDetector.nextState(fresh ? this.detectionSignal : DetectionSignal.UNKNOWN, this.lastEvidenceId);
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
    this.ttsService.setServerUrl('http://' + this.sttAddress + ':' + DEFAULT_STT_PORT);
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
      if (ack === null || !this.pageActive || ack.payload.pairCode !== this.pairCode.trim()) { return; }
      this.clearConnectionTimers();
      this.connectionState = ack !== null && ack.payload.accepted ? ConnectionState.CONNECTED : ConnectionState.DISCONNECTED;
      this.lanProbeText = this.connectionState === ConnectionState.CONNECTED ? '✅ 连接成功' : '⚠️ 连接失败';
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

    const sttUrl: string = `http://${this.sttAddress}:${DEFAULT_STT_PORT}/asr`;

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
      Scroll() {
        Column({ space: 16 }) {
          BoardHeader({ role: 'A', title: '学习观察端', subtitle: '设定任务 · 观察学习 · 及时提醒' })
          Row({ space: 8 }) {
            Text(this.getConnectionText()).fontSize(12).fontColor(this.connectionState === ConnectionState.CONNECTED ? Ui.ACCENT : Ui.AMBER)
            Blank()
            Text(this.demoMode ? '演示输入' : '单人学习').fontSize(12).fontColor(Ui.MUTED)
          }.width('100%')
          GridRow({ columns: { xs: 1, sm: 1, md: 12, lg: 12 }, gutter: 16 }) {
            GridCol({ span: { xs: 1, sm: 1, md: 7, lg: 8 } }) {
              Column({ space: 16 }) {
                Column({ space: 14 }) {
                  Text('CURRENT SESSION / 当前任务').fontSize(11).fontColor(Ui.ACCENT).letterSpacing(1)
                  Text(this.isTaskPublished ? this.taskName : '准备开始一段学习').fontSize(24).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
                  Row({ space: 14 }) {
                    Text(this.isTaskPublished ? this.formatTime(this.remainSeconds) : this.plannedTimeText()).fontSize(46).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
                      .layoutWeight(1).maxLines(1).minFontSize(28).maxFontSize(46)
                    Text(this.isTaskPublished ? this.getSessionText() : '等待开始').fontSize(15).fontColor(Ui.ACCENT)
                  }.width('100%')
                  Progress({ value: this.getTaskProgress(), total: 100, type: ProgressType.Linear }).width('100%').color(Ui.ACCENT)
                  Text(this.isTaskPublished ? `已完成 ${this.getTaskProgress()}% · ${this.getSessionText()}` : '填写学习任务，连接 B 端后同步成果。')
                    .fontSize(12).fontColor(Ui.MUTED)
                  if (this.isTaskPublished) {
                    Row({ space: 10 }) {
                      Button(this.focusState === FocusState.PAUSED ? '继续学习' : '暂停学习')
                        .layoutWeight(1).height(46).backgroundColor(Ui.PRIMARY).fontColor(Ui.TEXT)
                        .enabled(this.prepareSeconds === 0 && this.focusState !== FocusState.FINISHED)
                        .onClick(() => { this.togglePauseResume(); })
                      Button('重新设置').layoutWeight(1).height(46).backgroundColor(Ui.TILE).fontColor(Ui.TEXT)
                        .onClick(() => { this.resetTimer(); })
                    }.width('100%')
                  }
                }.width('100%').padding(20).borderRadius(20).backgroundColor(Ui.PANEL).alignItems(HorizontalAlign.Start)

                Column({ space: 12 }) {
                  Row() {
                    Text('学习观察').fontSize(18).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
                    Blank()
                    Text(this.isTaskPublished ? this.getFocusText() : '待开始').fontSize(13).fontColor(this.focusState === FocusState.FOCUSED ? Ui.ACCENT : Ui.MUTED)
                  }.width('100%')
                  Stack({ alignContent: Alignment.Center }) {
                    if (this.isTaskPublished) {
                      XComponent({ id: 'focusCameraPreview', type: XComponentType.SURFACE, controller: this.xComponentController })
                        .width('100%').height('100%').onLoad(() => {
                          this.cameraSurfaceId = this.xComponentController.getXComponentSurfaceId();
                          if (this.isCameraActive && !this.cameraPreviewReady) { this.startCameraPreview(); }
                        })
                    }
                    if (!this.cameraPreviewReady || this.demoMode) {
                      Column({ space: 10 }) {
                        Text(this.demoMode ? '演示观察' : '单人学习画面').fontSize(22).fontWeight(FontWeight.Medium).fontColor(Ui.TEXT)
                        Text(this.demoMode ? '状态由演示按钮输入' : this.isTaskPublished ? this.getCameraText() || '观察已暂停' : '开始任务后，在这里预览相机画面')
                          .fontSize(13).fontColor(Ui.MUTED).textAlign(TextAlign.Center)
                      }.padding(18).width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor(Ui.BACKGROUND)
                    }
                  }.width('100%').aspectRatio(16 / 9).backgroundColor(Ui.BACKGROUND).borderRadius(14).clip(true)
                  Text(this.observationSummary()).fontSize(14).fontColor(Ui.MUTED).lineHeight(22)
                  Text('待确认时不计成长；相机状态与学习状态分别显示。').fontSize(12).fontColor(Ui.MUTED)
                  Button(this.showObservationDetails ? '收起观察详情' : '查看观察详情').height(44).fontSize(12).backgroundColor(Ui.TILE).fontColor(Ui.TEXT)
                    .onClick(() => { this.showObservationDetails = !this.showObservationDetails; })
                  if (this.showObservationDetails) {
                    Text(this.demoMode ? '演示模式已开启' : this.lastAiSignal.length > 0 ? `最近一次：${this.getAiSignalText()} · 模型置信度 ${Math.round(this.lastAiConfidence * 100)}%` : '尚无有效分析结果')
                      .fontSize(12).fontColor(Ui.MUTED)
                    Text(`待同步 ${this.syncPendingCount} 条 · 已发送 ${this.syncSentCount} 条`).fontSize(12).fontColor(Ui.MUTED)
                    Button(this.demoMode ? '退出演示输入' : '使用演示输入').height(44).backgroundColor(Ui.TILE).fontColor(Ui.AMBER)
                      .enabled(this.isTaskPublished && this.isRunning).onClick(() => {
                        this.demoMode = !this.demoMode;
                        if (this.demoMode) {
                          this.stopCameraPreview(); this.focusState = FocusState.FOCUSED; this.detectionSignal = DetectionSignal.NORMAL;
                        } else {
                          this.focusState = FocusState.IDLE; this.detectionSignal = DetectionSignal.UNKNOWN; this.focusDetector.reset();
                          if (this.isRunning && this.isCameraActive) { this.startCameraPreview(); }
                        }
                      })
                    if (this.demoMode) {
                      Row({ space: 6 }) {
                        Button('学习').height(44).layoutWeight(1).backgroundColor(Ui.PRIMARY).fontColor(Ui.TEXT).enabled(this.isRunning)
                          .onClick(() => { this.focusState = FocusState.FOCUSED; this.detectionSignal = DetectionSignal.NORMAL; })
                        Button('偏离').height(44).layoutWeight(1).backgroundColor(Ui.TILE).fontColor(Ui.TEXT).enabled(this.isRunning)
                          .onClick(() => { this.focusState = FocusState.DISTRACTED; this.detectionSignal = DetectionSignal.DISTRACTED; })
                        Button('待确认').height(44).layoutWeight(1).backgroundColor(Ui.TILE).fontColor(Ui.TEXT).enabled(this.isRunning)
                          .onClick(() => { this.focusState = FocusState.IDLE; this.detectionSignal = DetectionSignal.IDLE; })
                        Button('离席').height(44).layoutWeight(1).backgroundColor(Ui.TILE).fontColor(Ui.TEXT).enabled(this.isRunning)
                          .onClick(() => { this.focusState = FocusState.AWAY; this.detectionSignal = DetectionSignal.NO_FACE; })
                      }.width('100%')
                    }
                  }
                }.width('100%').padding(20).borderRadius(20).backgroundColor(Ui.PANEL).alignItems(HorizontalAlign.Start)
              }.width('100%').margin({ bottom: 16 })
            }
            GridCol({ span: { xs: 1, sm: 1, md: 5, lg: 4 } }) {
              Column({ space: 16 }) {
                if (!this.isTaskPublished) {
                  Column({ space: 12 }) {
                    Text('设定学习任务').fontSize(18).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
                    Text('任务名称').fontSize(12).fontColor(Ui.MUTED)
                    TextInput({ text: this.taskName, placeholder: '例如：阅读一章专业书' }).height(46).maxLength(100)
                      .backgroundColor(Ui.TILE).fontColor(Ui.TEXT).placeholderColor(Ui.MUTED).borderRadius(12)
                      .onChange((value: string) => { this.taskName = value; })
                    Text('计划时长 / 分钟').fontSize(12).fontColor(Ui.MUTED)
                    TextInput({ text: this.planMinutesText, placeholder: '25' }).height(46).type(InputType.Number)
                      .backgroundColor(Ui.TILE).fontColor(Ui.TEXT).placeholderColor(Ui.MUTED).borderRadius(12)
                      .onChange((value: string) => { this.planMinutesText = value; })
                    Button('开始学习 · 播下种子').width('100%').height(48).backgroundColor(Ui.PRIMARY).fontColor(Ui.TEXT)
                      .onClick(() => { this.publishTask(); })
                    Text('开始后有 5 秒准备时间；证据不足时显示待确认。').fontSize(12).fontColor(Ui.MUTED)
                  }.width('100%').padding(20).borderRadius(20).backgroundColor(Ui.PANEL).alignItems(HorizontalAlign.Start)
                } else {
                  BoardMetric({ label: '本轮计划', value: this.formatTime(this.totalSeconds), note: '成果在 B 端持续记录' })
                }
                Column({ space: 12 }) {
                  Row() {
                    Text('连接 B 森林端').fontSize(17).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
                    Blank()
                    Button(this.showConnectionSettings ? '收起' : '设置').height(44).fontSize(12).backgroundColor(Ui.TILE).fontColor(Ui.TEXT)
                      .onClick(() => { this.showConnectionSettings = !this.showConnectionSettings; })
                  }.width('100%')
                  Text(this.getConnectionText()).fontSize(13).fontColor(this.connectionState === ConnectionState.CONNECTED ? Ui.ACCENT : Ui.AMBER)
                  if (this.showConnectionSettings && !this.isTaskPublished) {
                    Text('B 端局域网地址').fontSize(12).fontColor(Ui.MUTED)
                    TextInput({ text: this.serverAddress, placeholder: 'B 端局域网 IP' }).height(44).backgroundColor(Ui.TILE).fontColor(Ui.TEXT).placeholderColor(Ui.MUTED)
                      .onChange((value: string) => { this.serverAddress = value; })
                    Text('通信端口').fontSize(12).fontColor(Ui.MUTED)
                    TextInput({ text: this.serverPortText, placeholder: 'B 端端口' }).height(44).backgroundColor(Ui.TILE).fontColor(Ui.TEXT).placeholderColor(Ui.MUTED)
                      .onChange((value: string) => { this.serverPortText = value; })
                    Text('配对码').fontSize(12).fontColor(Ui.MUTED)
                    TextInput({ text: this.pairCode, placeholder: 'B 端显示的配对码' }).height(44).backgroundColor(Ui.TILE).fontColor(Ui.TEXT).placeholderColor(Ui.MUTED)
                      .onChange((value: string) => { this.pairCode = value; })
                    Text('语音服务地址').fontSize(12).fontColor(Ui.MUTED)
                    TextInput({ text: this.sttAddress, placeholder: '语音服务 IP' }).height(44).backgroundColor(Ui.TILE).fontColor(Ui.TEXT).placeholderColor(Ui.MUTED)
                      .onChange((value: string) => { this.sttAddress = value; })
                  }
                  Button(this.connectionState === ConnectionState.CONNECTED ? 'B 端已连接' : '连接森林终端').width('100%').height(44)
                    .backgroundColor(Ui.TILE).fontColor(Ui.TEXT).enabled(!this.connectionBusy && this.connectionState !== ConnectionState.CONNECTED)
                    .onClick(() => { this.reconnectAttempts = 0; this.connectServer(); })
                  if (this.lanProbeText.length > 0) { Text(this.lanProbeText).fontSize(12).fontColor(Ui.MUTED) }
                  if (this.showConnectionSettings && this.isTaskPublished) { Text('重新设置任务后可编辑连接参数。').fontSize(12).fontColor(Ui.MUTED) }
                }.width('100%').padding(20).borderRadius(20).backgroundColor(Ui.PANEL).alignItems(HorizontalAlign.Start)
                if (this.reminderText.length > 0) {
                  Text(this.reminderText).fontSize(14).fontColor(Ui.AMBER).width('100%').padding(16).borderRadius(14).backgroundColor(Ui.PANEL)
                }
                if (this.isTaskPublished) {
                  Column({ space: 12 }) {
                    Row() {
                      Text('学习陪伴助手').fontSize(17).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
                      Blank()
                      Button(this.showAiChat ? '收起' : '对话').height(44).fontSize(12).backgroundColor(Ui.TILE).fontColor(Ui.TEXT)
                        .onClick(() => { this.showAiChat = !this.showAiChat; })
                    }.width('100%')
                    if (this.showAiChat) {
                      Scroll() {
                        Column({ space: 10 }) {
                          ForEach(this.chatMessages, (message: ChatMessage) => {
                            Text((message.role === 'assistant' ? '助手：' : '我：') + message.content)
                              .fontSize(14).fontColor(Ui.TEXT).padding(12).width('100%').borderRadius(12).backgroundColor(Ui.TILE)
                          }, (message: ChatMessage, index: number) => message.role + index)
                          if (this.isAiThinking) { Text('正在整理回答…').fontSize(12).fontColor(Ui.MUTED) }
                        }.width('100%')
                      }.width('100%').height(180)
                      TextInput({ text: this.chatInput, placeholder: '说说你遇到的问题' }).height(44).backgroundColor(Ui.TILE).fontColor(Ui.TEXT).placeholderColor(Ui.MUTED)
                        .onChange((value: string) => { this.chatInput = value; })
                      Row({ space: 8 }) {
                        Button(this.isListening ? '结束录音' : '语音输入').height(44).layoutWeight(1).backgroundColor(Ui.TILE).fontColor(Ui.TEXT)
                          .onClick(() => { this.startVoiceInput(); })
                        Button('发送').height(44).layoutWeight(1).backgroundColor(Ui.PRIMARY).fontColor(Ui.TEXT).enabled(!this.isAiThinking)
                          .onClick(() => { this.sendChatMessage(); })
                      }.width('100%')
                      if (this.voiceStatusText.length > 0) { Text(this.voiceStatusText).fontSize(12).fontColor(Ui.AMBER) }
                    }
                  }.width('100%').padding(20).borderRadius(20).backgroundColor(Ui.PANEL).alignItems(HorizontalAlign.Start)
                }
              }.width('100%').margin({ bottom: 16 })
            }
          }.width('100%')
          Text('A 端观察学习 · B 端记录成长与环境反馈').fontSize(12).fontColor(Ui.MUTED).width('100%')
        }.width('100%').constraintSize({ maxWidth: 1240 }).padding(20).alignItems(HorizontalAlign.Start)
      }.width('100%').height('100%').edgeEffect(EdgeEffect.None)
      if (this.showHealthWarning) {
        Column() {
          Column({ space: 16 }) {
            Text('调整一下学习状态').fontSize(23).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
            Text(this.healthWarningMessage).fontSize(16).fontColor(Ui.MUTED).textAlign(TextAlign.Center)
            if (this.warningSoundFailed) { Text('声音提醒暂不可用，请查看屏幕提示。').fontSize(12).fontColor(Ui.AMBER) }
            Button('我知道了').width('100%').height(48).backgroundColor(Ui.PRIMARY).fontColor(Ui.TEXT)
              .onClick(() => { this.dismissHealthWarning(); })
          }.width('88%').constraintSize({ maxWidth: 460 }).padding(24).borderRadius(22).backgroundColor(Ui.PANEL)
        }.width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor('rgba(0,0,0,0.65)').zIndex(999)
      }
    }.width('100%').height('100%').backgroundColor(Ui.BACKGROUND)
  }
}
