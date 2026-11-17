import { MessageType } from '../model/MessageType';
import { SessionStartMessage } from '../model/SessionStartMessage';
import { StudyStateMessage } from '../model/StudyStateMessage';
import { RegisterMessage } from '../model/RegisterMessage';
import { RegisterAckMessage } from '../model/RegisterAckMessage';
import { SessionFinishMessage } from '../model/SessionFinishMessage';
import { HeartbeatMessage } from '../model/HeartbeatMessage';
import { AbnormalEventMessage } from '../model/AbnormalEventMessage';
import { SessionControlMessage } from '../model/SessionControlMessage';
import { ServerCommandMessage } from '../model/ServerCommandMessage';
import { HealthWarningMessage } from '../model/HealthWarningMessage';
import { AiRequestMessage } from '../model/AiRequestMessage';
import { AiResponseMessage } from '../model/AiResponseMessage';
import { FocusState } from '../model/FocusState';

export class MessageCodec {
  static createSessionId(deviceId: string): string {
    return `${deviceId}-${Date.now()}`;
  }

  static encodeSessionStart(deviceId: string, taskName: string, planSeconds: number, prepareSeconds: number): string {
    return MessageCodec.encodeSessionStartWithId(
      deviceId,
      MessageCodec.createSessionId(deviceId),
      taskName,
      planSeconds,
      prepareSeconds
    );
  }

  static encodeSessionStartWithId(deviceId: string, sessionId: string, taskName: string, planSeconds: number,
    prepareSeconds: number): string {
    const message: SessionStartMessage = {
      type: MessageType.SESSION_START,
      deviceId: deviceId,
      timestamp: Date.now(),
      payload: {
        sessionId: sessionId,
        taskName: taskName,
        planSeconds: planSeconds,
        prepareSeconds: prepareSeconds
      }
    };
    return JSON.stringify(message);
  }

  static decodeSessionStart(messageText: string): SessionStartMessage | null {
    return MessageCodec.parseMessage(messageText, MessageType.SESSION_START) as SessionStartMessage | null;
  }

  static encodeRegister(deviceId: string, clientAddress: string, pairCode: string): string {
    const message: RegisterMessage = {
      type: MessageType.REGISTER,
      deviceId: deviceId,
      timestamp: Date.now(),
      payload: {
        pairCode: pairCode,
        clientAddress: clientAddress
      }
    };
    return JSON.stringify(message);
  }

  static decodeRegister(messageText: string): RegisterMessage | null {
    return MessageCodec.parseMessage(messageText, MessageType.REGISTER) as RegisterMessage | null;
  }

  static encodeRegisterAck(deviceId: string, accepted: boolean, pairCode: string, reason: string): string {
    const message: RegisterAckMessage = {
      type: MessageType.REGISTER_ACK,
      deviceId: deviceId,
      timestamp: Date.now(),
      payload: {
        accepted: accepted,
        pairCode: pairCode,
        serverName: 'focus-forest-server',
        reason: reason
      }
    };
    return JSON.stringify(message);
  }

  static decodeRegisterAck(messageText: string): RegisterAckMessage | null {
    return MessageCodec.parseMessage(messageText, MessageType.REGISTER_ACK) as RegisterAckMessage | null;
  }

  static encodeHeartbeat(deviceId: string, connectionState: string, pendingCount: number): string {
    const message: HeartbeatMessage = {
      type: MessageType.HEARTBEAT,
      deviceId: deviceId,
      timestamp: Date.now(),
      payload: {
        connectionState: connectionState,
        pendingCount: pendingCount
      }
    };
    return JSON.stringify(message);
  }

  static encodeAbnormalEvent(deviceId: string, sessionId: string, abnormalType: string, focusState: string,
    durationSeconds: number, reminderCount: number): string {
    const message: AbnormalEventMessage = {
      type: MessageType.ABNORMAL_EVENT,
      deviceId: deviceId,
      timestamp: Date.now(),
      payload: {
        sessionId: sessionId,
        abnormalType: abnormalType,
        focusState: focusState,
        durationSeconds: durationSeconds,
        reminderCount: reminderCount
      }
    };
    return JSON.stringify(message);
  }

  static encodeSessionControl(deviceId: string, sessionId: string, action: string, remainSeconds: number): string {
    let messageType: string = MessageType.SESSION_PAUSE;
    if (action === 'resume') {
      messageType = MessageType.SESSION_RESUME;
    } else if (action === 'reset') {
      messageType = MessageType.SESSION_RESUME;
    }
    const message: SessionControlMessage = {
      type: messageType,
      deviceId: deviceId,
      timestamp: Date.now(),
      payload: {
        sessionId: sessionId,
        action: action,
        remainSeconds: remainSeconds
      }
    };
    return JSON.stringify(message);
  }

