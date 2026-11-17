import router from '@ohos.router';
import { systemDateTime } from '@kit.BasicServicesKit';
import { RewardLevel } from '../model/RewardLevel';
import { ConnectionState } from '../model/ConnectionState';
import { FocusState } from '../model/FocusState';
import { TreeGrowthService } from '../service/TreeGrowthService';
import { TreeMood } from '../model/TreeMood';
import { TreeStage } from '../model/TreeStage';
import { MessageCodec } from '../sync/MessageCodec';
import { RewardService } from '../service/RewardService';
import { ForestService } from '../service/ForestService';
import { SessionHistoryService } from '../service/SessionHistoryService';
import { TreeRecord } from '../model/TreeRecord';
import { ForestStoreCodec } from '../storage/ForestStoreCodec';
import { ForestState } from '../model/ForestState';
import { ForestSnapshot } from '../model/ForestSnapshot';
import { PairingService } from '../service/PairingService';
import { ReportService } from '../service/ReportService';
import { ForestVisualService } from '../service/ForestVisualService';
import { CloudSyncService } from '../service/CloudSyncService';
import { ClientAiService } from '../service/ClientAiService';
import { LanProbeService } from '../service/LanProbeService';
import { LanEndpoint } from '../model/LanEndpoint';
import { LanProbeResult } from '../model/LanProbeResult';
import { MessageType } from '../model/MessageType';
import { BoardTransport } from '../sync/BoardTransport';
import { BoardLinkSettings, BoardLinkConfig } from '../sync/BoardLinkSettings';
import { NetworkAddressService } from '../service/NetworkAddressService';
import { common } from '@kit.AbilityKit';
import { ForestLocalStore } from '../storage/ForestLocalStore';
import { StudyBridgeService } from '../service/StudyBridgeService';
import { StudyForestInput, StudyBridgeState } from '../model/StudyBridgeState';

