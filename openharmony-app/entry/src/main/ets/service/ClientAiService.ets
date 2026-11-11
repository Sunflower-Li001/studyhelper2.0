import { ChatMessage } from './DeepSeekService';
import { ServerAiService } from './ServerAiService';

export class ClientAiService {
  static async generateReport(taskName: string, focusSeconds: number, distractSeconds: number,
    awaySeconds: number, focusRate: number, rewardLevel: string): Promise<string> {
    const focusMin: number = Math.floor(focusSeconds / 60);
    const focusSec: number = focusSeconds % 60;
    const distractMin: number = Math.floor(distractSeconds / 60);
    const distractSec: number = distractSeconds % 60;
    const awayMin: number = Math.floor(awaySeconds / 60);
    const awaySec: number = awaySeconds % 60;
    const prompt: string = '你是一个学习助手。请根据以下学习数据生成一段简短、鼓励性的中文学习总结（50字以内）：\n'
      + '任务：' + taskName + '\n'
      + '专注时长：' + focusMin + '分' + focusSec + '秒\n'
      + '分心时长：' + distractMin + '分' + distractSec + '秒\n'
      + '离开时长：' + awayMin + '分' + awaySec + '秒\n'
      + '专注率：' + focusRate + '%\n'
      + '奖励等级：' + rewardLevel;
    return ServerAiService.callDeepSeekDirect(prompt);
  }

  static async generateReminder(focusState: string, totalFocusMinutes: number): Promise<string> {
    const prompt: string = '你是一个鼓励型学习助手。用户当前状态为"' + focusState + '"，已专注'
      + totalFocusMinutes + '分钟。\n请用一句简短（20字以内）、温暖的中文话语提醒ta回到专注状态，不要责备。';
    return ServerAiService.callDeepSeekDirect(prompt);
  }

  static async generateFaceAwareReminder(focusState: string, faceVisible: boolean,
    faceAreaRatio: number, totalFocusMinutes: number): Promise<string> {
    let faceContext: string = '';
    if (!faceVisible) {
      faceContext = '摄像头未检测到用户人脸，可能已离开座位';
    } else if (faceAreaRatio < 0.03) {
      faceContext = '用户人脸在画面中很小或偏边缘，可能距离屏幕较远';
    } else {
      faceContext = '用户人脸在画面中正常';
    }
    const prompt: string = '你是一个鼓励型学习助手。用户当前状态为"' + focusState + '"，已专注'
      + totalFocusMinutes + '分钟。' + faceContext
      + '\n请用一句简短（20字以内）、温暖的中文话语提醒ta回到专注状态，不要责备。';
    return ServerAiService.callDeepSeekDirect(prompt);
  }

  static async chat(message: string, history: ChatMessage[]): Promise<string> {
    const msgs: string[][] = [];
    const sysMsg: string[] = ['system', '你是一个学习助手，帮助用户分析学习数据、提供专注建议、解答学习相关问题。请用中文回答，简洁友好。'];
    msgs.push(sysMsg);
    for (let i = 0; i < history.length; i++) {
      const hMsg: string[] = [history[i].role, history[i].content];
      msgs.push(hMsg);
    }
    const last: ChatMessage | undefined = history.length > 0 ? history[history.length - 1] : undefined;
    if (last === undefined || last.role !== 'user' || last.content !== message) {
      const userMsg: string[] = ['user', message];
      msgs.push(userMsg);
    }
    const messagesJson: string = ServerAiService.buildMessagesJson(msgs);
    return ServerAiService.callDeepSeekWithMessagesDirect(messagesJson);
  }
}