  static encodeStudyState(deviceId: string, sessionId: string, sequence: number, focusState: string,
    remainSeconds: number, faceVisible: boolean, observing: boolean = false): string {
    const message: StudyStateMessage = {
      type: MessageType.STUDY_STATE,
      deviceId: deviceId,
      timestamp: Date.now(),
      payload: {
        sessionId: sessionId,
        sequence: sequence,
        focusState: focusState,
        remainSeconds: remainSeconds,
        faceVisible: faceVisible,
        observing: observing
      }
    };
    return JSON.stringify(message);
  }

  static decodeStudyState(messageText: string): StudyStateMessage | null {
    return MessageCodec.parseMessage(messageText, MessageType.STUDY_STATE) as StudyStateMessage | null;
  }

  static encodeSessionFinish(deviceId: string, sessionId: string, taskName: string, focusedSeconds: number,
    distractedSeconds: number, awaySeconds: number, focusRate: number, rewardLevel: string, unconfirmedSeconds: number = 0): string {
    const message: SessionFinishMessage = {
      type: MessageType.SESSION_FINISH,
      deviceId: deviceId,
      timestamp: Date.now(),
      payload: {
        sessionId: sessionId,
        taskName: taskName,
        focusedSeconds: focusedSeconds,
        distractedSeconds: distractedSeconds,
        awaySeconds: awaySeconds,
        focusRate: focusRate,
        rewardLevel: rewardLevel,
        unconfirmedSeconds: unconfirmedSeconds
      }
    };
    return JSON.stringify(message);
  }

  static decodeSessionFinish(messageText: string): SessionFinishMessage | null {
    return MessageCodec.parseMessage(messageText, MessageType.SESSION_FINISH) as SessionFinishMessage | null;
  }

  static decodeSessionControl(messageText: string): SessionControlMessage | null {
    const paused: Object | null = MessageCodec.parseMessage(messageText, MessageType.SESSION_PAUSE);
    return (paused ?? MessageCodec.parseMessage(messageText, MessageType.SESSION_RESUME)) as SessionControlMessage | null;
  }

  static decodeServerCommand(messageText: string): ServerCommandMessage | null {
    return MessageCodec.parseMessage(messageText, MessageType.SERVER_COMMAND) as ServerCommandMessage | null;
  }

  static decodeHealthWarning(messageText: string): HealthWarningMessage | null {
    return MessageCodec.parseMessage(messageText, MessageType.HEALTH_WARNING) as HealthWarningMessage | null;
  }

  static decodeAbnormalEvent(messageText: string): AbnormalEventMessage | null {
    return MessageCodec.parseMessage(messageText, MessageType.ABNORMAL_EVENT) as AbnormalEventMessage | null;
  }

  static getDeviceId(messageText: string): string {
    try {
      const value: Record<string, Object> = JSON.parse(messageText) as Record<string, Object>;
      return value !== null && typeof value['deviceId'] === 'string' ? value['deviceId'] as string : '';
    } catch (_error) { return ''; }
  }

  private static isText(value: Object, maxLength: number = 100): boolean {
    return typeof value === 'string' && (value as string).trim().length > 0 && (value as string).length <= maxLength;
  }

  private static isSeconds(value: Object): boolean {
    return typeof value === 'number' && Number.isInteger(value as number) && (value as number) >= 0 && (value as number) <= 86400;
  }

  private static isScore(value: Object): boolean {
    return typeof value === 'number' && Number.isFinite(value as number) && (value as number) >= 0 && (value as number) <= 100;
  }