@Entry
@Component
struct ServerPage {
  @State private connectionState: string = ConnectionState.WAITING;
  @State private pairCode: string = '4286';
  @State private listenPortText: string = '9090';
  @State private lanProbeText: string = '';
  @State private serverIpAddress: string = '';
  @State private serverIpStatusText: string = '服务端IP: 检测中...';
  @State private taskName: string = '等待任务';
  @State private planSeconds: number = 0;
  @State private remainSeconds: number = 0;
  @State private isTaskReceived: boolean = false;
  @State private isSessionRunning: boolean = false;
  @State private currentFocusState: string = FocusState.IDLE;
  @State private observationBuffer: boolean = false;
  @State private focusedSeconds: number = 0;
  @State private distractedSeconds: number = 0;
  @State private awaySeconds: number = 0;
  @State private unconfirmedSeconds: number = 0;
  @State private abnormalCount: number = 0;
  @State private growthScore: number = 0;
  @State private healthScore: number = 100;
  @State @Watch('onTreeStageChange') private treeStage: string = TreeStage.SEED;
  @State @Watch('onTreeMoodChange') private treeMood: string = TreeMood.HEALTHY;
  @State private ambientGlow1: number = 0.08;
  @State private ambientGlow2: number = 0.06;
  private treesPlantedInSession: number = 0;
  @State private sessionReportText: string = '';
  @State private connectedClientCount: number = 0;
  @State private isSessionFinished: boolean = false;
  @State private totalTrees: number = 0;
  @State private healthyTrees: number = 0;
  @State private witheredTrees: number = 0;
  @State private deadTrees: number = 0;
  @State private dormantTrees: number = 0;
  @State private totalForestFocusedSeconds: number = 0;
  @State private lastRewardText: string = '还没有树';
  @State private treeRecords: TreeRecord[] = [];
  @State private messageLogs: string[] = [];
  @State private currentSessionId: string = '';
  @State private lastSequence: number = 0;
  private lastStudyStateTime: number = 0;
  @State private forestSnapshotText: string = '';
  @State private cloudSyncText: string = '';
  @State private healthWarningText: string = '';
  @State private aiReportText: string = '';
  private sessionTimerId: number = -1;
  private sessionPaused: boolean = false;
  private forestRevision: number = 0;
  private pairedDeviceId: string = '';
  private abilityContext: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
  private animTimerId: number = -1;
  private animFrame: number = 0;
  private lastHealthWarningTime: number = 0;
  private warnedAt50: boolean = false;
  private warnedAt10: boolean = false;
  private prevHealthScore: number = 100;
  private everReachedBigTree: boolean = false;
  private isDormant: boolean = false;
  private dormantRecoveryFrame: number = -1;
  private bigTreeRecoveryFrame: number = -1;
  private tcpTransport: BoardTransport = new BoardTransport();
  @State private uartLinkMode: boolean = false;
  private boardLinkRevision: number = 0;
  private studyBridge: StudyBridgeService = new StudyBridgeService();
  private bridgePageActive: boolean = false;
  private bridgeUiGeneration: number = 0;
  @State private bridgeText: string = '环境联动未开启';
  @State private bridgeEnvironment: string = '等待环境数据';
  @State private bridgeReady: boolean = false;
  @State private bridgeLed: boolean | null = null;
  @State private bridgeFan: boolean | null = null;
  @State private bridgePump: boolean | null = null;
  @State private bridgeControlBusy: boolean = false;
  @State private isRestMode: boolean = false;
  private pixelTreeContext: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));

  aboutToAppear(): void {
    this.refreshServerIpAddress();
    this.startTreeAnimation();
    this.tryCloudLoad();
    this.bridgePageActive = true;
    this.bridgeUiGeneration += 1;
    this.bridgeControlBusy = false;
    this.studyBridge.start((): StudyForestInput => this.bridgeForestInput(), (state: StudyBridgeState | null, message: string) => {
      if (!this.bridgePageActive) { return; }
      this.bridgeText = message;
      this.bridgeReady = state !== null && state.connected && state.online;
      this.bridgeLed = state === null ? null : state.devices.led;
      this.bridgeFan = state === null ? null : state.devices.fan;
      this.bridgePump = state === null ? null : state.devices.pump;
      this.bridgeEnvironment = state !== null && state.sensorFresh && state.sensor !== null
          ? `${state.sensor.temp.toFixed(1)} ℃ · ${state.sensor.humi.toFixed(1)} %RH · ${Math.round(state.sensor.light)} Lux`
          : '等待有效环境数据';
    });
  }

  onPageShow(): void { this.applyBoardLinkSettings(); }

  private async applyBoardLinkSettings(): Promise<void> {
    const config: BoardLinkConfig = BoardLinkSettings.get('server');
    if (config.revision === this.boardLinkRevision) { return; }
    this.boardLinkRevision = config.revision;
    await this.tcpTransport.stopServer();
    if (!this.bridgePageActive || BoardLinkSettings.get('server').revision !== config.revision) { return; }
    this.uartLinkMode = config.mode === 'uart'; this.pairCode = config.pairCode;
    this.pairedDeviceId = ''; this.connectedClientCount = 0;
    this.connectionState = ConnectionState.WAITING; this.currentFocusState = FocusState.IDLE; this.lastStudyStateTime = 0;
    this.lanProbeText = config.enabled ? '准备等待配对' : '连接已断开';
    BoardLinkSettings.setStatus('server', this.lanProbeText);
    if (config.enabled) { await this.startLanProbe(); }
  }

  private bridgeForestInput(): StudyForestInput {
    let mode: string = this.isSessionFinished ? 'finished' : this.isRestMode ? 'rest'
        : this.isSessionRunning ? 'learning' : this.isTaskReceived ? 'paused' : 'idle';
    const focus: string = this.isSessionRunning
        ? this.currentFocusState === FocusState.FOCUSED ? 'learning' : this.currentFocusState === FocusState.DISTRACTED
            ? 'distracted' : this.currentFocusState === FocusState.AWAY ? 'away' : 'unknown'
        : 'unknown';
    const progress: number = this.planSeconds > 0 ? Math.max(0, Math.min(1, 1 - this.remainSeconds / this.planSeconds)) : 0;
    return { sessionId: this.currentSessionId || 'idle', mode: mode, focus: focus,
      totalTrees: this.totalTrees, healthyTrees: this.healthyTrees, dormantEvents: this.dormantTrees,
      growth: Math.max(0, Math.min(1, this.growthScore / 120)), health: this.healthScore, progress: progress };
  }

  private toggleRestMode(): void {
    if (this.isRestMode) {
      this.isRestMode = false;
    } else {
      if (this.isTaskReceived && !this.isSessionFinished) { this.sendServerCommand('pause'); }
      this.isRestMode = true;
    }
    this.studyBridge.refresh();
  }

  private async controlEnvironment(device: string, current: boolean | null): Promise<void> {
    if (!this.bridgeReady || current === null || this.bridgeControlBusy) { return; }
    const generation: number = this.bridgeUiGeneration;
    this.bridgeControlBusy = true;
    try {
      const message: string = await this.studyBridge.control(device, !current);
      if (this.bridgePageActive && generation === this.bridgeUiGeneration) { this.bridgeText = message; }
    } catch (_) {
      if (this.bridgePageActive && generation === this.bridgeUiGeneration) { this.bridgeText = '控制未确认，请检查环境连接'; }
    } finally {
      if (this.bridgePageActive && generation === this.bridgeUiGeneration) { this.bridgeControlBusy = false; }
    }
  }

  private async tryCloudLoad(): Promise<void> {
    const local: ForestSnapshot | null = ForestLocalStore.load(this.abilityContext);
    if (local !== null) {
      this.applyForestSnapshot(local);
      this.cloudSyncText = '💾 已恢复本地记录';
    }
    const revision: number = this.forestRevision;
    const connected: boolean = await CloudSyncService.checkConnection();
    if (revision !== this.forestRevision || this.isTaskReceived) { return; }
    if (connected) {
      this.cloudSyncText = '☁️ 云服务已连接';
      const data: ForestSnapshot | null = await CloudSyncService.loadFromCloud('server-demo');
      if (revision !== this.forestRevision || this.isTaskReceived) { return; }
      if (data !== null && (local === null || data.updatedAt > local.updatedAt)) {
        this.applyForestSnapshot(data);
        await ForestLocalStore.save(this.abilityContext, this.forestSnapshotText);
        this.cloudSyncText = '☁️ 云同步已恢复';
      }
    } else {
      this.cloudSyncText = local === null ? '☁️ 云服务未连接' : '💾 本地记录已恢复，云服务未连接';
    }
  }

  private applyForestSnapshot(snapshot: ForestSnapshot): void {
    this.totalTrees = snapshot.forestState.totalTrees;
    this.healthyTrees = snapshot.forestState.healthyTrees;
    this.witheredTrees = snapshot.forestState.witheredTrees;
    this.deadTrees = snapshot.forestState.deadTrees;
    this.dormantTrees = snapshot.forestState.dormantTrees;
    this.totalForestFocusedSeconds = snapshot.forestState.totalFocusedSeconds;
    this.treeRecords = snapshot.records;
    this.forestSnapshotText = JSON.stringify(snapshot);
    this.forestRevision += 1;
    if (this.totalTrees > 0) { this.lastRewardText = `🌲 已恢复 ${this.totalTrees} 棵树`; }
  }

  private startTreeAnimation(): void {
    this.drawPixelTree();
    this.animTimerId = setInterval(() => {
      this.animFrame = (this.animFrame + 1) % 600;
      // 更新氛围光斑
      const phase: number = this.animFrame * 0.025;
      this.ambientGlow1 = 0.06 + Math.sin(phase) * 0.03;
      this.ambientGlow2 = 0.05 + Math.sin(phase + 1.5) * 0.025;
      this.drawPixelTree();
    }, 16);
  }

  private stopTreeAnimation(): void {
    if (this.animTimerId >= 0) {
      clearInterval(this.animTimerId);
      this.animTimerId = -1;
    }
  }

  // ── UI 辅助方法 ──────────────────────────────────
  private getConnectionText(): string {
    return this.connectionState === ConnectionState.CONNECTED ? 'A 学习端已连接' : '等待 A 学习端连接';
  }

  private getTreeText(): string {
    if (this.isSessionFinished) { return '本次任务已结束'; }
    if (this.isTaskReceived && this.sessionPaused) { return '已暂停，成长暂停'; }
    if (this.isSessionRunning && this.currentFocusState === FocusState.IDLE) {
      return '🌱 等待有效判断，成长暂停';
    }
    if (this.isDormant) {
      return '💤 休眠中';
    }
    if (this.treeMood === TreeMood.DEAD) {
      return '💤 即将休眠';
    }
    if (this.treeMood === TreeMood.WITHERED) {
      return '🍂 树正在枯萎';
    }
    if (this.treeMood === TreeMood.DRY) {
      return '成长活力偏低，试着回到学习';
    }
    if (this.everReachedBigTree) {
      const stage: string = this.getTreeStageByGrowth();
      if (stage === TreeStage.BIG_TREE) {
        return '🏆 已长成大树';
      }
      return '🌱 继续生长中';
    }
    if (this.focusedSeconds > 0) {
      return '🌱 树正在生长';
    }
    return '🌰 等待种子';
  }

  private getCurrentStateText(): string {
    if (this.isSessionFinished) { return '状态: 已完成'; }
    if (this.isTaskReceived && this.sessionPaused) { return '状态: 已暂停'; }
    if (this.currentFocusState === FocusState.FOCUSED) {
      return this.observationBuffer ? '状态: 学习中（观察缓冲）' : '状态: 学习中';
    }
    if (this.currentFocusState === FocusState.DISTRACTED) {
      return '状态: 疑似偏离';
    }
    if (this.currentFocusState === FocusState.AWAY) {
      return '状态: 暂时离席';
    }
    return this.isSessionRunning ? '状态: 待确认（成长暂停）' : '状态: 等待任务';
  }

  private getTreeShapeText(): string {
    const stage: string = this.getTreeStageByGrowth();
    if (this.isDormant) {
      return '💤 休眠中';
    }
    if (this.bigTreeRecoveryFrame >= 0) {
      return '🌳 成长成果已保留';
    }
    if (stage === TreeStage.BIG_TREE) {
      return '🌲 大树';
    }
    if (stage === TreeStage.SMALL_TREE) {
      return '🌳 小树';
    }
    if (stage === TreeStage.SPROUT) {
      return '🌿 幼苗';
    }
    return '🌱 种子';
  }

  private getTreeColor(): string {
    if (this.isDormant) {
      return '#6B7280';
    }
    if (this.currentFocusState === FocusState.DISTRACTED) {
      return this.desaturateColor(this.baseLeafColor(), 0.3);
    }
    if (this.currentFocusState === FocusState.AWAY) {
      return this.desaturateColor(this.baseLeafColor(), 0.6);
    }
    return this.baseLeafColor();
  }

  private getLeafLightColor(): string {
    if (this.isDormant) {
      return '#9CA3AF';
    }
    const base = this.getTreeColor();
    return this.lightenColor(base, 0.3);
  }

  private getTrunkColor(): string {
    if (this.isDormant) {
      return '#78716C';
    }
    if (this.currentFocusState === FocusState.AWAY) {
      return '#78716C';
    }
    if (this.currentFocusState === FocusState.DISTRACTED) {
      return '#A16207';
    }
    return '#92400E';
  }

  private getGroundColor(): string {
    if (this.isDormant) {
      return '#6B7280';
    }
    if (this.treeMood === TreeMood.DEAD) {
      return '#57534E';
    }
    return '#78350F';
  }

  private getGroundLight(): string {
    if (this.isDormant) {
      return '#9CA3AF';
    }
    if (this.treeMood === TreeMood.DEAD) {
      return '#78716C';
    }
    return '#92400E';
  }

  private baseLeafColor(): string {
    switch (this.treeMood) {
      case TreeMood.HEALTHY:
        return '#4ADE80';
      case TreeMood.DRY:
        return '#A3E635';
      case TreeMood.WITHERED:
        return '#D97706';
      case TreeMood.DEAD:
        return '#78716C';
      default:
        return '#4ADE80';
    }
  }

  // ── 颜色工具 ──────────────────────────────────
  private desaturateColor(hex: string, amount: number): string {
    const r = parseInt(hex.slice(1, 3), 16);
    const g = parseInt(hex.slice(3, 5), 16);
    const b = parseInt(hex.slice(5, 7), 16);
    const gray = r * 0.299 + g * 0.587 + b * 0.114;
    const nr = Math.round(r + (gray - r) * amount);
    const ng = Math.round(g + (gray - g) * amount);
    const nb = Math.round(b + (gray - b) * amount);
    const rs: string = nr < 16 ? '0' + nr.toString(16) : nr.toString(16);
    const gs: string = ng < 16 ? '0' + ng.toString(16) : ng.toString(16);
    const bs: string = nb < 16 ? '0' + nb.toString(16) : nb.toString(16);
    return '#' + rs + gs + bs;
  }

  private lightenColor(hex: string, amount: number): string {
    const r = parseInt(hex.slice(1, 3), 16);
    const g = parseInt(hex.slice(3, 5), 16);
    const b = parseInt(hex.slice(5, 7), 16);
    const nr = Math.round(r + (255 - r) * amount);
    const ng = Math.round(g + (255 - g) * amount);
    const nb = Math.round(b + (255 - b) * amount);
    const rs: string = nr < 16 ? '0' + nr.toString(16) : nr.toString(16);
    const gs: string = ng < 16 ? '0' + ng.toString(16) : ng.toString(16);
    const bs: string = nb < 16 ? '0' + nb.toString(16) : nb.toString(16);
    return '#' + rs + gs + bs;
  }

  private darkenColor(hex: string, amount: number): string {
    const r = parseInt(hex.slice(1, 3), 16);
    const g = parseInt(hex.slice(3, 5), 16);
    const b = parseInt(hex.slice(5, 7), 16);
    const nr = Math.round(r * (1 - amount));
    const ng = Math.round(g * (1 - amount));
    const nb = Math.round(b * (1 - amount));
    const rs: string = nr < 16 ? '0' + nr.toString(16) : nr.toString(16);
    const gs: string = ng < 16 ? '0' + ng.toString(16) : ng.toString(16);
    const bs: string = nb < 16 ? '0' + nb.toString(16) : nb.toString(16);
    return '#' + rs + gs + bs;
  }

  private getShadowColor(): string {
    if (this.isDormant) return 'rgba(0,0,0,0.08)';
    if (this.treeMood === TreeMood.DEAD) return 'rgba(0,0,0,0.1)';
    return 'rgba(0,0,0,0.15)';
  }

  private static readonly MAX_GROWTH: number = 300;

  private breathPhase(): number {
    return Math.sin(this.animFrame * 0.0349) * 0.5 + 0.5;
  }

  private swayPhase(): number {
    if (this.currentFocusState === FocusState.DISTRACTED || this.currentFocusState === FocusState.AWAY) {
      return 0;
    }
    return Math.sin(this.animFrame * 0.0524);
  }

  private getHealthBarColor(): string {
    if (this.healthScore >= 80) return '#22C55E';
    if (this.healthScore >= 50) return '#A3E635';
    if (this.healthScore >= 10) return '#D97706';
    return '#78716C';
  }

  private getGrowthPercent(): number {
    return Math.min(this.growthScore / ServerPage.MAX_GROWTH * 100, 100);
  }

  private getHealthPercent(): number {
    return Math.min(this.healthScore, 100);
  }

  private getFocusStateBgColor(): string {
    if (this.currentFocusState === FocusState.FOCUSED) return '#DCFCE7';
    if (this.currentFocusState === FocusState.DISTRACTED) return '#FEF9C3';
    if (this.currentFocusState === FocusState.AWAY) return '#FEE2E2';
    return '#F3F4F6';
  }

  private getFocusStateDotColor(): string {
    if (this.currentFocusState === FocusState.FOCUSED) return '#16A34A';
    if (this.currentFocusState === FocusState.DISTRACTED) return '#CA8A04';
    if (this.currentFocusState === FocusState.AWAY) return '#DC2626';
    return '#78716C';
  }

  private getConnectionDotColor(): string {
    if (this.connectionState === ConnectionState.CONNECTED) return '#16A34A';
    if (this.connectionState === ConnectionState.DISCONNECTED) return '#DC2626';
    return '#EAB308';
  }

  // ── Canvas 绘制（卡通化、比赛展示风格）─────────────
  private drawPixelTree(): void {
    const ctx = this.pixelTreeContext;
    const size = 180;
    const p = 9;
    ctx.clearRect(0, 0, size, size);

    const trunkColor = this.getTrunkColor();
    const trunkLight = this.lightenColor(trunkColor, 0.3);
    const trunkDark = this.darkenColor(trunkColor, 0.2);
    const leafColor = this.getTreeColor();
    const leafLight = this.getLeafLightColor();
    const leafDark = this.darkenColor(leafColor, 0.25);
    const groundColor = this.getGroundColor();
    const groundLight = this.getGroundLight();
    const groundDark = this.darkenColor(groundColor, 0.3);
    const shadowColor = this.getShadowColor();
    const isDead = this.treeMood === TreeMood.DEAD;
    const isDormant = this.isDormant;
    const isAway = this.currentFocusState === FocusState.AWAY;
    const isFocus = this.currentFocusState === FocusState.FOCUSED;
    const isRecoveryGlow = this.bigTreeRecoveryFrame >= 0 &&
      (this.animFrame - this.bigTreeRecoveryFrame) < 90;

    const breath = (isDead || isDormant) ? 1.0 : 0.92 + this.breathPhase() * 0.16;
    const sway = isDormant ? 0 : this.swayPhase();

    const skyTop = isRecoveryGlow ? '#FEF3C7' :
      (isAway ? '#1E293B' : (isDormant ? '#64748B' : (isDead ? '#78716C' : '#0EA5E9')));
    const skyBottom = isRecoveryGlow ? '#FDE68A' :
      (isAway ? '#334155' : (isDormant ? '#94A3B8' : (isDead ? '#A8A29E' : '#BAE6FD')));
    for (let y = 0; y < 7; y++) {
      const t = y / 6;
      const r1 = parseInt(skyTop.slice(1, 3), 16);
      const g1 = parseInt(skyTop.slice(3, 5), 16);
      const b1 = parseInt(skyTop.slice(5, 7), 16);
      const r2 = parseInt(skyBottom.slice(1, 3), 16);
      const g2 = parseInt(skyBottom.slice(3, 5), 16);
      const b2 = parseInt(skyBottom.slice(5, 7), 16);
      const r = Math.round(r1 + (r2 - r1) * t);
      const g = Math.round(g1 + (g2 - g1) * t);
      const b = Math.round(b1 + (b2 - b1) * t);
      const rStr: string = r < 16 ? '0' + r.toString(16) : r.toString(16);
      const gStr: string = g < 16 ? '0' + g.toString(16) : g.toString(16);
      const bStr: string = b < 16 ? '0' + b.toString(16) : b.toString(16);
      ctx.fillStyle = '#' + rStr + gStr + bStr;
      ctx.fillRect(0, y * p, size, p);
    }

    if (isAway) {
      ctx.fillStyle = '#FDE68A';
      ctx.fillRect(13 * p, 2 * p, 3 * p, 2 * p);
      ctx.fillRect(14 * p, 3 * p, 3 * p, p);
      ctx.fillRect(14 * p, 1 * p, p, p);
      ctx.fillStyle = '#1E293B';
      ctx.fillRect(14 * p, 2 * p, p, p);
      ctx.fillRect(15 * p, 1 * p, p, p);
      ctx.fillRect(15 * p, 3 * p, p, p);
    } else if (!isDead && !isDormant) {
      const bright = Math.sin(this.animFrame * 0.08) > 0;
      ctx.fillStyle = bright ? '#FFFBEB' : '#A1A1AA';
      ctx.fillRect(2 * p + 3, 1 * p + 3, 3, 3);
      const bright2 = Math.sin(this.animFrame * 0.08 + 1) > 0;
      ctx.fillStyle = bright2 ? '#FFFBEB' : '#A1A1AA';
      ctx.fillRect(17 * p + 2, 2 * p + 2, 3, 3);
      ctx.fillStyle = '#FFFBEB';
      ctx.fillRect(7 * p + 2, 3 * p + 2, 2, 2);
      ctx.fillRect(14 * p + 2, 1 * p + 2, 2, 2);
      ctx.fillRect(4 * p + 2, 3 * p + 2, 2, 2);
      ctx.fillRect(12 * p + 2, 4 * p + 2, 2, 2);
    }

    ctx.fillStyle = shadowColor;
    ctx.fillRect(8 * p, 19 * p, 4 * p, p);

    if (isDormant) {
      ctx.fillStyle = '#A8A29E';
      ctx.fillRect(1 * p + 5, 18 * p + 6, 4, 2);
      ctx.fillRect(4 * p + 4, 19 * p + 4, 3, 2);
      ctx.fillRect(14 * p + 3, 18 * p + 7, 3, 1);
      ctx.fillRect(6 * p + 2, 18 * p + 3, 3, 2);
      ctx.fillRect(13 * p + 1, 19 * p + 2, 2, 1);
      ctx.fillRect(9 * p, 18 * p + 5, 2, 1);
    }

    if (isRecoveryGlow) {
      const glowAlpha = (1 - (this.animFrame - this.bigTreeRecoveryFrame) / 90) * 0.3;
      ctx.fillStyle = `rgba(253,230,138,${glowAlpha})`;
      ctx.fillRect(0, 0, size, size);
    }

    const drawPixel = (x: number, y: number, color: string, highlight: boolean = false): void => {
      ctx.fillStyle = color;
      ctx.fillRect(x * p, y * p, p, p);
      if (highlight) {
        ctx.fillStyle = 'rgba(255,255,255,0.25)';
        ctx.fillRect(x * p, y * p, p, 2);
        ctx.fillRect(x * p, y * p, 2, p);
      }
    };

    const drawPixelBreath = (x: number, y: number, color: string, highlight: boolean = false): void => {
      const px = x * p;
      const py = y * p;
      const s: number = Math.round(p * breath);
      const off: number = Math.round((p - s) / 2);
      ctx.fillStyle = color;
      ctx.fillRect(px + off, py + off, s, s);
      if (highlight) {
        ctx.fillStyle = 'rgba(255,255,255,0.25)';
        ctx.fillRect(px + off, py + off, s, 1);
        ctx.fillRect(px + off, py + off, 1, s);
      }
    };

    const currentStage: string = this.getTreeStageByGrowth();
    if (currentStage === TreeStage.SEED) {
      for (let i = 7; i <= 13; i++) {
        drawPixel(i, 18, groundDark);
        drawPixel(i, 19, groundColor);
      }
      for (let i = 8; i <= 12; i++) {
        drawPixel(i, 17, groundLight);
      }
      drawPixel(8, 18, groundLight);
      drawPixel(12, 18, groundLight);
      drawPixelBreath(9, 16, '#FBBF24');
      drawPixelBreath(10, 16, '#FCD34D');
      drawPixelBreath(11, 16, '#FBBF24');
      drawPixelBreath(10, 15, '#FDE68A');
      ctx.fillStyle = 'rgba(255,255,255,0.3)';
      ctx.fillRect(9 * p + 2, 15 * p + 2, 3, 3);
      if (!isDead) {
        const tipX = 10 + Math.round(sway * 0.3);
        drawPixel(tipX, 14, leafLight);
        drawPixel(tipX, 13, leafLight);
      }
      if (!isDead) {
        const leafOff = Math.round(sway * 0.5);
        drawPixel(8 + leafOff, 13, '#86EFAC');
        drawPixel(7 + leafOff, 13, '#4ADE80');
        drawPixel(12 - leafOff, 13, '#86EFAC');
        drawPixel(13 - leafOff, 13, '#4ADE80');
      }
    } else if (currentStage === TreeStage.SPROUT) {
      for (let i = 5; i <= 15; i++) {
        drawPixel(i, 19, groundColor);
      }
      for (let i = 6; i <= 14; i++) {
        drawPixel(i, 18, groundLight);
      }
      for (let i = 5; i <= 15; i++) {
        drawPixel(i, 17, '#65A30D');
      }
      drawPixel(7, 17, '#4D7C0F');
      drawPixel(13, 17, '#4D7C0F');
      drawPixel(5, 18, '#4D7C0F');
      drawPixel(15, 18, '#4D7C0F');
      drawPixelBreath(10, 18, trunkDark);
      drawPixelBreath(10, 17, trunkColor);
      drawPixelBreath(10, 16, trunkColor);
      drawPixelBreath(10, 15, trunkColor);
      drawPixelBreath(10, 14, trunkColor);
      const sway1 = Math.round(sway * 0.6);
      drawPixel(11 + sway1, 13, leafDark);
      drawPixel(12 + sway1, 13, leafColor);
      drawPixel(13 + sway1, 14, leafColor);
      drawPixel(12 + sway1, 12, leafLight);
      const sway2 = Math.round(sway * 0.5);
      drawPixel(9 - sway2, 13, leafDark);
      drawPixel(8 - sway2, 13, leafColor);
      drawPixel(7 - sway2, 14, leafColor);
      drawPixel(8 - sway2, 12, leafLight);
      const sway3 = Math.round(sway * 0.3);
      drawPixel(10 + sway3, 11, leafLight);
      drawPixel(11 + sway3, 12, leafLight);
      drawPixel(9 - sway3, 12, leafLight);
      drawPixel(10 + sway3, 10, leafLight);
    } else if (currentStage === TreeStage.SMALL_TREE) {
      for (let i = 3; i <= 17; i++) {
        drawPixel(i, 19, groundColor);
      }
      for (let i = 4; i <= 16; i++) {
        drawPixel(i, 18, groundLight);
      }
      for (let i = 3; i <= 17; i++) {
        drawPixel(i, 17, '#65A30D');
      }
      drawPixel(5, 17, '#4D7C0F');
      drawPixel(15, 17, '#4D7C0F');
      drawPixel(6, 18, '#4D7C0F');
      drawPixel(14, 18, '#4D7C0F');
      for (let i = 9; i <= 11; i++) {
        drawPixelBreath(i, 18, trunkDark);
        drawPixelBreath(i, 17, trunkColor);
      }
      drawPixelBreath(10, 16, trunkColor);
      drawPixelBreath(9, 16, trunkLight);
      drawPixelBreath(11, 16, trunkLight);
      drawPixelBreath(10, 15, trunkColor);
      drawPixelBreath(10, 14, trunkColor);
      const s = Math.round(sway * 0.4);
      for (let i = 5 + s; i <= 15 + s; i++) {
        drawPixel(i, 13, leafDark);
        drawPixel(i, 12, leafColor);
      }
      drawPixel(5 + s, 12, leafDark);
      drawPixel(15 + s, 12, leafDark);
      for (let i = 7 + s; i <= 13 + s; i++) {
        drawPixel(i, 11, leafColor);
        if (i === 7 + s || i === 13 + s) {
          drawPixel(i, 10, leafLight);
        } else {
          drawPixel(i, 10, leafColor);
        }
      }
      for (let i = 9 + s; i <= 11 + s; i++) {
        drawPixel(i, 9, leafLight);
      }
      drawPixel(10 + s, 8, leafLight);
      drawPixel(10 + s, 10, leafLight, true);
      drawPixel(8 + s, 11, leafLight, true);
      drawPixel(12 + s, 11, leafLight, true);
      if (isFocus && this.treeMood === TreeMood.HEALTHY) {
        drawPixel(7 + s, 12, '#EF4444');
        drawPixel(13 + s, 12, '#EF4444');
      }
    } else if (currentStage === TreeStage.BIG_TREE) {
      for (let i = 2; i <= 18; i++) {
        drawPixel(i, 19, groundColor);
      }
      for (let i = 3; i <= 17; i++) {
        drawPixel(i, 18, groundLight);
      }
      for (let i = 2; i <= 18; i++) {
        drawPixel(i, 17, '#65A30D');
      }
      drawPixel(4, 17, '#4D7C0F');
      drawPixel(16, 17, '#4D7C0F');
      drawPixel(6, 18, '#4D7C0F');
      drawPixel(14, 18, '#4D7C0F');
      if (isFocus && !isDead) {
        drawPixel(4, 16, '#F472B6');
        drawPixel(16, 16, '#F472B6');
        drawPixel(5, 15, '#FDE68A');
        drawPixel(15, 15, '#FDE68A');
      }
      for (let i = 9; i <= 11; i++) {
        drawPixelBreath(i, 18, trunkDark);
        drawPixelBreath(i, 17, trunkColor);
        drawPixelBreath(i, 16, trunkColor);
      }
      drawPixelBreath(10, 15, trunkColor);
      drawPixelBreath(9, 16, trunkLight);
      drawPixelBreath(11, 16, trunkLight);
      drawPixelBreath(10, 14, trunkColor);
      drawPixelBreath(10, 13, trunkColor);
      drawPixelBreath(9, 14, trunkLight);
      drawPixelBreath(11, 14, trunkLight);
      const s2 = Math.round(sway * 0.4);
      for (let i = 3 + s2; i <= 17 + s2; i++) {
        drawPixel(i, 14, leafDark);
        drawPixel(i, 13, leafColor);
      }
      drawPixel(3 + s2, 13, leafDark);
      drawPixel(17 + s2, 13, leafDark);
      for (let i = 5 + s2; i <= 15 + s2; i++) {
        drawPixel(i, 12, leafColor);
        drawPixel(i, 11, leafColor);
      }
      drawPixel(5 + s2, 11, leafDark);
      drawPixel(15 + s2, 11, leafDark);
      for (let i = 7 + s2; i <= 13 + s2; i++) {
        drawPixel(i, 10, leafColor);
        drawPixel(i, 9, leafColor);
      }
      drawPixel(7 + s2, 9, leafDark);
      drawPixel(13 + s2, 9, leafDark);
      for (let i = 9 + s2; i <= 11 + s2; i++) {
        drawPixel(i, 8, leafLight);
      }
      drawPixel(10 + s2, 7, leafLight);
      drawPixel(10 + s2, 6, leafLight);
      drawPixel(10 + s2, 9, leafLight, true);
      drawPixel(7 + s2, 10, leafLight, true);
      drawPixel(13 + s2, 10, leafLight, true);
      drawPixel(9 + s2, 11, leafLight, true);
      drawPixel(11 + s2, 11, leafLight, true);
      if (isFocus && this.treeMood === TreeMood.HEALTHY) {
        drawPixel(6 + s2, 13, '#EF4444');
        drawPixel(14 + s2, 13, '#EF4444');
        drawPixel(8 + s2, 11, '#F97316');
        drawPixel(12 + s2, 11, '#F97316');
        drawPixel(10 + s2, 10, '#EF4444');
      }
      if (isFocus && this.treeMood === TreeMood.HEALTHY) {
        const butterflyX: number = 4;
        drawPixel(butterflyX, 6, '#A855F7');
        drawPixel(butterflyX - 1, 6, '#C084FC');
        drawPixel(butterflyX + 1, 6, '#C084FC');
      }
      if (isAway) {
        ctx.fillStyle = '#94A3B8';
        ctx.fillRect(7 * p, 2 * p, 3 * p, p);
        ctx.fillRect(9 * p, 3 * p, 3 * p, p);
        ctx.fillRect(7 * p, 4 * p, 3 * p, p);
      }
    }
  }

  private onTreeStageChange(): void {
    this.drawPixelTree();
  }

  private onTreeMoodChange(): void {
    this.drawPixelTree();
  }

  private formatTime(seconds: number): string {
    const minute: number = Math.floor(seconds / 60);
    const second: number = seconds % 60;
    const minuteText: string = minute < 10 ? `0${minute}` : `${minute}`;
    const secondText: string = second < 10 ? `0${second}` : `${second}`;
    return `${minuteText}:${secondText}`;
  }

  private getFocusRate(): string {
    if (this.focusedSeconds + this.distractedSeconds + this.awaySeconds === 0) {
      return '待确认';
    }
    return `${RewardService.getFocusRate(this.focusedSeconds, this.distractedSeconds, this.awaySeconds)}%`;
  }

  private applyState(focusState: string, seconds: number): void {
    if (focusState !== FocusState.FOCUSED && focusState !== FocusState.DISTRACTED && focusState !== FocusState.AWAY) {
      if (focusState === FocusState.IDLE) { this.unconfirmedSeconds += seconds; }
      return;
    }
    if (focusState === FocusState.FOCUSED) {
      this.focusedSeconds += seconds;
      this.totalForestFocusedSeconds += seconds;
    } else if (focusState === FocusState.DISTRACTED) {
      this.distractedSeconds += seconds;
      this.abnormalCount += 1;
    } else if (focusState === FocusState.AWAY) {
      this.awaySeconds += seconds;
      this.abnormalCount += 1;
    }

    if (this.isDormant) {
      if (focusState === FocusState.FOCUSED) {
        this.growthScore = TreeGrowthService.clamp(
          this.growthScore + seconds * 0.8, 0, ServerPage.MAX_GROWTH);
        this.healthScore = TreeGrowthService.clamp(this.healthScore + seconds * 0.2, 0, 100);
        if (this.growthScore >= TreeGrowthService.DORMANT_RECOVERY_GROWTH) {
          this.isDormant = false;
          this.healthScore = 100;
          this.warnedAt50 = false;
          this.warnedAt10 = false;
          if (this.everReachedBigTree) {
            this.growthScore = 120;
            this.bigTreeRecoveryFrame = this.animFrame;
          }
        }
        if (!this.isDormant) {
          this.treeMood = TreeGrowthService.getMood(this.healthScore);
          this.treeStage = this.getTreeStageByGrowth();
          this.prevHealthScore = this.healthScore;
          return;
        }
      } else if (focusState === FocusState.DISTRACTED) {
        this.growthScore = TreeGrowthService.clamp(
          this.growthScore - seconds * 0.15, 0, ServerPage.MAX_GROWTH);
        this.healthScore = TreeGrowthService.clamp(this.healthScore - seconds * 0.15, 0, 100);
      } else if (focusState === FocusState.AWAY) {
        this.growthScore = TreeGrowthService.clamp(
          this.growthScore - seconds * 0.4, 0, ServerPage.MAX_GROWTH);
        this.healthScore = TreeGrowthService.clamp(this.healthScore - seconds * 0.4, 0, 100);
      }
      if (this.healthScore <= 0) {
        this.healthScore = 0;
      }
      if (this.growthScore <= 0) {
        this.growthScore = 0;
      }
      this.treeMood = TreeGrowthService.getMood(this.healthScore);
      this.treeStage = this.isDormant ? TreeStage.DORMANT : this.getTreeStageByGrowth();
      if (this.bigTreeRecoveryFrame >= 0 && this.animFrame - this.bigTreeRecoveryFrame > 90) {
        this.bigTreeRecoveryFrame = -1;
      }
      this.prevHealthScore = this.healthScore;
      return;
    }

    this.growthScore = TreeGrowthService.nextGrowthScore(this.growthScore, focusState, seconds);
    this.healthScore = TreeGrowthService.nextHealthScore(this.healthScore, focusState, seconds);
    this.treeMood = TreeGrowthService.getMood(this.healthScore);
    this.checkHealthWarning();

    if (this.healthScore <= 0) {
      this.healthScore = 0;
      this.isDormant = true;
      this.growthScore = 0;
      this.dormantTrees += 1;
      this.warnedAt50 = false;
      this.warnedAt10 = false;
    }

    if (!this.isDormant && this.growthScore >= ServerPage.MAX_GROWTH) {
      this.growthScore = 0;
      this.treesPlantedInSession += 1;
      this.totalTrees += 1;
      // 树长成时按当前健康度归类
      if (this.healthScore >= 50) {
        this.healthyTrees += 1;
      } else {
        this.witheredTrees += 1;
      }
    }
    if (!this.isDormant && this.growthScore >= 120 && !this.everReachedBigTree) {
      this.everReachedBigTree = true;
    }
    this.treeStage = this.isDormant ? TreeStage.DORMANT : this.getTreeStageByGrowth();
    this.prevHealthScore = this.healthScore;
  }

  private getTreeStageByGrowth(): string {
    const pct: number = this.growthScore / ServerPage.MAX_GROWTH * 100;
    if (pct >= 70) {
      return TreeStage.BIG_TREE;
    }
    if (pct >= 30) {
      return TreeStage.SMALL_TREE;
    }
    if (pct >= 10) {
      return TreeStage.SPROUT;
    }
    return TreeStage.SEED;
  }

  private checkHealthWarning(): void {
    const isDecreasing: boolean = this.healthScore < this.prevHealthScore;
    if (isDecreasing && !this.warnedAt50 && this.healthScore <= 50 && this.healthScore > 10) {
      this.warnedAt50 = true;
      const warningMessage: string = MessageCodec.encodeHealthWarning(
        'server-demo',
        this.currentSessionId,
        this.healthScore,
        this.growthScore,
        this.treeStage,
        this.treeMood,
        `树木健康度仅剩 ${Math.round(this.healthScore)}%，请回到专注状态！`
      );
      this.sendSocketPacket(warningMessage);
      this.healthWarningText = `⚠️ 已提醒客户端: 健康度 ${Math.round(this.healthScore)}%`;
    }
    if (isDecreasing && !this.warnedAt10 && this.healthScore <= 10) {
      this.warnedAt10 = true;
      const warningMessage: string = MessageCodec.encodeHealthWarning(
        'server-demo',
        this.currentSessionId,
        this.healthScore,
        this.growthScore,
        this.treeStage,
        this.treeMood,
        `树木健康度仅剩 ${Math.round(this.healthScore)}%，即将死亡！`
      );
      this.sendSocketPacket(warningMessage);
      this.healthWarningText = `⚠️ 已提醒客户端: 健康度 ${Math.round(this.healthScore)}%`;
    }
  }


  private updateForestSnapshot(): void {
    const forestState: ForestState = {
      totalTrees: this.totalTrees,
      healthyTrees: this.healthyTrees,
      witheredTrees: this.witheredTrees,
      deadTrees: this.deadTrees,
      dormantTrees: this.dormantTrees,
      totalFocusedSeconds: this.totalForestFocusedSeconds
    };
    this.forestSnapshotText = ForestStoreCodec.encode(forestState, this.treeRecords);
    this.forestRevision += 1;
  }

  private startSession(): void {
    if (this.isSessionRunning || !this.isTaskReceived || this.isSessionFinished || this.remainSeconds <= 0) {
      return;
    }
    this.isSessionRunning = true;
    this.isRestMode = false;
    this.sessionPaused = false;
    this.currentFocusState = FocusState.IDLE;
    this.lastStudyStateTime = 0;
    this.connectionState = ConnectionState.CONNECTED;
    this.startSessionTimer();
  }

  private pauseSession(): void {
    if (this.sessionTimerId >= 0) {
      clearInterval(this.sessionTimerId);
      this.sessionTimerId = -1;
    }
    this.isSessionRunning = false;
    this.sessionPaused = true;
    this.currentFocusState = FocusState.IDLE;
  }

  private resetSession(): void {
    this.pauseSession();
    this.isRestMode = false;
    this.connectionState = ConnectionState.WAITING;
    this.taskName = 'Waiting task';
    this.planSeconds = 0;
    this.remainSeconds = 0;
    this.isTaskReceived = false;
    this.currentSessionId = '';
    this.lastSequence = 0;
    this.lastStudyStateTime = 0;
    this.focusedSeconds = 0;
    this.distractedSeconds = 0;
    this.awaySeconds = 0;
    this.unconfirmedSeconds = 0;
    this.abnormalCount = 0;
    this.growthScore = 0;
    this.healthScore = 100;
    this.prevHealthScore = 100;
    this.warnedAt50 = false;
    this.warnedAt10 = false;
    this.isDormant = false;
    this.bigTreeRecoveryFrame = -1;
    this.treeStage = TreeStage.SEED;
    this.treeMood = TreeMood.HEALTHY;
    this.isSessionFinished = false;
    this.everReachedBigTree = false;
    this.treesPlantedInSession = 0;
  }

  private receiveStudyStateMessage(messageText: string): void {
    const message = MessageCodec.decodeStudyState(messageText);
    if (message === null) {
      return;
    }
    if (!this.isTaskReceived || this.isSessionFinished || message.payload.sessionId !== this.currentSessionId
        || message.payload.sequence <= this.lastSequence) {
      return;
    }
    this.lastSequence = message.payload.sequence;
    if (message.payload.focusState === FocusState.FINISHED || message.payload.remainSeconds === 0) {
      this.finishSession();
      return;
    }
    if (message.payload.focusState === FocusState.PAUSED) {
      this.remainSeconds = message.payload.remainSeconds;
      this.pauseSession();
      return;
    }
    if (this.sessionPaused) { return; }
    this.currentFocusState = message.payload.focusState;
    this.observationBuffer = message.payload.observing === true;
    this.remainSeconds = message.payload.remainSeconds;
    this.lastStudyStateTime = systemDateTime.getTime();
    if (!this.isSessionRunning && message.payload.remainSeconds > 0) {
      this.isSessionRunning = true;
      this.startSessionTimer();
    }
  }

  private receivePauseMessage(messageText: string): void {
    const message = MessageCodec.decodeSessionControl(messageText);
    if (message === null || message.payload.sessionId !== this.currentSessionId || this.isSessionFinished) { return; }
    const action: string = message.payload.action;
    if (action === 'reset') {
      this.resetSession();
      return;
    }
    this.remainSeconds = message.payload.remainSeconds;
    this.pauseSession();
  }

  private getControlAction(messageText: string): string {
    try {
      const obj: Record<string, Object> = JSON.parse(messageText) as Record<string, Object>;
      const payload: Record<string, string> = obj['payload'] as Record<string, string>;
      return payload['action'] !== undefined ? payload['action'] : '';
    } catch (_e) {
      return '';
    }
  }

  private receiveResumeMessage(messageText: string): void {
    const message = MessageCodec.decodeSessionControl(messageText);
    if (message === null || message.payload.sessionId !== this.currentSessionId || this.isSessionFinished) { return; }
    this.remainSeconds = message.payload.remainSeconds;
    if (!this.isSessionRunning && this.isTaskReceived) {
      this.startSession();
    }
  }

  private receiveSessionControlMessage(messageText: string): void {
    const action: string = this.getControlAction(messageText);
    if (action === 'reset') {
      this.resetSession();
    }
  }

  private receiveRegisterMessage(messageText: string): void {
    const message = MessageCodec.decodeRegister(messageText);
    if (message === null) {
      return;
    }
    const accepted: boolean = PairingService.normalizePairCode(message.payload.pairCode) === this.pairCode;
    const registerAckMessage: string = MessageCodec.encodeRegisterAck(
      'server-demo',
      accepted,
      this.pairCode,
      accepted ? 'accepted' : 'pair code mismatch'
    );
    this.sendSocketPacket(registerAckMessage);
    this.connectionState = accepted ? ConnectionState.CONNECTED : ConnectionState.WAITING;
    this.connectedClientCount = accepted ? 1 : 0;
    this.pairedDeviceId = accepted ? message.deviceId : '';
    BoardLinkSettings.setStatus('server', accepted ? 'A/B 配对成功' : '配对码不匹配');
  }

  private async startLanProbe(): Promise<void> {
    this.refreshServerIpAddress();
    const endpoint: LanEndpoint = LanProbeService.createEndpoint('0.0.0.0', this.listenPortText, this.pairCode);
    const probeResult: LanProbeResult = LanProbeService.validateServerEndpoint(endpoint);
    this.lanProbeText = probeResult.message;
    if (!probeResult.ready && !this.uartLinkMode) {
      this.connectionState = ConnectionState.DISCONNECTED;
      return;
    }
    this.connectionState = ConnectionState.WAITING;
    this.pairedDeviceId = '';
    this.connectedClientCount = 0;
    try {
      await this.tcpTransport.listenServer(endpoint.port, (messageText: string) => {
        this.receiveSocketPacket(messageText);
      }, (statusText: string, connected?: boolean) => {
        this.lanProbeText = statusText;
        if (connected === false) {
          this.pairedDeviceId = '';
          this.connectedClientCount = 0;
          this.connectionState = ConnectionState.WAITING;
          this.currentFocusState = FocusState.IDLE;
          this.lastStudyStateTime = 0;
        }
      });
    } catch (caught) {
      this.connectionState = ConnectionState.DISCONNECTED;
      this.lanProbeText = '监听启动失败';
    }
  }

  private receiveSessionStartMessage(messageText: string): void {
    const message = MessageCodec.decodeSessionStart(messageText);
    if (message === null) {
      return;
    }
    // 重连重发同一任务时保留已统计的数据。
    if (this.isTaskReceived && message.payload.sessionId === this.currentSessionId) {
      if (this.isSessionFinished) {
        this.sendSocketPacket(MessageCodec.encodeSessionFinish('server-demo', this.currentSessionId, this.taskName,
          this.focusedSeconds, this.distractedSeconds, this.awaySeconds,
          RewardService.getFocusRate(this.focusedSeconds, this.distractedSeconds, this.awaySeconds),
          RewardService.getSessionRewardLevel(this.focusedSeconds, this.distractedSeconds, this.awaySeconds, this.unconfirmedSeconds),
          this.unconfirmedSeconds));
      }
      return;
    }
    this.pauseSession();
    this.connectionState = ConnectionState.CONNECTED;
    this.taskName = message.payload.taskName;
    this.currentSessionId = message.payload.sessionId;
    this.lastSequence = 0;
    this.lastStudyStateTime = 0;
    this.planSeconds = message.payload.planSeconds;
    this.remainSeconds = this.planSeconds;
    this.isTaskReceived = true;
    this.focusedSeconds = 0;
    this.distractedSeconds = 0;
    this.awaySeconds = 0;
    this.unconfirmedSeconds = 0;
    this.abnormalCount = 0;
    this.growthScore = 0;
    this.healthScore = 100;
    this.prevHealthScore = 100;
    this.warnedAt50 = false;
    this.warnedAt10 = false;
    this.isDormant = false;
    this.bigTreeRecoveryFrame = -1;
    this.treeStage = TreeStage.SEED;
    this.treeMood = TreeMood.HEALTHY;
    this.isSessionFinished = false;
    this.isSessionRunning = false;
    this.sessionPaused = false;
    this.everReachedBigTree = false;
    this.treesPlantedInSession = 0;
    this.connectionState = ConnectionState.CONNECTED;
  }

  private startSessionTimer(): void {
    if (this.sessionTimerId >= 0) { clearInterval(this.sessionTimerId); }
    this.sessionTimerId = setInterval(() => {
      if (this.lastStudyStateTime === 0 || systemDateTime.getTime() - this.lastStudyStateTime > 5000) {
        this.currentFocusState = FocusState.IDLE;
        this.observationBuffer = false;
      }
      if (this.remainSeconds > 0) {
        this.remainSeconds -= 1;
      }
      if (!this.observationBuffer) { this.applyState(this.currentFocusState, 1); }
      if (this.remainSeconds <= 0) {
        this.finishSession();
      }
    }, 1000);
  }

  private finishSession(): void {
    if (!this.isTaskReceived || this.isSessionFinished) {
      return;
    }
    this.pauseSession();
    this.isSessionFinished = true;
    this.remainSeconds = 0;
    const focusRate: number = RewardService.getFocusRate(this.focusedSeconds, this.distractedSeconds, this.awaySeconds);
    const rewardLevel: string = RewardService.getSessionRewardLevel(
      this.focusedSeconds, this.distractedSeconds, this.awaySeconds, this.unconfirmedSeconds);
    this.lastRewardText = rewardLevel === RewardLevel.PENDING
      ? RewardService.getRewardText(rewardLevel) : `${RewardService.getRewardText(rewardLevel)} (${focusRate}%)`;
    const sessionFinishMessage: string = MessageCodec.encodeSessionFinish(
      'server-demo',
      this.currentSessionId,
      this.taskName,
      this.focusedSeconds,
      this.distractedSeconds,
      this.awaySeconds,
      focusRate,
      rewardLevel,
      this.unconfirmedSeconds
    );
    this.sendSocketPacket(sessionFinishMessage);
    this.sessionReportText = ReportService.buildSessionReport(
      this.taskName,
      this.focusedSeconds,
      this.distractedSeconds,
      this.awaySeconds,
      focusRate,
      rewardLevel
    );
    this.sessionReportText += ` | 待确认 ${this.unconfirmedSeconds}s（未计入专注率）`;
    if (rewardLevel === RewardLevel.PENDING) {
      this.sessionReportText += ' | 检测证据不足，本次暂不评级，未确认时长不产生奖励或惩罚。';
    } else {
      this.generateAiReport();
      this.totalTrees += 1;
      if (ForestService.isHealthyTree(rewardLevel)) {
        this.healthyTrees += 1;
      } else if (ForestService.isWitheredTree(rewardLevel)) {
        this.witheredTrees += 1;
      } else {
        this.deadTrees += 1;
      }
    }
    const record: TreeRecord = SessionHistoryService.createRecord(
      this.taskName,
      this.focusedSeconds,
      this.distractedSeconds,
      this.awaySeconds,
      focusRate,
      rewardLevel,
      this.unconfirmedSeconds
    );
    this.treeRecords = SessionHistoryService.prependRecord(this.treeRecords, record, 6);
    this.updateForestSnapshot();
    this.tryCloudSave();
  }

  private async generateAiReport(): Promise<void> {
    const sessionId: string = this.currentSessionId;
    const focusRate: number = RewardService.getFocusRate(this.focusedSeconds, this.distractedSeconds, this.awaySeconds);
    const rewardLevel: string = RewardService.getRewardLevel(focusRate);
    const report: string = await ClientAiService.generateReport(
      this.taskName,
      this.focusedSeconds,
      this.distractedSeconds,
      this.awaySeconds,
      focusRate,
      rewardLevel
    );
    if (sessionId === this.currentSessionId && this.isSessionFinished && report.length > 0
        && !report.startsWith('err_') && !report.startsWith('http_')) {
      this.sessionReportText = this.sessionReportText + '\n\n🤖 AI助手: ' + report;
    }
  }

  private async tryCloudSave(): Promise<void> {
    const snapshotText: string = this.forestSnapshotText;
    const snapshot: ForestSnapshot | null = ForestStoreCodec.decode(snapshotText);
    if (snapshot === null) { return; }
    const revision: number = this.forestRevision;
    const localSaved: boolean = await ForestLocalStore.save(this.abilityContext, snapshotText);
    const success: boolean = await CloudSyncService.saveToCloud(
      'server-demo',
      snapshot.forestState,
      snapshot.records
    );
    if (revision === this.forestRevision) {
      this.cloudSyncText = success ? '☁️ 已同步' : (localSaved ? '💾 已保存到本机，云同步失败' : '⚠️ 保存失败，请勿关闭页面');
    }
  }

  private getForestState(): ForestState {
    return {
      totalTrees: this.totalTrees,
      healthyTrees: this.healthyTrees,
      witheredTrees: this.witheredTrees,
      deadTrees: this.deadTrees,
      dormantTrees: this.dormantTrees,
      totalFocusedSeconds: this.totalForestFocusedSeconds
    };
  }

  private sendServerCommand(command: string): void {
    if (!this.isTaskReceived || this.isSessionFinished) { return; }
    const sessionId: string = this.currentSessionId;
    if (command === 'pause') {
      this.pauseSession();
    } else if (command === 'resume') {
      this.startSession();
    } else if (command === 'reset') {
      this.resetSession();
    }
    const serverCommandMessage: string = MessageCodec.encodeServerCommand(
      'server-demo',
      sessionId,
      command,
      command === 'pause' ? 'server requested pause' : 'server requested resume'
    );
    this.sendSocketPacket(serverCommandMessage);
  }

  private restoreForestSnapshot(): void {
    if (this.isSessionRunning) { return; }
    const snapshot: ForestSnapshot | null = ForestStoreCodec.decode(this.forestSnapshotText);
    if (snapshot === null) {
      return;
    }
    this.applyForestSnapshot(snapshot);
    ForestLocalStore.save(this.abilityContext, this.forestSnapshotText);
  }

  private receiveSocketPacket(messageText: string): void {
    const packetType: string = this.getPacketType(messageText);
    const action: string = this.getControlAction(messageText);
    if (packetType === MessageType.REGISTER) {
      this.receiveRegisterMessage(messageText);
      return;
    }
    if (this.pairedDeviceId.length === 0 || MessageCodec.getDeviceId(messageText) !== this.pairedDeviceId) { return; }
    if (packetType === MessageType.SESSION_START) {
      this.receiveSessionStartMessage(messageText);
    } else if (packetType === MessageType.STUDY_STATE) {
      this.receiveStudyStateMessage(messageText);
    } else if (packetType === MessageType.SESSION_PAUSE || packetType === MessageType.SESSION_RESUME) {
      const control = MessageCodec.decodeSessionControl(messageText);
      if (control === null || control.payload.sessionId !== this.currentSessionId) { return; }
      if (action === 'reset') {
        this.resetSession();
      } else if (packetType === MessageType.SESSION_PAUSE) {
        this.receivePauseMessage(messageText);
      } else {
        this.receiveResumeMessage(messageText);
      }
    } else if (packetType === MessageType.ABNORMAL_EVENT) {
      const event = MessageCodec.decodeAbnormalEvent(messageText);
      if (event !== null && event.payload.sessionId === this.currentSessionId && !this.isSessionFinished) {
        this.abnormalCount += 1;
      }
    } else if (packetType === MessageType.AI_REQUEST) {
          } else {
    }
  }

  private getPacketType(messageText: string): string {
    try {
      const packet = JSON.parse(messageText) as Record<string, string>;
      return packet.type !== undefined && packet.type !== null ? packet.type : '';
    } catch (caught) {
      return '';
    }
  }

  private async sendSocketPacket(messageText: string): Promise<void> {
    if (messageText.length === 0) {
      return;
    }
    try {
      await this.tcpTransport.sendFromServer(messageText);
    } catch (caught) {
      this.lanProbeText = '发送失败';
    }
  }

  private async refreshServerIpAddress(): Promise<void> {
    this.serverIpStatusText = 'Server IP: checking...';
    try {
      const ipAddress: string = await NetworkAddressService.getDefaultIpv4Address();
      this.serverIpAddress = ipAddress;
      this.serverIpStatusText = NetworkAddressService.getServerIpText(ipAddress);
    } catch (caught) {
      const _msg: string = String(caught);
      this.serverIpAddress = '';
      this.serverIpStatusText = `Server IP: unavailable (${_msg})`;
    }
  }

  aboutToDisappear(): void {
    this.bridgePageActive = false;
    this.bridgeUiGeneration += 1;
    this.studyBridge.stop();
    if (this.sessionTimerId >= 0) {
      clearInterval(this.sessionTimerId);
      this.sessionTimerId = -1;
    }
    this.stopTreeAnimation();
    this.tcpTransport.stopServer();
    this.updateForestSnapshot();
    ForestLocalStore.save(this.abilityContext, this.forestSnapshotText);
  }

  // ── UI 构建 ──────────────────────────────────────
  private companionModeText(): string {
    if (this.isRestMode) { return '休息模式 · 手机可查看 VR'; }
    if (this.isSessionFinished) { return '本轮学习已完成'; }
    if (!this.isTaskReceived) { return '等待 A 端发送学习任务'; }
    return this.getCurrentStateText();
  }

  build(): void {
    Stack() {
      // 背景层 — 森林图片
      Image($r('app.media.service'))
        .width('100%')
        .height('100%')
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
        .objectFit(ImageFit.Cover)

      // 氛围光斑
      Column()
        .width(280).height(280)
        .borderRadius(140)
        .position({ x: -60, y: -40 })
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            ['rgba(253,224,71,0.06)', 0],
            ['rgba(253,224,71,0)', 1]
          ]
        })
        .opacity(this.ambientGlow1)
      Column()
        .width(220).height(220)
        .borderRadius(110)
        .position({ x: '60%', y: '50%' })
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            ['rgba(74,222,128,0.05)', 0],
            ['rgba(74,222,128,0)', 1]
          ]
        })
        .opacity(this.ambientGlow2)

      // 内容滚动层
      Scroll() {
        Column({ space: 14 }) {
          // 状态栏占位，避免内容被遮挡
          Row()
            .width('100%')
            .height(40)

          // ══════════════════════════════════════
          // 头部：返回按钮 + 标题
          // ══════════════════════════════════════
          Row() {
            Button('<')
              .height(36)
              .fontSize(16)
              .fontColor('#2D5A3D')
              .backgroundColor('rgba(45,90,61,0.1)')
              .borderRadius(18)
              .onClick(() => {
                router.back();
              })

            Blank()

            Text('🌳 森林核心')
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor('#2D5A3D')
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          // ══════════════════════════════════════
          // 连接状态卡片
          // ══════════════════════════════════════
          Column({ space: 10 }) {
            Text('A/B 局域网配对')
              .fontSize(16).fontWeight(FontWeight.Medium).fontColor('#2D5A3D')
            Text('先开启配对，再将本机 IP、端口和配对码填写到 A 板。')
              .fontSize(12).fontColor('#6B7280').width('100%')
            Row({ space: 8 }) {
              Column()
                .width(12)
                .height(12)
                .borderRadius(6)
                .backgroundColor(this.getConnectionDotColor())

              Text(this.getConnectionText())
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.connectionState === ConnectionState.CONNECTED ? '#166534' : '#92400E')
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Row({ space: 6 }) {
              Text('🔑')
                .fontSize(16)
              Text(`配对码`)
                .fontSize(14)
                .fontColor('#6B7280')
              Text(this.pairCode)
                .fontSize(22)
                .fontWeight(FontWeight.Bold)
                .fontColor('#1F2937')
            }

            Row({ space: 8 }) {
              Text(this.serverIpStatusText)
                .layoutWeight(1)
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.serverIpAddress.length > 0 ? '#2D7A4F' : '#B45309')

              Button('🔄 刷新')
                .height(36)
                .fontSize(12)
                .fontColor('#2D5A3D')
                .backgroundColor('rgba(45,90,61,0.08)')
                .borderRadius(8)
                .onClick(() => {
                  this.refreshServerIpAddress();
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            TextInput({ text: this.listenPortText, placeholder: 'B 板配对端口（默认 9090）' })
              .enabled(!this.uartLinkMode)
              .height(40)
              .borderRadius(8)
              .backgroundColor('#FFFFFF')
              .placeholderColor('rgba(0,0,0,0.25)')
              .padding({ left: 12 })
              .onChange((value: string) => { this.listenPortText = value; })

            Button('串口 / 星闪连接设置').width('100%').height(38).enabled(!this.isSessionRunning)
              .onClick(() => { router.pushUrl({ url: 'pages/ServerSerialPage', params: { pairCode: this.pairCode } }).catch(() => {}); })
            Text(this.uartLinkMode ? '当前连接方式：串口 / 星闪' : '当前连接方式：Wi-Fi').fontSize(12).fontColor('#526573')
            Button(this.uartLinkMode ? '重新打开串口等待配对' : '📡 开启 A/B 配对')
              .height(40)
              .width('100%')
              .fontColor('#FFFFFF')
              .backgroundColor('#2D7A4F')
              .borderRadius(8)
              .onClick(() => {
                this.startLanProbe();
              })

            Text(this.lanProbeText)
              .fontSize(12)
              .fontColor(this.connectionState === ConnectionState.DISCONNECTED ? '#92400E' : '#166534')

            Row({ space: 6 }) {
              Text('📱')
                .fontSize(12)
              Text(`客户端: ${this.connectedClientCount}`)
                .fontSize(13)
                .fontColor('#6B7280')
            }
          }
          .width('100%')
          .padding(16)
          .borderRadius(12)
          .backgroundColor('rgba(245,249,245,0.75)')
          .border({ width: 1, color: 'rgba(45,90,61,0.15)' })

          // ══════════════════════════════════════
          // 云联智控环境联动，沿用原有页面样式
          // ══════════════════════════════════════
          Column({ space: 10 }) {
            Text('云联智控 · 学习环境').fontSize(18).fontWeight(FontWeight.Bold).fontColor('#174A35')
            Text(this.bridgeText).fontSize(13).fontColor('#4B6355')
            Text(this.bridgeEnvironment).fontSize(14).fontColor('#1F2937')
            Row({ space: 8 }) {
              Button(this.bridgeLed === null ? '补光 · 未知' : this.bridgeLed ? '关闭补光' : '开启补光')
                .layoutWeight(1).height(40).backgroundColor('#39634E')
                .enabled(this.bridgeReady && this.bridgeLed !== null && !this.bridgeControlBusy)
                .onClick(() => { this.controlEnvironment('led', this.bridgeLed); })
              Button(this.bridgeFan === null ? '通风 · 未知' : this.bridgeFan ? '关闭通风' : '开启通风')
                .layoutWeight(1).height(40).backgroundColor('#39634E')
                .enabled(this.bridgeReady && this.bridgeFan !== null && !this.bridgeControlBusy)
                .onClick(() => { this.controlEnvironment('fan', this.bridgeFan); })
            }.width('100%')
            Text(this.bridgePump === null ? '水泵：等待反馈' : this.bridgePump ? '水泵：已开启' : '水泵：已关闭')
              .fontSize(12).fontColor('#4B6355')
            Text('盆栽养护由手机端确认并限时启动。').fontSize(12).fontColor('#5F6F62')
            Button(this.isRestMode ? '返回学习 · 任务保持暂停' : '进入休息 / VR 模式')
              .width('100%').height(42).backgroundColor('#174A35')
              .onClick(() => { this.toggleRestMode(); })
            if (this.isRestMode) {
              Text('学习观察已暂停。摘下 VR 后返回，并点击继续学习。').fontSize(12).fontColor('#5F6F62')
            }
          }.width('100%').padding(16).borderRadius(12).backgroundColor('rgba(241,248,238,0.92)')

          if (this.isTaskReceived) {
            Row({ space: 10 }) {
              Row({ space: 6 }) {
                Column()
                  .width(10)
                  .height(10)
                  .borderRadius(5)
                  .backgroundColor(this.getFocusStateDotColor())

                Text(this.companionModeText())
                  .fontSize(15)
                  .fontColor(this.getFocusStateDotColor())
              }

              Blank()

              if (this.isSessionRunning) {
                Text('▶ 运行中')
                  .fontSize(12)
                  .fontColor('#166534')
                  .backgroundColor('rgba(22,101,52,0.15)')
                  .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                  .borderRadius(4)
              } else {
                Text(this.isSessionFinished ? '✅ 已完成' : '⏸ 已暂停')
                  .fontSize(12)
                  .fontColor('#92400E')
                  .backgroundColor('rgba(146,64,14,0.15)')
                  .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                  .borderRadius(4)
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .borderRadius(10)
            .backgroundColor('rgba(255,255,255,0.06)')
          }

          // ══════════════════════════════════════
          // 任务信息 + 倒计时卡片
          // ══════════════════════════════════════
          if (this.isTaskReceived) {
            Column({ space: 10 }) {
              if (this.taskName.length > 0 && this.taskName !== 'Waiting task') {
                Row({ space: 6 }) {
                  Text('📌')
                    .fontSize(14)
                  Text(this.taskName)
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#1F2937')
                }
                .width('100%')
              }

              Text(this.formatTime(this.remainSeconds))
                .fontSize(48)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFFFFF')
                .width('100%')
                .textAlign(TextAlign.Center)

              Text(`计划: ${this.formatTime(this.planSeconds)}`)
                .fontSize(13)
                .fontColor('rgba(255,255,255,0.5)')
                .width('100%')
                .textAlign(TextAlign.Center)

              if (this.planSeconds > 0) {
                Column() {
                  Row()
                    .width(`${Math.min(this.remainSeconds / this.planSeconds * 100, 100)}%`)
                    .height(6)
                    .backgroundColor(this.remainSeconds > 300 ? '#3B82F6' : '#F59E0B')
                    .borderRadius(3)
                }
                .width('100%')
                .height(6)
                .backgroundColor('#E5E7EB')
                .borderRadius(3)
              }
            }
            .width('100%')
            .padding(16)
            .borderRadius(12)
            .backgroundColor('rgba(255,255,255,0.08)')
            .border({ width: 1, color: 'rgba(74,222,128,0.15)' })

          // ══════════════════════════════════════
          // 树木成长卡片
          // ══════════════════════════════════════
            Column({ space: 12 }) {
              Row({ space: 6 }) {
                Text('🌳')
                  .fontSize(20)
                Text('当前树木')
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
              }
              .width('100%')

              Text(this.getTreeShapeText())
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.treeMood === TreeMood.HEALTHY ? '#4ADE80' : '#FCD34D')
                .width('100%')
                .textAlign(TextAlign.Center)

              Column() {
                Canvas(this.pixelTreeContext)
                  .width(180)
                  .height(180)
                  .onReady(() => {
                    this.drawPixelTree();
                  })
              }
              .width('100%')
              .alignItems(HorizontalAlign.Center)

              Text(this.getTreeText())
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor('rgba(255,255,255,0.7)')
                .width('100%')
                .textAlign(TextAlign.Center)
              Column({ space: 4 }) {
                Row({ space: 6 }) {
                  Text('📈 成长')
                    .fontSize(13)
                    .fontColor('#6B7280')
                  Blank()
                  Text(`${Math.round(this.growthScore)}`)
                    .fontSize(14)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#3B82F6')
                }
                .width('100%')

                Row() {
                  Column()
                    .width(`${this.getGrowthPercent()}%`)
                    .height(16)
                    .backgroundColor('#3B82F6')
                    .borderRadius({ topLeft: 8, bottomLeft: 8 })
                }
                .width('100%')
                .height(16)
                .backgroundColor('#DBEAFE')
                .borderRadius(8)

                Stack({ alignContent: Alignment.Start }) {
                  Text('🌱')
                    .fontSize(10)
                    .position({ left: '0%' })
                  Text('🌿')
                    .fontSize(10)
                    .position({ left: '10%' })
                  Text('🌳')
                    .fontSize(10)
                    .position({ left: '30%' })
                  Text('🌲')
                    .fontSize(10)
                    .position({ left: '70%' })
                }
                .width('100%')
                .height(14)
                .padding({ left: 2, right: 2 })
              }
              .width('100%')

              // 健康进度条
              Column({ space: 4 }) {
                Row({ space: 6 }) {
                  Text('❤️ 健康')
                    .fontSize(13)
                    .fontColor('#6B7280')
                  Blank()
                  Text(`${Math.round(this.healthScore)}`)
                    .fontSize(14)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.getHealthBarColor())
                }
                .width('100%')

                Row() {
                  Column()
                    .width(`${this.getHealthPercent()}%`)
                    .height(16)
                    .linearGradient({
                      direction: GradientDirection.Right,
                      colors: [['#78716C', 0], ['#D97706', 0.33], ['#A3E635', 0.66], ['#22C55E', 1]]
                    })
                    .borderRadius({ topLeft: 8, bottomLeft: 8 })
                }
                .width('100%')
                .height(16)
                .backgroundColor('#F3F4F6')
                .borderRadius(8)

                Row({ space: 0 }) {
                  Text('🖤')
                    .fontSize(10)
                  Blank()
                  Text('🧡')
                    .fontSize(10)
                  Blank()
                  Text('💛')
                    .fontSize(10)
                  Blank()
                  Text('❤️')
                    .fontSize(10)
                }
                .width('100%')
                .padding({ left: 2, right: 2 })
              }
              .width('100%')
            }
            .width('100%')
            .padding(16)
            .borderRadius(16)
            .backgroundColor('rgba(255,255,255,0.06)')
            .border({ width: 1, color: 'rgba(74,222,128,0.12)' })
          }

          // ══════════════════════════════════════
          // 专注森林面板
          // ══════════════════════════════════════
          Column({ space: 12 }) {
            Row({ space: 6 }) {
              Text('🌲')
                .fontSize(20)
              Text('专注森林')
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor('#1F2937')
            }
            .width('100%')

            Row({ space: 8 }) {
              Text('🌳 密度')
                .fontSize(14)
                .fontColor('#6B7280')
              Text(ForestService.getDensityText(this.totalTrees, this.healthyTrees))
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor('#15803D')
            }
            .width('100%')
            .padding(12)
            .borderRadius(10)
            .backgroundColor('rgba(240,253,244,0.75)')  // #F0FDF4

            Row({ space: 8 }) {
              Column({ space: 4 }) {
                Text('🌲')
                  .fontSize(22)
                Text(`${this.totalTrees}`)
                  .fontSize(22)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#1F2937')
                Text('总数')
                  .fontSize(11)
                  .fontColor('#6B7280')
              }
              .layoutWeight(1)
              .padding(10)
              .borderRadius(10)
              .backgroundColor('rgba(239,246,255,0.75)')  // #EFF6FF
              .alignItems(HorizontalAlign.Center)

              Column({ space: 4 }) {
                Text('💚')
                  .fontSize(22)
                Text(`${this.healthyTrees}`)
                  .fontSize(22)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#15803D')
                Text('健康')
                  .fontSize(11)
                  .fontColor('#6B7280')
              }
              .layoutWeight(1)
              .padding(10)
              .borderRadius(10)
              .backgroundColor('rgba(240,253,244,0.75)')  // #F0FDF4
              .alignItems(HorizontalAlign.Center)

              Column({ space: 4 }) {
                Text('🍂')
                  .fontSize(22)
                Text(`${this.witheredTrees}`)
                  .fontSize(22)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#D97706')
                Text('枯萎')
                  .fontSize(11)
                  .fontColor('#6B7280')
              }
              .layoutWeight(1)
              .padding(10)
              .borderRadius(10)
              .backgroundColor('rgba(255,251,235,0.75)')  // #FFFBEB
              .alignItems(HorizontalAlign.Center)

              Column({ space: 4 }) {
                Text('💤')
                  .fontSize(22)
                Text(`${this.dormantTrees}`)
                  .fontSize(22)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#78716C')
                Text('休眠事件')
                  .fontSize(11)
                  .fontColor('#6B7280')
              }
              .layoutWeight(1)
              .padding(10)
              .borderRadius(10)
              .backgroundColor('rgba(245,245,244,0.75)')  // #F5F5F4
              .alignItems(HorizontalAlign.Center)
            }
            .width('100%')

            if (this.totalTrees > 0) {
              Column({ space: 4 }) {
                Row({ space: 6 }) {
                  Text('📊 森林健康度')
                    .fontSize(13)
                    .fontColor('#6B7280')
                  Blank()
                  Text(`${this.healthyTrees}/${this.totalTrees}`)
                    .fontSize(13)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#15803D')
                }
                .width('100%')

                Column() {
                  Column()
                    .width(`${this.totalTrees > 0 ? this.healthyTrees / this.totalTrees * 100 : 0}%`)
                    .height(8)
                    .backgroundColor('#22C55E')
                    .borderRadius({ topLeft: 4, bottomLeft: 4 })
                }
                .width('100%')
                .height(8)
                .backgroundColor('#E5E7EB')
                .borderRadius(4)
              }
              .width('100%')
            }

            Row({ space: 6 }) {
              Text('⏱')
                .fontSize(16)
              Text('专注总时长')
                .fontSize(14)
                .fontColor('#6B7280')
              Blank()
              Text(`${this.formatTime(this.totalForestFocusedSeconds)}`)
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor('#374151')
            }
            .width('100%')

            Row({ space: 6 }) {
              Text('🏆')
                .fontSize(16)
              Text(this.lastRewardText !== '还没有树' ? this.lastRewardText : '🌲 已有森林')
                .fontSize(14)
                .fontColor('#6B7280')
            }
            .width('100%')

            Text(ForestVisualService.getForestVisualText(this.totalTrees, this.healthyTrees, this.witheredTrees, this.deadTrees, this.dormantTrees))
              .fontSize(13)
              .fontColor('#374151')
          }
          .width('100%')
          .padding(16)
          .borderRadius(12)
          .backgroundColor('rgba(248,235,233,0.75)')  // #f8ebe9

          // ══════════════════════════════════════
          // 最近树木列表
          // ══════════════════════════════════════
          if (this.treeRecords.length > 0) {
            Column({ space: 8 }) {
              Row({ space: 6 }) {
                Text('📋')
                  .fontSize(18)
                Text('最近树木')
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#1F2937')
              }
              .width('100%')

              ForEach(this.treeRecords, (record: TreeRecord) => {
                Row({ space: 6 }) {
                  Text('🌲')
                    .fontSize(14)
                  Text(SessionHistoryService.getRecordText(record))
                    .fontSize(13)
                    .fontColor('#374151')
                }
                .width('100%')
                .padding(8)
                .borderRadius(8)
                .backgroundColor('rgba(248,235,233,0.75)')  // #f8ebe9
              }, (record: TreeRecord) => `${record.createdAt}`)
            }
            .width('100%')
            .padding(16)
            .borderRadius(12)
            .backgroundColor('rgba(248,235,233,0.75)')  // #f8ebe9
          }

          // ══════════════════════════════════════
          // 控制按钮
          // ══════════════════════════════════════
          if (this.isTaskReceived) {
            Row({ space: 10 }) {
              Button('▶ 继续')
                .layoutWeight(1)
                .height(44)
                .backgroundColor('#15803D')
                .enabled(!this.isSessionRunning && !this.isSessionFinished && !this.isRestMode)
                .onClick(() => {
                  this.sendServerCommand('resume');
                })

              Button('⏸ 暂停')
                .layoutWeight(1)
                .height(44)
                .backgroundColor('#6B7280')
                .enabled(this.isSessionRunning && !this.isSessionFinished)
                .onClick(() => {
                  this.sendServerCommand('pause');
                })

              Button('🔄 重置')
                .layoutWeight(1)
                .height(44)
                .backgroundColor('#374151')
                .enabled(!this.isSessionFinished)
                .onClick(() => {
                  this.sendServerCommand('reset');
                })
            }
            .width('100%')

            Button('✅ 结束会话')
              .width('100%')
              .height(44)
              .backgroundColor('#15803D')
              .enabled(!this.isSessionFinished)
              .onClick(() => {
                this.finishSession();
              })

            // ══════════════════════════════════════
            // 会话统计
            // ══════════════════════════════════════
            Column({ space: 12 }) {
              Row({ space: 6 }) {
                Text('📊')
                  .fontSize(18)
                Text('会话统计')
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#1F2937')
              }
              .width('100%')

              Row({ space: 8 }) {
                Column({ space: 4 }) {
                  Text('🎯')
                    .fontSize(20)
                  Text(this.formatTime(this.focusedSeconds))
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#15803D')
                  Text('专注')
                    .fontSize(11)
                    .fontColor('#6B7280')
                }
                .layoutWeight(1)
                .padding(12)
                .borderRadius(10)
                .backgroundColor('rgba(240,253,244,0.75)')  // #F0FDF4
                .alignItems(HorizontalAlign.Center)

                Column({ space: 4 }) {
                  Text('😰')
                    .fontSize(20)
                  Text(this.formatTime(this.distractedSeconds))
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#D97706')
                  Text('分心')
                    .fontSize(11)
                    .fontColor('#6B7280')
                }
                .layoutWeight(1)
                .padding(12)
                .borderRadius(10)
                .backgroundColor('rgba(255,251,235,0.75)')  // #FFFBEB
                .alignItems(HorizontalAlign.Center)
              }
              .width('100%')

              Row({ space: 8 }) {
                Column({ space: 4 }) {
                  Text('🚶')
                    .fontSize(20)
                  Text(this.formatTime(this.awaySeconds))
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#EF4444')
                  Text('离开')
                    .fontSize(11)
                    .fontColor('#6B7280')
                }
                .layoutWeight(1)
                .padding(12)
                .borderRadius(10)
                .backgroundColor('rgba(254,226,226,0.75)')  // #FEE2E2
                .alignItems(HorizontalAlign.Center)

                Column({ space: 4 }) {
                  Text('💯')
                    .fontSize(20)
                  Text(this.getFocusRate())
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#3B82F6')
                  Text('已判定专注率')
                    .fontSize(11)
                    .fontColor('#6B7280')
                }
                .layoutWeight(1)
                .padding(12)
                .borderRadius(10)
                .backgroundColor('rgba(239,246,255,0.75)')  // #EFF6FF
                .alignItems(HorizontalAlign.Center)
              }
              .width('100%')

              Text('待确认时长：' + this.formatTime(this.unconfirmedSeconds) + '，不计入成长与专注率')
                .fontSize(11)
                .fontColor('#6B7280')

              Row({ space: 8 }) {
                Text('⚠️')
                  .fontSize(14)
                Text('异常次数')
                  .fontSize(13)
                  .fontColor('#6B7280')
                Blank()
                Text(`${this.abnormalCount}`)
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.abnormalCount > 5 ? '#EF4444' : '#6B7280')
              }
              .width('100%')
              .padding(12)
              .borderRadius(10)
              .backgroundColor('rgba(254,242,242,0.75)')  // #FEF2F2
            }
            .width('100%')
            .padding(16)
            .borderRadius(12)
            .backgroundColor('rgba(248,235,233,0.75)')  // #f8ebe9

            if (this.sessionReportText.length > 0) {
              Column({ space: 6 }) {
                Row({ space: 4 }) {
                  Text('📝')
                    .fontSize(14)
                  Text('会话报告')
                    .fontSize(14)
                    .fontColor('#374151')
                    .fontWeight(FontWeight.Bold)
                }
                .width('100%')

                Text(this.sessionReportText)
                  .fontSize(12)
                  .fontColor('#374151')
              }
              .width('100%')
              .padding(12)
              .borderRadius(10)
              .backgroundColor('rgba(248,235,233,0.75)')  // #f8ebe9
            }
          } else {
            Column({ space: 8 }) {
              Text('⏳')
                .fontSize(36)
              Text('等待学习节点发送任务...')
                .fontSize(13)
                .fontColor('#374151')
            }
            .width('100%')
            .padding(24)
            .alignItems(HorizontalAlign.Center)
          }

          // ══════════════════════════════════════
          // 云同步状态 + 森林快照
          // ══════════════════════════════════════
          if (this.cloudSyncText.length > 0) {
            Column({ space: 6 }) {
              Row({ space: 6 }) {
                Text('☁️')
                  .fontSize(14)
                Text(this.cloudSyncText)
                  .fontSize(12)
                  .fontColor('#6B7280')
              }
              .width('100%')
            }
            .width('100%')
            .padding(10)
            .borderRadius(10)
            .backgroundColor('rgba(240,249,255,0.75)')  // #F0F9FF
          }

          if (this.forestSnapshotText.length > 0) {
            Column({ space: 6 }) {
              Text('💾 森林快照')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor('#1F2937')

              Text(this.forestSnapshotText)
                .fontSize(10)
                .fontColor('#374151')

              Button('🔁 恢复快照')
                .height(40)
                .width('100%')
                .enabled(!this.isSessionRunning)
                .onClick(() => {
                  this.restoreForestSnapshot();
                })
            }
            .width('100%')
            .padding(12)
            .borderRadius(12)
            .backgroundColor('rgba(240,253,244,0.75)')  // #F0FDF4
          }
        }
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .scrollable(ScrollDirection.Vertical)
    }
    .width('100%')
    .height('100%')
  }
}
