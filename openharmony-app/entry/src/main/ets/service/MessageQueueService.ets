export class MessageQueueService {
  static getShortMessage(messageText: string): string {
    if (messageText.length > 96) {
      return `${messageText.substring(0, 96)}...`;
    }
    return messageText;
  }

  static getQueueText(pendingCount: number, sentCount: number): string {
    return `Pending: ${pendingCount}  Sent: ${sentCount}`;
  }
}