  private static parseMessage(text: string, type: string): Object | null {
    try {
      if (text.length > 65536) { return null; }
      const parsed: Object = JSON.parse(text);
      if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) { return null; }
      const message: Record<string, Object> = parsed as Record<string, Object>;
      const rawPayload: Object = message['payload'];
      if (message['type'] !== type || !MessageCodec.isText(message['deviceId'])
          || typeof message['timestamp'] !== 'number' || !Number.isFinite(message['timestamp'] as number)
          || rawPayload === null || typeof rawPayload !== 'object' || Array.isArray(rawPayload)) { return null; }
      const p: Record<string, Object> = rawPayload as Record<string, Object>;
      if (type === MessageType.REGISTER) {
        return MessageCodec.isText(p['pairCode'], 4) && /^\d{4}$/.test(p['pairCode'] as string)
          && typeof p['clientAddress'] === 'string' ? parsed : null;
      }
      if (type === MessageType.REGISTER_ACK) {
        return typeof p['accepted'] === 'boolean' && typeof p['pairCode'] === 'string'
          && typeof p['reason'] === 'string' ? parsed : null;
      }
      if (!MessageCodec.isText(p['sessionId'], 200)) { return null; }
      if (type === MessageType.SESSION_START) {
        return MessageCodec.isText(p['taskName']) && MessageCodec.isSeconds(p['planSeconds']) && (p['planSeconds'] as number) > 0
          && MessageCodec.isSeconds(p['prepareSeconds']) && (p['prepareSeconds'] as number) <= 60 ? parsed : null;
      }
      if (type === MessageType.STUDY_STATE) {
        const state: Object = p['focusState'];
        const validState: boolean = state === FocusState.FOCUSED || state === FocusState.DISTRACTED || state === FocusState.AWAY
          || state === FocusState.IDLE || state === FocusState.PAUSED || state === FocusState.FINISHED || state === FocusState.RESTING;
        return validState && typeof p['sequence'] === 'number' && Number.isSafeInteger(p['sequence'] as number)
          && (p['sequence'] as number) > 0 && MessageCodec.isSeconds(p['remainSeconds']) && typeof p['faceVisible'] === 'boolean'
          && (p['observing'] === undefined || typeof p['observing'] === 'boolean')
          && (p['observing'] !== true || state === FocusState.FOCUSED) ? parsed : null;
      }
      if (type === MessageType.SESSION_PAUSE || type === MessageType.SESSION_RESUME) {
        const action: Object = p['action'];
        return MessageCodec.isSeconds(p['remainSeconds']) && (action === 'reset'
          || (type === MessageType.SESSION_PAUSE && action === 'pause')
          || (type === MessageType.SESSION_RESUME && action === 'resume')) ? parsed : null;
      }
      if (type === MessageType.SERVER_COMMAND) {
        return p['command'] === 'pause' || p['command'] === 'resume' || p['command'] === 'reset' ? parsed : null;
      }
      if (type === MessageType.HEALTH_WARNING) {
        return MessageCodec.isScore(p['healthScore']) && MessageCodec.isText(p['message'], 500) ? parsed : null;
      }
      if (type === MessageType.ABNORMAL_EVENT) {
        return MessageCodec.isSeconds(p['durationSeconds']) && MessageCodec.isSeconds(p['reminderCount']) ? parsed : null;
      }
      if (type === MessageType.SESSION_FINISH) {
        return MessageCodec.isText(p['taskName']) && MessageCodec.isSeconds(p['focusedSeconds'])
          && MessageCodec.isSeconds(p['distractedSeconds']) && MessageCodec.isSeconds(p['awaySeconds'])
          && (p['unconfirmedSeconds'] === undefined || MessageCodec.isSeconds(p['unconfirmedSeconds']))
          && MessageCodec.isScore(p['focusRate']) && MessageCodec.isText(p['rewardLevel']) ? parsed : null;
      }
      return null;
    } catch (_error) { return null; }
  }

  static encodeServerCommand(deviceId: string, sessionId: string, command: string, reason: string): string {
    const message: ServerCommandMessage = {
      type: MessageType.SERVER_COMMAND,
      deviceId: deviceId,
      timestamp: Date.now(),
      payload: {
        sessionId: sessionId,
        command: command,
        reason: reason
      }
    };
    return JSON.stringify(message);
  }

  static encodeHealthWarning(deviceId: string, sessionId: string, healthScore: number,
    growthScore: number, treeStage: string, treeMood: string, message: string): string {
    const warning: HealthWarningMessage = {
      type: MessageType.HEALTH_WARNING,
      deviceId: deviceId,
      timestamp: Date.now(),
      payload: {
        sessionId: sessionId,
        healthScore: healthScore,
        growthScore: growthScore,
        treeStage: treeStage,
        treeMood: treeMood,
        message: message
      }
    };
    return JSON.stringify(warning);
  }

  // ── AI 请求/响应 ──
  static encodeAiRequest(deviceId: string, requestType: string, prompt: string, sessionId: string): string {
    const message: AiRequestMessage = {
      type: MessageType.AI_REQUEST,
      deviceId: deviceId,
      timestamp: Date.now(),
      payload: {
        requestType: requestType,
        prompt: prompt,
        sessionId: sessionId
      }
    };
    return JSON.stringify(message);
  }

  static decodeAiRequest(messageText: string): AiRequestMessage | null {
    try {
      return JSON.parse(messageText) as AiRequestMessage;
    } catch (error) {
      return null;
    }
  }

  static encodeAiResponse(deviceId: string, requestType: string, result: string, error: string): string {
    const message: AiResponseMessage = {
      type: MessageType.AI_RESPONSE,
      deviceId: deviceId,
      timestamp: Date.now(),
      payload: {
        requestType: requestType,
        result: result,
        error: error
      }
    };
    return JSON.stringify(message);
  }

  static decodeAiResponse(messageText: string): AiResponseMessage | null {
    try {
      return JSON.parse(messageText) as AiResponseMessage;
    } catch (error) {
      return null;
    }
  }
}
