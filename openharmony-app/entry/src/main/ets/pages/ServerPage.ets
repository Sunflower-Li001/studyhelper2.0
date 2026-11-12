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
import { TcpLanTransport } from '../sync/TcpLanTransport';
import { NetworkAddressService } from '../service/NetworkAddressService';
import { common } from '@kit.AbilityKit';
import { ForestLocalStore } from '../storage/ForestLocalStore';
import { StudyBridgeService } from '../service/StudyBridgeService';
import { StudyForestInput, StudyBridgeState } from '../model/StudyBridgeState';
import { StudyUiTheme as Ui } from '../view/StudyUiTheme';
import { BoardHeader } from '../view/BoardHeader';
import { BoardMetric } from '../view/BoardMetric';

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
  private tcpTransport: TcpLanTransport = new TcpLanTransport();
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
  @State private showConnectionSettings: boolean = false;
  @State private showSessionDetails: boolean = false;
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
      return '状态: 学习中';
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
  }

  private async startLanProbe(): Promise<void> {
    this.refreshServerIpAddress();
    const endpoint: LanEndpoint = LanProbeService.createEndpoint('0.0.0.0', this.listenPortText, this.pairCode);
    const probeResult: LanProbeResult = LanProbeService.validateServerEndpoint(endpoint);
    this.lanProbeText = probeResult.message;
    if (!probeResult.ready) {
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
      }
      if (this.remainSeconds > 0) {
        this.remainSeconds -= 1;
      }
      this.applyState(this.currentFocusState, 1);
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
      Scroll() {
        Column({ space: 16 }) {
          BoardHeader({ role: 'B', title: '森林陪伴端', subtitle: '记录成长 · 环境协同 · 沉浸休息' })
          Row({ space: 10 }) {
            Text(this.getConnectionText()).fontSize(12).fontColor(this.connectionState === ConnectionState.CONNECTED ? Ui.ACCENT : Ui.AMBER)
            Blank()
            Text('配对码 ' + this.pairCode).fontSize(14).fontWeight(FontWeight.Medium).fontColor(Ui.TEXT)
          }.width('100%')
          GridRow({ columns: { xs: 1, sm: 1, md: 12, lg: 12 }, gutter: 16 }) {
            GridCol({ span: { xs: 1, sm: 1, md: 7, lg: 8 } }) {
              Column({ space: 16 }) {
                Column({ space: 12 }) {
                  Text('LEARNING FOREST / 学习森林').fontSize(11).fontColor(Ui.ACCENT).letterSpacing(1)
                  Text(this.isTaskReceived ? this.taskName : '等待种下一颗学习的种子').fontSize(24).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
                  Text(this.companionModeText()).fontSize(14).fontColor(this.isRestMode ? Ui.AMBER : Ui.ACCENT)
                  Row({ space: 12 }) {
                    BoardMetric({ label: '本轮剩余', value: this.isTaskReceived ? this.formatTime(this.remainSeconds) : '—', note: this.isTaskReceived ? '计划 ' + this.formatTime(this.planSeconds) : '由 A 端设定任务' }).layoutWeight(1)
                    BoardMetric({ label: '学习累计', value: this.formatTime(this.focusedSeconds), note: '只累计已确认的学习状态' }).layoutWeight(1)
                  }.width('100%')
                  Column({ space: 6 }) {
                    Canvas(this.pixelTreeContext).width(180).height(180).onReady(() => { this.drawPixelTree(); })
                    Text(this.isTaskReceived ? this.getTreeShapeText() : '等待本轮任务').fontSize(18).fontWeight(FontWeight.Medium).fontColor('#285E48')
                    Text(this.isTaskReceived ? this.getTreeText() : '学习成果会在这里留下生长痕迹').fontSize(13).fontColor('#4D685D').textAlign(TextAlign.Center)
                  }.width('100%').padding(18).alignItems(HorizontalAlign.Center).borderRadius(18).backgroundColor(Ui.FOREST)
                  Row() {
                    Text('本轮成长').fontSize(12).fontColor(Ui.MUTED)
                    Blank()
                    Text(this.isTaskReceived ? `${this.getGrowthPercent()}%` : '—').fontSize(14).fontColor(Ui.ACCENT)
                  }.width('100%')
                  Progress({ value: this.isTaskReceived ? this.getGrowthPercent() : 0, total: 100, type: ProgressType.Linear }).width('100%').color(Ui.ACCENT)
                  Text('待确认和暂停期间，成长保持不变。虚拟树活力不代表盆栽缺水。').fontSize(12).fontColor(Ui.MUTED)
                  if (this.isTaskReceived && !this.isSessionFinished) {
                    Row({ space: 10 }) {
                      Button(this.isSessionRunning ? '暂停学习' : '继续学习').height(46).layoutWeight(1).backgroundColor(Ui.PRIMARY).fontColor(Ui.TEXT)
                        .enabled(this.connectionState === ConnectionState.CONNECTED && !this.isRestMode)
                        .onClick(() => { this.sendServerCommand(this.isSessionRunning ? 'pause' : 'resume'); })
                      Button('结束任务').height(46).layoutWeight(1).backgroundColor(Ui.TILE).fontColor(Ui.TEXT)
                        .onClick(() => { this.finishSession(); })
                    }.width('100%')
                  }
                  if (this.healthWarningText.length > 0) { Text(this.healthWarningText).fontSize(13).fontColor(Ui.AMBER) }
                }.width('100%').padding(20).borderRadius(20).backgroundColor(Ui.PANEL).alignItems(HorizontalAlign.Start)
                Column({ space: 14 }) {
                  Text('我的成果森林').fontSize(18).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
                  Row({ space: 10 }) {
                    BoardMetric({ label: '成果树', value: `${this.totalTrees}`, note: '已记录的学习成果' }).layoutWeight(1)
                    BoardMetric({ label: '健康成果', value: `${this.healthyTrees}`, note: '来自会话汇总' }).layoutWeight(1)
                  }.width('100%')
                  Row({ space: 10 }) {
                    BoardMetric({ label: '累计学习', value: this.formatTime(this.totalForestFocusedSeconds) }).layoutWeight(1)
                    BoardMetric({ label: '累计休眠', value: `${this.dormantTrees}`, note: '事件次数，非成果树数' }).layoutWeight(1)
                  }.width('100%')
                  Text(this.lastRewardText === '还没有树' ? '完成有证据的学习任务后，记录自己的成果。' : this.lastRewardText).fontSize(13).fontColor(Ui.MUTED)
                }.width('100%').padding(20).borderRadius(20).backgroundColor(Ui.PANEL).alignItems(HorizontalAlign.Start)
              }.width('100%').margin({ bottom: 16 })
            }
            GridCol({ span: { xs: 1, sm: 1, md: 5, lg: 4 } }) {
              Column({ space: 16 }) {
                Column({ space: 14 }) {
                  Text('学习环境舱').fontSize(19).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
                  Text('让学习环境更舒适').fontSize(13).fontColor(Ui.MUTED)
                  Text(this.bridgeEnvironment).fontSize(16).fontWeight(FontWeight.Medium).fontColor(Ui.ACCENT).lineHeight(24)
                  Row() {
                    Text('学习补光').fontSize(14).fontColor(Ui.TEXT)
                    Blank()
                    Text(this.bridgeLed === null ? '状态未知' : this.bridgeLed ? '已开启' : '已关闭').fontSize(12).fontColor(Ui.MUTED)
                  }.width('100%')
                  Button(this.bridgeLed === null ? '等待补光反馈' : this.bridgeLed ? '关闭学习补光' : '开启学习补光')
                    .width('100%').height(46).backgroundColor(Ui.TILE).fontColor(Ui.TEXT)
                    .enabled(this.bridgeReady && this.bridgeLed !== null && !this.bridgeControlBusy)
                    .onClick(() => { this.controlEnvironment('led', this.bridgeLed); })
                  Row() {
                    Text('桌面通风').fontSize(14).fontColor(Ui.TEXT)
                    Blank()
                    Text(this.bridgeFan === null ? '状态未知' : this.bridgeFan ? '已开启' : '已关闭').fontSize(12).fontColor(Ui.MUTED)
                  }.width('100%')
                  Button(this.bridgeFan === null ? '等待通风反馈' : this.bridgeFan ? '关闭桌面通风' : '开启桌面通风')
                    .width('100%').height(46).backgroundColor(Ui.TILE).fontColor(Ui.TEXT)
                    .enabled(this.bridgeReady && this.bridgeFan !== null && !this.bridgeControlBusy)
                    .onClick(() => { this.controlEnvironment('fan', this.bridgeFan); })
                  Text(this.bridgeText).fontSize(12).fontColor(Ui.MUTED).lineHeight(19)
                  Divider().color(Ui.BORDER)
                  Row() {
                    Text('盆栽养护水泵').fontSize(14).fontColor(Ui.TEXT)
                    Blank()
                    Text(this.bridgePump === null ? '状态未知' : this.bridgePump ? '已开启' : '已关闭').fontSize(12).fontColor(Ui.MUTED)
                  }.width('100%')
                  Text('养护需人工判断，可在手机森林页确认后限时操作。').fontSize(12).fontColor(Ui.MUTED)
                }.width('100%').padding(20).borderRadius(20).backgroundColor(Ui.PANEL).alignItems(HorizontalAlign.Start)
                Column({ space: 12 }) {
                  Text('沉浸休息').fontSize(19).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
                  Text(this.isRestMode ? '休息模式已开启；结束休息后手动继续学习。' : '暂停观察，在手机 VR 中看看自己的成果森林。')
                    .fontSize(14).fontColor(Ui.MUTED).lineHeight(22)
                  Button(this.isRestMode ? '结束休息 · 保持任务暂停' : '开启休息 / VR 模式')
                    .width('100%').height(48).backgroundColor(Ui.PRIMARY).fontColor(Ui.TEXT)
                    .onClick(() => { this.toggleRestMode(); })
                  Text('手机连接同一森林服务后查看 VR；此按钮负责切换休息状态。').fontSize(12).fontColor(Ui.MUTED)
                }.width('100%').padding(20).borderRadius(20).backgroundColor(Ui.PANEL).alignItems(HorizontalAlign.Start)
                Column({ space: 12 }) {
                  Row() {
                    Text('连接与维护').fontSize(17).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
                    Blank()
                    Button(this.showConnectionSettings ? '收起' : '设置').height(44).fontSize(12).backgroundColor(Ui.TILE).fontColor(Ui.TEXT)
                      .onClick(() => { this.showConnectionSettings = !this.showConnectionSettings; })
                  }.width('100%')
                  Text(this.getConnectionText()).fontSize(13).fontColor(Ui.MUTED)
                  Text('配对码 ' + this.pairCode).fontSize(22).fontWeight(FontWeight.Bold).fontColor(Ui.ACCENT)
                  Text(this.serverIpStatusText).fontSize(13).fontColor(Ui.MUTED)
                  if (this.showConnectionSettings) {
                    Text('通信端口').fontSize(12).fontColor(Ui.MUTED)
                    TextInput({ text: this.listenPortText, placeholder: '监听端口' }).height(44).backgroundColor(Ui.TILE).fontColor(Ui.TEXT).placeholderColor(Ui.MUTED)
                      .enabled(this.connectionState !== ConnectionState.CONNECTED)
                      .onChange((value: string) => { this.listenPortText = value; })
                    Button('刷新本机地址').height(44).width('100%').backgroundColor(Ui.TILE).fontColor(Ui.TEXT)
                      .onClick(() => { this.refreshServerIpAddress(); })
                  }
                  Button('开启 A/B 配对').height(46).width('100%').backgroundColor(Ui.TILE).fontColor(Ui.TEXT)
                    .enabled(this.connectionState !== ConnectionState.CONNECTED).onClick(() => { this.startLanProbe(); })
                  if (this.lanProbeText.length > 0) { Text(this.lanProbeText).fontSize(12).fontColor(Ui.MUTED) }
                  if (this.cloudSyncText.length > 0) { Text(this.cloudSyncText).fontSize(12).fontColor(Ui.MUTED) }
                  if (this.showConnectionSettings && this.forestSnapshotText.length > 0) {
                    Button('恢复本地森林快照').height(44).width('100%').backgroundColor(Ui.TILE).fontColor(Ui.TEXT)
                      .enabled(!this.isSessionRunning).onClick(() => { this.restoreForestSnapshot(); })
                  }
                }.width('100%').padding(20).borderRadius(20).backgroundColor(Ui.PANEL).alignItems(HorizontalAlign.Start)
              }.width('100%').margin({ bottom: 16 })
            }
          }.width('100%')
          Column({ space: 12 }) {
            Row() {
              Text('学习记录与本轮统计').fontSize(18).fontWeight(FontWeight.Bold).fontColor(Ui.TEXT)
              Blank()
              Button(this.showSessionDetails ? '收起' : '查看').height(44).backgroundColor(Ui.TILE).fontColor(Ui.TEXT)
                .onClick(() => { this.showSessionDetails = !this.showSessionDetails; })
            }.width('100%')
            if (this.showSessionDetails) {
              Text(`学习 ${this.formatTime(this.focusedSeconds)} · 偏离 ${this.formatTime(this.distractedSeconds)} · 离席 ${this.formatTime(this.awaySeconds)}`)
                .fontSize(14).fontColor(Ui.TEXT)
              Text(`已判定专注率 ${this.getFocusRate()} · 待确认 ${this.formatTime(this.unconfirmedSeconds)}`)
                .fontSize(14).fontColor(Ui.MUTED)
              Text('待确认时长不计入成长与已判定专注率。').fontSize(12).fontColor(Ui.MUTED)
              if (this.sessionReportText.length > 0) { Text(this.sessionReportText).fontSize(14).fontColor(Ui.TEXT).lineHeight(23) }
              if (this.aiReportText.length > 0) { Text(this.aiReportText).fontSize(14).fontColor(Ui.MUTED).lineHeight(23) }
              ForEach(this.treeRecords, (record: TreeRecord) => {
                Text(SessionHistoryService.getRecordText(record)).fontSize(14).fontColor(Ui.TEXT).padding(14).width('100%').borderRadius(12).backgroundColor(Ui.TILE)
              }, (record: TreeRecord) => record.createdAt.toString() + record.taskName)
              if (this.treeRecords.length === 0) { Text('完成任务后，在这里查看学习记录。').fontSize(13).fontColor(Ui.MUTED) }
            }
          }.width('100%').padding(20).borderRadius(20).backgroundColor(Ui.PANEL).alignItems(HorizontalAlign.Start)
          Text('B 端记录成长与环境反馈 · 手机展示成果森林与沉浸休息').fontSize(12).fontColor(Ui.MUTED).width('100%')
        }.width('100%').constraintSize({ maxWidth: 1240 }).padding(20).alignItems(HorizontalAlign.Start)
      }.width('100%').height('100%').edgeEffect(EdgeEffect.None)
    }.width('100%').height('100%').backgroundColor(Ui.BACKGROUND)
  }
}
