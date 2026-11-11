export enum FocusState {
  // 运行中的 IDLE 表示证据待确认，冻结成长且不触发异常提醒。
  IDLE = 'idle',
  FOCUSED = 'focused',
  DISTRACTED = 'distracted',
  AWAY = 'away',
  RESTING = 'resting',
  PAUSED = 'paused',
  FINISHED = 'finished'
}
