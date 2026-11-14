import { DetectionSignal } from '../model/DetectionSignal';

export interface AiFocusVerdict {
  signal: string;
  confidence: number;
  reasoning: string;
  ts: number;
}

export class VisionVerdictParser {
  static parse(response: string, observedAt: number): AiFocusVerdict {
    const unknown: AiFocusVerdict = {
      signal: DetectionSignal.UNKNOWN,
      confidence: 0,
      reasoning: VisionVerdictParser.failureReason(response),
      ts: observedAt
    };
    try {
      const parsed: Object = JSON.parse(response);
      if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
        return unknown;
      }
      const obj: Record<string, Object> = parsed as Record<string, Object>;
      if (typeof obj['confidence'] !== 'number' || typeof obj['person_count'] !== 'number'
        || typeof obj['reasoning'] !== 'string' || typeof obj['evidence'] !== 'string') {
        return unknown;
      }
      const confidence: number = obj['confidence'] as number;
      const personCount: number = obj['person_count'] as number;
      const evidence: string = obj['evidence'] as string;
      const signal: string = String(obj['signal']);
      const reasoning: string = (obj['reasoning'] as string).trim();
      if (!Number.isFinite(confidence) || confidence < 0 || confidence > 1
        || !Number.isInteger(personCount) || personCount < 0 || reasoning.length === 0) {
        return unknown;
      }
      let mapped: string = DetectionSignal.UNKNOWN;
      if (personCount === 1 && signal === 'learning' && (evidence === 'reading' || evidence === 'writing')) {
        mapped = DetectionSignal.NORMAL;
      } else if (personCount === 1 && signal === 'distracted'
        && (evidence === 'phone_use' || evidence === 'turned_away' || evidence === 'head_on_desk')) {
        mapped = DetectionSignal.DISTRACTED;
      } else if (personCount === 0 && signal === 'away' && evidence === 'empty_seat') {
        mapped = DetectionSignal.NO_FACE;
      }
      // 模型自评分并非准确率；证据不足时不能产生专注收益或异常惩罚。
      if (mapped === DetectionSignal.UNKNOWN || confidence < 0.7) {
        return { signal: DetectionSignal.UNKNOWN, confidence: confidence, reasoning: reasoning.slice(0, 100), ts: observedAt };
      }
      return { signal: mapped, confidence: confidence, reasoning: reasoning.slice(0, 100), ts: observedAt };
    } catch (_error) {
      return unknown;
    }
  }

  private static failureReason(response: string): string {
    if (response === 'err_missing_ai_api_key') { return '视觉服务未配置，请检查 API Key'; }
    if (response === 'http_400') { return '视觉请求被拒绝（HTTP 400），请检查模型和图片格式'; }
    if (response === 'http_401') { return '视觉鉴权失败（HTTP 401），请检查 API Key'; }
    if (response === 'http_402') { return '视觉账号余额不足（HTTP 402）'; }
    if (response === 'http_403') { return '视觉访问被拒绝（HTTP 403），请检查账号权限'; }
    if (response === 'http_429') { return '视觉请求受限（HTTP 429），等待后重试'; }
    if (/^http_5\d\d$/.test(response)) { return '视觉服务暂不可用（' + response.replace('_', ' ') + '）'; }
    if (response === 'http_200') { return '视觉服务返回缺少识别内容'; }
    if (response === 'err_request_2300028') { return '视觉请求超时，请检查网络和图片上传耗时'; }
    if (response.startsWith('err_request_')) { return '视觉请求或返回解析失败（' + response.slice(12, 32) + '）'; }
    return '视觉证据不足，待确认';
  }
}
