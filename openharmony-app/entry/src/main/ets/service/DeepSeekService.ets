export interface ChatMessage {
  role: string;
  content: string;
}

export class DeepSeekService {
  static buildReportPrompt(taskName: string, focusSeconds: number, distractSeconds: number,
    awaySeconds: number, focusRate: number, rewardLevel: string): string {
    const focusMin: number = Math.floor(focusSeconds / 60);
    const focusSec: number = focusSeconds % 60;
    const distractMin: number = Math.floor(distractSeconds / 60);
    const distractSec: number = distractSeconds % 60;
    const awayMin: number = Math.floor(awaySeconds / 60);
    const awaySec: number = awaySeconds % 60;
    return '你是一个学习助手。请根据以下学习数据生成一段简短、鼓励性的中文学习总结（50字以内）：\n'
      + '任务：' + taskName + '\n'
      + '专注时长：' + focusMin + '分' + focusSec + '秒\n'
      + '分心时长：' + distractMin + '分' + distractSec + '秒\n'
      + '离开时长：' + awayMin + '分' + awaySec + '秒\n'
      + '专注率：' + focusRate + '%\n'
      + '奖励等级：' + rewardLevel;
  }

  static buildReminderPrompt(focusState: string, totalFocusMinutes: number): string {
    return '你是一个鼓励型学习助手。用户当前状态为"' + focusState + '"，已专注' + totalFocusMinutes
      + '分钟。\n请用一句简短（20字以内）、温暖的中文话语提醒ta回到专注状态，不要责备。';
  }

  static buildChatMessages(message: string, history: ChatMessage[]): ChatMessage[] {
    const messages: ChatMessage[] = [];
    const sysMsg: ChatMessage = { role: 'system', content: '你是一个学习助手，帮助用户分析学习数据、提供专注建议、解答学习相关问题。请用中文回答，简洁友好。' };
    messages.push(sysMsg);
    for (let i = 0; i < history.length; i++) {
      messages.push(history[i]);
    }
    const userMsg: ChatMessage = { role: 'user', content: message };
    messages.push(userMsg);
    return messages;
  }
}
